part of 'player_page.dart';

extension _PlayerPageStreamRefresh on _PlayerPageState {
  bool _requiresUserAction(String? category) => const {
    'authentication', 'forbidden', 'server_busy', 'security',
  }.contains(category);

  bool _tryRebuildCurrentEngine(String? category, {bool retrySoftware = false}) {
    if (!_isServerPlayback || !_supportsInSessionEngineSwitch ||
        _target.isLive || _source.offlineOnly || _isBlurayIso ||
        _sameEngineRetryRun != null || _pendingDecoder != null ||
        _isLeaving || _refreshingStream || _switchingItem ||
        _switchingEngine || !_acceptsPlaybackEvents) {
      return false;
    }
    final recoverable = const {
      'network', 'server_unavailable', 'stream_expired',
      'first_frame_timeout', 'decoder_resources_reclaimed',
    }.contains(category);
    if (!recoverable && (category != 'unknown' || _primaryFirstFrameRendered)) {
      return false;
    }
    // 只屏蔽即将停掉的实例，提交新 run 后恢复事件接收。换集才重置额度。
    _sameEngineRetryRun = _playbackRuns.run;
    _cancelPrimaryMediaStartupTimeout();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_same_engine_retry',
      fields: {'engine': _engineLabel, 'category': category},
    );
    unawaited(_refreshPlaybackTarget(
      rebuildCurrentEngine: true,
      retrySoftware: retrySoftware,
      retryReason: retrySoftware ? '硬解未输出首帧，本次改用软解' : '重新连接',
      showRetryFeedback: retrySoftware,
    ));
    return true;
  }

  Future<bool> _refreshPlaybackTarget({
    bool rebuildCurrentEngine = false,
    bool retrySoftware = false,
    bool fromBeginning = false,
    bool forceServerFallback = false,
    String? retryReason,
    bool showRetryFeedback = true,
    bool forceTranscode = false,
    String? mediaSourceIdOverride,
    int? maxStreamingBitrateMbps,
    bool useNetworkBitrateLimit = false,
    PlaybackSubtitleMode? subtitleMode,
    bool preserveCurrentOnFailure = false,
    String? routeUrl,
  }) async {
    if (_isLeaving) return false;
    if (!_isServerPlayback) {
      if (!_usesNativeVideo) {
        await _control('retry');
        return true;
      }
      if (!_isLocalPlayback || _switchingItem || _switchingEngine) return false;
      return _playbackRuns.recoverLocalSource(
        () => _switchTo(
          _queueIndex,
          startPosition: fromBeginning ? Duration.zero : _position,
          recoveringSource: true,
        ),
      );
    }
    if (_refreshingStream || _switchingItem || _switchingEngine) return false;
    _cancelWholeSubtitleTranslation();
    _cancelNextPreload();
    _dismissPlaybackErrorFeedback();
    _networkFailurePlaybackRun = null;
    _cancelTransientPlayerInteractions();
    final replacement = _playbackRuns.beginReplacement();
    _refreshingRun = replacement;
    final itemId = _target.itemId;
    final selectingMediaSource = mediaSourceIdOverride != null;
    final keepPaused = _pauseOnFrameRun == _playbackRuns.run ||
        (_acceptsPlaybackEvents && !_playing && !_buffering &&
            (!fromBeginning || selectingMediaSource));
    final requestedSource = _target.mediaSources
        .where((s) => s.id == mediaSourceIdOverride)
        .firstOrNull;
    final mediaSourceId =
        rebuildCurrentEngine || selectingMediaSource || _mediaSourceLocked || routeUrl != null
        ? mediaSourceIdOverride ?? _target.mediaSourceId
        : '';
    final selectedAudioStream = _preferredMediaStream(
      _audioTracks,
      _target.audioStreams,
      _preferredAudioStreamIndex,
    );
    final selectedSubtitleStream = _preferredMediaStream(
      _subtitleTracks,
      _target.subtitleStreams,
      _preferredSubtitleStreamIndex,
    );
    final selectedSecondarySubtitleStream = _target.subtitleStreams
        .where(
          (stream) => stream.index == _preferredSecondarySubtitleStreamIndex,
        )
        .firstOrNull;
    final audioStreamIndex = selectingMediaSource
        ? _versionTrack(
            requestedSource?.selectableAudioTracks,
            selectedAudioStream,
          )
        : selectedAudioStream?.index ?? _preferredAudioStreamIndex;
    final subtitleStreamIndex = _subtitleSelectionDisabled
        ? -1
        : selectingMediaSource
        ? _versionTrack(
            requestedSource?.selectableSubtitleTracks,
            selectedSubtitleStream,
          )
        : selectedSubtitleStream?.index ?? _preferredSubtitleStreamIndex;
    _sleepTimer.cancelForPlaybackReplacement();
    final previouslyBuffering = _buffering;
    final previouslyRefreshedCurrentStream = _refreshedCurrentStream;
    final previouslyAttemptedRemoteFallback = _remoteDirectFallbackAttempted;
    _refreshedCurrentStream = !fromBeginning;
    var resumePosition = fromBeginning
        ? Duration.zero
        : !_primaryFirstFrameRendered && _position == Duration.zero
        ? _target.resumePosition
        : _position;
    final requestedSubtitleMode = subtitleMode ?? _subtitleMode;
    var requestedMaxBitrate = useNetworkBitrateLimit
        ? null
        : maxStreamingBitrateMbps ?? _sessionMaxStreamingBitrateMbps;
    var stoppedBeforeNegotiation = false;
    var currentPlaybackStopRequested = false;
    if (mounted) {
      _refreshView(() => _buffering = true);
      if (!fromBeginning && showRetryFeedback) {
        final reason = context.l10n.text(retryReason ?? '播放地址已失效');
        showCoveFeedback(
          context,
          context.l10n.format('{reason}，正在重新协商…', {'reason': reason}),
        );
      }
    }
    try {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if (!preserveCurrentOnFailure) {
        currentPlaybackStopRequested = true;
        stoppedBeforeNegotiation = await _endCurrentPlaybackForReplacement(
          replacement,
          resumePosition,
        );
        if (!stoppedBeforeNegotiation ||
            !_ownsPlaybackReplacement(replacement)) {
          return false;
        }
      }
      Future<PlaybackTarget> resolveRefreshedTarget(int? maxBitrateMbps) {
        Future<PlaybackTarget> negotiate({
          required String? mediaSourceId,
          required int? audioStreamIndex,
          required int? subtitleStreamIndex,
        }) => _repository.playbackTarget(
            _activeServer,
            itemId,
            preferences: _preferences,
            runtime: _runtime,
            routeUrl: routeUrl ?? _playbackRouteUrl,
            allowRecentPlayback: !rebuildCurrentEngine,
            probeStreamPrefix: !_primaryFirstFrameRendered &&
                (rebuildCurrentEngine || _startupTimeoutRetryUsed),
            mediaSourceId: mediaSourceId,
            mediaSourceFingerprint: _mediaSourceLocked
                ? _preferredSourceFingerprint
                : null,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex,
            startPosition: resumePosition,
            maxStreamingBitrateMbps: maxBitrateMbps,
            subtitleMode: requestedSubtitleMode,
            failedRedirect: forceServerFallback &&
                    (_target.playMethod == 'DirectStream' || _isEmyaRedirectSource(_target.source))
                ? _target.source : null,
            enableDirectPlay:
                rebuildCurrentEngine ||
                (!forceServerFallback && !_remoteDirectFallbackAttempted && !forceTranscode),
            forceTranscode:
                forceTranscode ||
                requestedSubtitleMode == PlaybackSubtitleMode.burn,
            excludedVideoCodecs: _failedVideoCodecs,
            excludedAudioCodecs: _failedAudioCodecs,
          );
        if (!rebuildCurrentEngine) {
          return negotiate(
            mediaSourceId: mediaSourceId.isEmpty ? null : mediaSourceId,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex,
          );
        }
        return resolveEngineSwitchTarget(
          mediaSourceId: mediaSourceId,
          mediaSourceLocked: true,
          isCurrent: () => _ownsPlaybackReplacement(replacement),
          audioStreamIndex: audioStreamIndex,
          subtitleStreamIndex: subtitleStreamIndex,
          negotiate: negotiate,
        );
      }
      late PlaybackTarget target;
      try {
        target = await resolveRefreshedTarget(requestedMaxBitrate);
      } on PlaybackBitrateLimitException catch (error) {
        if (!mounted || !_ownsPlaybackReplacement(replacement)) return false;
        final confirmed = await _confirmOriginalBitrate(error);
        if (!mounted || !_ownsPlaybackReplacement(replacement)) return false;
        if (!confirmed) {
          if (stoppedBeforeNegotiation) rethrow;
          _refreshedCurrentStream = previouslyRefreshedCurrentStream;
          _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
          _refreshView(() => _buffering = previouslyBuffering);
          return false;
        }
        requestedMaxBitrate = (error.sourceBitrate / 1000000).ceil() + 1;
        target = await resolveRefreshedTarget(requestedMaxBitrate);
      }
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if ((routeUrl != null || selectingMediaSource) && !fromBeginning) {
        resumePosition = _position;
      }
      final refreshedTarget = target.copyWith(resumePosition: resumePosition);
      final changedMediaSource = target.mediaSourceId != _target.mediaSourceId;
      if (!stoppedBeforeNegotiation) {
        currentPlaybackStopRequested = true;
        final stopped = await _endCurrentPlaybackForReplacement(
          replacement,
          selectingMediaSource ? _position : resumePosition,
        );
        if (!stopped || !_ownsPlaybackReplacement(replacement)) return false;
      }
      if (!_playbackRuns.commit(replacement)) return false;
      if (retrySoftware && !changedMediaSource && !target.hasHdrVideo) {
        _mpvSoftwareRetryRun = _playbackRuns.run;
      }
      if (selectingMediaSource) _mediaSourceLocked = true;
      final previousPosition = _position;
      _pauseOnFrameRun = keepPaused ? _playbackRuns.run : null;
      if (selectingMediaSource &&
          changedMediaSource &&
          _queueIndex >= 0 &&
          _queueIndex < _queue.length) {
        _previousPlaybackSource = (
          server: _activeServer,
          queue: _queue,
          index: _queueIndex,
          position: previousPosition,
          mediaSourceId: _target.mediaSourceId,
        );
      }
      if (_aiTranslationSession?.active == true) {
        _aiTranslationSession!.playbackRun = _playbackRuns.run;
      }
      _sessionMaxStreamingBitrateMbps = requestedMaxBitrate;
      _playbackRouteUrl = routeUrl ?? _playbackRouteUrl;
      _subtitleMode = requestedSubtitleMode;
      _preferredSourceFingerprint = _mediaSourceLocked || selectingMediaSource
          ? target.mediaSourceFingerprint ?? _preferredSourceFingerprint
          : null;
      _preferredAudioStreamIndex =
          _matchingMediaStream(
            target.audioStreams,
            selectedAudioStream,
          )?.index ??
          (changedMediaSource ? audioStreamIndex : _preferredAudioStreamIndex);
      _preferredSubtitleStreamIndex =
          _matchingMediaStream(
            target.subtitleStreams,
            selectedSubtitleStream,
          )?.index ??
          (changedMediaSource
              ? subtitleStreamIndex
              : _preferredSubtitleStreamIndex);
      _preferredSecondarySubtitleStreamIndex = _matchingMediaStream(
        target.subtitleStreams,
        selectedSecondarySubtitleStream,
      )?.index;
      _negotiatedTracks = (
        run: _playbackRuns.run,
        audio: audioStreamIndex,
        subtitle: subtitleStreamIndex,
      );
      _updatePlayerState(() {
        _cancelEmbyDanmakuLoad();
        if (changedMediaSource) {
          _danmakuLoadGeneration++;
          _danmakuTracks = _danmakuTracks
              .where(
                (track) =>
                    (selectingMediaSource || track.id != _apiDanmakuTrackId) &&
                    !track.id.startsWith(_embyDanmakuTrackPrefix),
              )
              .toList();
          _danmakuLoadState = _danmakuTracks.isEmpty
              ? _DanmakuLoadState.idle
              : _DanmakuLoadState.loaded;
          _danmakuLoadError = null;
          _loadingDanmakuFromApi = false;
        }
        _clearNonMpvSecondarySubtitle();
        _target = refreshedTarget;
        if (rebuildCurrentEngine) _remoteDirectFallbackAttempted = false;
        if (forceServerFallback) _remoteDirectFallbackAttempted = true;
        _source = PlayerSource(
          url: target.source,
          title: _source.title,
          subtitle: _source.subtitle,
          artworkUri: _artworkForTarget(target, _currentItem),
          headers: target.headers,
          mediaHeaders: target.mediaHeaders,
          offlineCacheKey: _source.offlineCacheKey,
          offlineOnly: _source.offlineOnly,
          danmakuComments: _source.danmakuComments,
          danmakuProvider: _source.danmakuProvider,
          danmakuTracks: _danmakuTracks,
          externalAudioTracks: _source.externalAudioTracks,
          externalAudioFailures: _source.externalAudioFailures,
          externalSubtitles: _mergePlayerSubtitles(
            _externalSubtitlesForTarget(
              target,
              primarySubtitleStreamIndex: _preferredSubtitleStreamIndex,
              secondarySubtitleStreamIndex:
                  _preferredSecondarySubtitleStreamIndex,
              burnedSubtitleStreamIndex: target.burnedSubtitleStreamIndex(
                _preferredSubtitleStreamIndex,
                requestedSubtitleMode,
                subtitlesDisabled: _subtitleSelectionDisabled,
              ),
              subtitlesDisabled: _subtitleSelectionDisabled,
            ),
            _source.externalSubtitles.where(
              (subtitle) =>
                  subtitle.url.scheme == 'file' ||
                  subtitle.url.scheme == 'content',
            ),
          ),
        );
        _externalAudioFailures = _source.externalAudioFailures;
        _position = resumePosition;
        _duration = _knownPlaybackDuration();
        _buffering = true;
        _audioTracks = const [];
        _subtitleTracks = const [];
        _mpvCoreCapabilities = const MpvCoreCapabilities.unknown();
        _mpvAnime4kPlan = null;
        _nativePrimaryMediaOpened = false;
        _media3PrimaryMediaOpened = false;
        _primaryFirstFrameRendered = false;
        _appliedAudioLanguage = false;
        _appliedSubtitleLanguage = false;
        _appliedSecondarySubtitleLanguage = false;
        _appliedInitialAudioSelection = false;
        _appliedInitialSubtitleSelection = false;
        _resetInspectorSnapshot();
      });
      _armPrimaryMediaStartupTimeout();
      CrashReporter.instance.setPlaybackContext(
        engine: _engineLabel,
        playMethod: _target.playMethod,
      );
      _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.retrying);
      if (_usesNativeVideo) {
        _nativeReporter = _createNativeReporter(refreshedTarget);
      }
      _loadPlaybackMetadata(refreshedTarget);
      if (changedMediaSource &&
          !_danmakuTracks.any(
            (track) => track.enabled && track.commentCount > 0,
          )) {
        unawaited(_loadDanmakuForCurrentItem());
      }
      return true;
    } on http.RequestAbortedException {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      const message = '播放请求已取消，请重试。';
      if (preserveCurrentOnFailure && !stoppedBeforeNegotiation) {
        _refreshedCurrentStream = previouslyRefreshedCurrentStream;
        _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
        _finishInteractiveRefreshFailure(
          replacement,
          message,
          retryReason: retryReason,
        );
        return false;
      }
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        resumePosition,
        alreadyStopped: stoppedBeforeNegotiation,
      )) {
        return false;
      }
      if (!mounted) return false;
      final diagnostic = _recordPlaybackDiagnostic(
        message,
        category: 'negotiation',
      );
      _showPlaybackError(diagnostic.message, category: 'negotiation');
      return false;
    } on MediaServerException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      final status = error.statusCode;
      if (rebuildCurrentEngine && stoppedBeforeNegotiation &&
          error.retryAfter == null &&
          (error.isTransportFailure || (status != null && status >= 500 && status < 600))) {
        _refreshingRun = null;
        if (_tryEngineFallback('negotiation')) return true;
      }
      if (preserveCurrentOnFailure && !stoppedBeforeNegotiation) {
        _refreshedCurrentStream = previouslyRefreshedCurrentStream;
        _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
        _finishInteractiveRefreshFailure(
          replacement,
          error.message,
          retryReason: retryReason,
        );
        return false;
      }
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        resumePosition,
        alreadyStopped: stoppedBeforeNegotiation,
      )) {
        return false;
      }
      if (!mounted) return false;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'negotiation',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text(retryReason ?? '重新协商播放地址'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'negotiation',
      );
      return false;
    } on PlaybackException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return false;
      if (rebuildCurrentEngine && stoppedBeforeNegotiation && error is PlaybackSourceException) {
        _refreshingRun = null;
        if (_tryEngineFallback('negotiation')) return true;
      }
      if (preserveCurrentOnFailure && !stoppedBeforeNegotiation) {
        _refreshedCurrentStream = previouslyRefreshedCurrentStream;
        _remoteDirectFallbackAttempted = previouslyAttemptedRemoteFallback;
        _finishInteractiveRefreshFailure(
          replacement,
          error.message,
          retryReason: retryReason,
        );
        return false;
      }
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        resumePosition,
        alreadyStopped: stoppedBeforeNegotiation,
      )) {
        return false;
      }
      if (!mounted) return false;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'negotiation',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text(retryReason ?? '重新协商播放地址'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'negotiation',
      );
      return false;
    } finally {
      if (_refreshingRun == replacement) {
        _refreshingRun = null;
        if (!currentPlaybackStopRequested &&
            _ownsPlaybackReplacement(replacement) &&
            _media3PrimaryMediaOpened) {
          unawaited(_preloadNextEpisode());
        }
      }
    }
  }

  void _rememberFailedPlaybackCodecs() {
    final mediaSource = _target.mediaSources
        .where((source) => source.id == _target.mediaSourceId)
        .firstOrNull;
    final selectedAudio = _target.audioStreams
        .where((stream) => stream.index == _preferredAudioStreamIndex)
        .firstOrNull;
    final defaultAudio = _target.audioStreams
        .where((stream) => stream.isDefault)
        .firstOrNull;
    final video = _negotiationCodec(
      _inspectorSnapshot.videoCodec ?? mediaSource?.videoCodec,
    );
    final audio = _negotiationCodec(
      _inspectorSnapshot.audioCodec ??
          selectedAudio?.codec ??
          defaultAudio?.codec ??
          _target.audioStreams.firstOrNull?.codec,
    );
    if (video != null) _failedVideoCodecs.add(video);
    if (audio != null) _failedAudioCodecs.add(audio);
  }

  String? _negotiationCodec(String? value) {
    final codec = value?.trim().toLowerCase();
    if (codec == null || codec.isEmpty) return null;
    if (codec.contains('avc') || codec.contains('h264')) return 'h264';
    if (codec.contains('hevc') || codec.contains('h265')) return 'hevc';
    if (codec.contains('av01') || codec.contains('av1')) return 'av1';
    if (codec.contains('vp9')) return 'vp9';
    if (codec.contains('vp8')) return 'vp8';
    if (codec.contains('eac3')) return 'eac3';
    if (codec.contains('ac3')) return 'ac3';
    if (codec.contains('aac')) return 'aac';
    if (codec.contains('opus')) return 'opus';
    if (codec.contains('vorbis')) return 'vorbis';
    if (codec.contains('flac')) return 'flac';
    if (codec.contains('mp3') || codec.contains('mpeg audio')) return 'mp3';
    return null;
  }

  void _finishInteractiveRefreshFailure(
    PlaybackRunToken replacement,
    String message, {
    String? retryReason,
  }) {
    if (!_ownsPlaybackReplacement(replacement)) return;
    _refreshView(() => _buffering = false);
    final diagnostic = _recordPlaybackDiagnostic(
      message,
      category: 'negotiation',
    );
    _showPlaybackError(
      context.l10n.format('{reason}失败：{error}', {
        'reason': context.l10n.text(retryReason ?? '切换播放设置'),
        'error': context.l10n.text(diagnostic.message),
      }),
      category: 'negotiation',
    );
  }

  List<_Track> _tracksFromEvent(Object? value) {
    final values = value as List<dynamic>? ?? const [];
    return values
        .cast<Map<dynamic, dynamic>>()
        .map(
          (track) => _Track(
            groupIndex: (track['groupIndex'] as num?)?.toInt(),
            trackIndex: (track['trackIndex'] as num?)?.toInt(),
            id: track['id'] as String?,
            label: track['label'] as String? ?? context.l10n.text('未知音轨'),
            language: track['language'] as String?,
            selected: track['selected'] as bool? ?? false,
          ),
        )
        .toList();
  }
}
