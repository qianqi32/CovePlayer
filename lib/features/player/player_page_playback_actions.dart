part of 'player_page.dart';

extension _PlayerPagePlaybackActions on _PlayerPageState {
  Future<void> _downloadNextEpisode(MediaItem next) async {
    final run = _playbackRuns.snapshot();
    final server = _activeServer;
    final id = OfflineDownloads.idFor(server.id, next.id);
    bool stillWanted() => mounted && !_isLeaving && !_switchingItem &&
        _playbackRuns.isCurrent(run) && widget.preferences.downloadNextEpisode &&
        SeriesDownloads.shared.rule(SeriesDownloads.shared.key(server, next.seriesId!)) == null &&
        widget.sessionController?.servers.any((current) =>
            current.id == server.id && current.userId == server.userId &&
            current.token == server.token) == true;
    try {
      if (!stillWanted() ||
          (await OfflineDownloads.status(id)).state != OfflineDownloadState.none) {
        return;
      }
      final target = await _repository.downloadTarget(
        server, next.id, itemCanDownload: next.canDownload,
      );
      if (!mounted || !stillWanted()) return;
      await OfflineDownloads.enqueueMedia(
        server: server,
        entry: OfflineDownloadManifestEntry(
          downloadId: id, serverId: server.id, userId: server.userId, item: next,
        ),
        source: target.source,
        headers: target.headers,
        expectedBytes: target.contentLength,
        stillWanted: stillWanted,
      );
    } on Object catch (error) {
      if (!mounted || !stillWanted()) return;
      OfflinePlaybackProgress.logFailure('next_episode_download_failed', error);
      showCoveFeedback(context, error is OfflineDownloadStorageException
          ? '剩余空间不足，无法下载下一集' : '下一集自动下载失败，请在详情页重试');
    }
  }

  bool get _canSelectPlaybackRoute =>
      _isServerPlayback &&
      !_target.isLive &&
      _activeServer.kind.hasRoutes &&
      _repository.playbackRouteUrls(_activeServer).length > 1;

  Future<void> _showPlaybackRoutes() async {
    if (!_canSelectPlaybackRoute ||
        _refreshingStream ||
        _switchingItem ||
        _switchingEngine ||
        _isLeaving) {
      return;
    }
    final server = _activeServer;
    final run = _playbackRuns.run;
    final routes = _repository.playbackRouteUrls(server);
    final reportUrl = _target.reportServerUrl;
    final current =
        _playbackRouteUrl ??
        routes
            .where((url) => reportUrl == url || reportUrl == '$url/emby')
            .firstOrNull ??
        server.url;
    final title = context.l10n.text('播放线路');
    final route = await showCoveChoiceDialog<String>(
      context,
      title: title,
      value: current,
      presentation: CoveChoicePresentation.adaptiveSheet,
      choices: [
        for (final url in routes)
          CoveChoiceOption(
            value: url,
            label: context.l10n.text(
              server.manualRoutes
                      .where((route) => route.url == url)
                      .firstOrNull
                      ?.name ??
                  (url == server.url
                      ? server.routeName
                      : Uri.parse(url).host),
            ),
            description: Uri.parse(url).origin,
          ),
      ],
    );
    if (!mounted ||
        run != _playbackRuns.run ||
        route == null ||
        route == current) {
      return;
    }
    await _refreshPlaybackTarget(
      routeUrl: route,
      retryReason: '切换播放线路',
      preserveCurrentOnFailure: true,
    );
  }

  Future<void> _playPrevious() => _switchTo(_queueIndex - 1);
  Future<void> _playNext() => _switchTo(_nextQueueIndex);

  bool get _nextPreloadAvailable => _usesMpv
      ? !kIsWeb && _preferences.mpvPreloadNextEpisode &&
          _preferences.mpvStreamingCacheSize != StreamingCacheSize.off
      : _preferences.exoPreloadNextEpisode &&
      _preferences.exoStreamingCacheSize != StreamingCacheSize.off &&
      !_preferences.exoClearCacheAfterPlayback;

  void _cancelNextPreload({
    bool keepPreparedSource = false,
    String reason = 'target_changed',
  }) {
    _nextPreloadGeneration += 1;
    unawaited(_mpvPreloadRelay?.dispose());
    _mpvPreloadRelay = null;
    final session = _nextPreloadSession;
    final attemptId = _nextPreloadAttemptId;
    final abort = _nextPreloadAbort;
    _nextPreloadAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
    _nextPreloadSession = null;
    _nextPreloadAttemptId = null;
    if (_nextPreloadResolving || attemptId != null) {
      _nextPreloadResolving = false;
      _recordNextPreload('cancel_requested', reason: reason);
    }
    if (!_usesMpv && _isAndroid && session != null &&
        (attemptId != null || !keepPreparedSource)) {
      unawaited(Media3Video.cancelPreload(session, attemptId: attemptId));
    }
  }

  Future<void> _preloadNextEpisode() async {
    if (!mounted ||
        _isLeaving ||
        !_acceptsPlaybackEvents ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream) {
      return;
    }
    final sessionId = _media3SessionId;
    if (_nextPreloadSession == sessionId) return;
    if (!_usesMdk && _nextPreloadAvailable && _isServerPlayback &&
        !_target.isLive && _nextQueueIndex < _queue.length) {
      final bufferedToEnd = _duration > Duration.zero &&
          _bufferedPosition >= _duration - const Duration(milliseconds: 500);
      if (!_primaryFirstFrameRendered || !_playing || _buffering ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          (!bufferedToEnd && _inspectorSnapshot.bufferAhead < const Duration(seconds: 5))) {
        return;
      }
    }
    _nextPreloadSession = sessionId;
    final generation = ++_nextPreloadGeneration;
    String? reason;
    if ((!_isAndroid && !_usesMpv) || kIsWeb ||
        _usesMdk ||
        !_isServerPlayback ||
        _target.isLive) {
      reason = 'unsupported_playback';
    } else if (_usesMpv ? !_preferences.mpvPreloadNextEpisode : !_preferences.exoPreloadNextEpisode) {
      reason = 'disabled';
    } else if ((_usesMpv ? _preferences.mpvStreamingCacheSize : _preferences.exoStreamingCacheSize) == StreamingCacheSize.off) {
      reason = 'cache_disabled';
    } else if (!_usesMpv && _preferences.exoClearCacheAfterPlayback) {
      reason = 'cache_cleared_after_playback';
    } else if (_nextQueueIndex >= _queue.length) {
      reason = 'no_next_episode';
    }
    if (reason != null) {
      _recordNextPreload('skipped', reason: reason);
      return;
    }
    final next = _queue[_nextQueueIndex];
    final playbackContext = _playbackRuns.snapshot();
    final cacheClearGeneration = Media3Video.streamingCacheClearGeneration;
    if (next.type.toLowerCase() == 'audio') {
      _recordNextPreload('skipped', reason: 'audio');
      return;
    }
    _nextPreloadAttemptId = generation;
    final abort = Completer<void>();
    _nextPreloadAbort = abort;
    final savedSelection = widget.preferences.playbackSelection(
      _activeServer.id,
      _activeServer.userId,
      next.id,
      seriesId: next.seriesId,
      seasonId: next.seasonId,
    );
    _nextPreloadResolving = true;
    _recordNextPreload('resolving');
    final negotiation = Stopwatch()..start();
    try {
      final target = await _repository.playbackTarget(
        _activeServer,
        next.id,
        routeUrl: _playbackRouteUrl,
        preferences: _preferences,
        runtime: _runtime,
        preloadOnly: true,
        maxStreamingBitrateMbps: _sessionMaxStreamingBitrateMbps,
        abortTrigger: abort.future,
        mediaSourceFingerprint: savedSelection.sourceDefault == true
            ? null
            : savedSelection.source,
      );
      negotiation.stop();
      if (!mounted ||
          _isLeaving ||
          !_acceptsPlaybackEvents ||
          _usesMdk ||
          !_nextPreloadAvailable ||
          generation != _nextPreloadGeneration ||
          !_playbackRuns.isCurrent(playbackContext) ||
          sessionId != _media3SessionId ||
          _nextQueueIndex >= _queue.length ||
          _queue[_nextQueueIndex].id != next.id) {
        return;
      }
      _inspectorSnapshot = _inspectorSnapshot.copyWith(
        preloadNegotiationMs: negotiation.elapsedMilliseconds,
      );
      if (cacheClearGeneration != Media3Video.streamingCacheClearGeneration) {
        _recordNextPreload('canceled', reason: 'cache_clear_requested');
        return;
      }
      if (target.isLive) {
        _recordNextPreload('skipped', reason: 'live');
        return;
      }
      _nextPreloadResolving = false;
      // 远程点播清单仅接受协商返回的直放源，普通文件仍要求同源固定地址。
      final url = target.source;
      final serverUrl = Uri.tryParse(_playbackRouteUrl ?? _activeServer.url);
      final query = <String, List<String>>{};
      for (final entry in url.queryParametersAll.entries) {
        (query[entry.key.toLowerCase()] ??= []).addAll(entry.value);
      }
      final pathPattern = RegExp(
        '/videos/${RegExp.escape(next.id.toLowerCase())}/stream(?:\\.[a-z0-9]+)?\$',
      );
      final adaptive = target.sourceMimeType != null;
      final remoteManifest = adaptive && target.isRemoteDirectSource &&
          (url.scheme == 'https' || url.scheme == 'http') && url.userInfo.isEmpty &&
          !RegExp(r'/videos/[^/]+/master\.m3u8$', caseSensitive: false).hasMatch(url.path) &&
          !query.containsKey('playsessionid') && target.mediaSourceId.isNotEmpty;
      // 服务端也可能把协商返回的固定 stream 地址标记为 DirectStream。
      // 仍须通过下方同源、静态标记、版本和查询参数校验。
      final negotiatedFile = target.playMethod == 'DirectStream' &&
          !target.isRemoteDirectSource && !adaptive;
      // Emya 的静态 STRM 重定向在协商结果中标为 DirectStream。
      final manifestRedirect = remoteManifest && target.playMethod == 'DirectStream' &&
          serverUrl != null && url.scheme == serverUrl.scheme &&
          url.host == serverUrl.host && url.port == serverUrl.port &&
          url.path.toLowerCase().endsWith('/videos/${next.id.toLowerCase()}/original.strm');
      if (target.playMethod != 'DirectPlay' && !negotiatedFile && !manifestRedirect) {
        reason = 'unsupported_play_method';
      } else if (adaptive && _usesMpv) {
        reason = 'unsupported_stream';
      } else if (remoteManifest) {
        reason = null;
      } else if (serverUrl == null ||
          url.scheme != serverUrl.scheme ||
          url.host != serverUrl.host ||
          url.port != serverUrl.port) {
        reason = 'different_origin';
      } else if (!pathPattern.hasMatch(url.path.toLowerCase())) {
        reason = 'unsupported_path';
      } else if (query['static']?.singleOrNull?.toLowerCase() != 'true') {
        reason = 'non_static_stream';
      } else if (target.mediaSourceId.isEmpty ||
          query['mediasourceid']?.singleOrNull != target.mediaSourceId) {
        reason = 'media_source_mismatch';
      } else if (query.containsKey('deviceid') &&
          query['deviceid']?.singleOrNull != _activeServer.deviceId.trim()) {
        reason = 'device_mismatch';
      } else if (query.containsKey('tag') &&
          (query['tag']?.singleOrNull?.trim().isEmpty ?? true)) {
        reason = 'invalid_tag';
      } else if (query.keys.any(
        (key) => !const {
          'static',
          'mediasourceid',
          'deviceid',
          'tag',
          'api_key',
          'apikey',
        }.contains(key),
      )) {
        reason = 'unsupported_query';
      }
      if (reason != null) {
        _recordNextPreload('skipped', reason: reason);
        return;
      }
      if (_usesMpv) {
        final duration = target.mediaDuration;
        if (target.resumePosition > Duration.zero &&
            (duration == null || duration <= target.resumePosition)) {
          _recordNextPreload('skipped', reason: 'resume_offset');
          return;
        }
        final relay = MpvTlsRelay(url, MpvNetworkPolicy.requestHeadersFor(
          target.mediaHeaders.isEmpty ? target.headers : target.mediaHeaders,
        ), cache: MpvOnlineCache(_media3CacheScope(_activeServer, next.id, target.mediaSourceId),
            _preferences.mpvStreamingCacheSize.bytes));
        _mpvPreloadRelay = relay;
        _recordNextPreload('started');
        try {
          final bytes = await relay.preload(
            8 * 1024 * 1024, target.resumePosition, duration,
          );
          if (generation == _nextPreloadGeneration && mounted && !_isLeaving) {
            _nextPreloadAttemptId = null;
            _recordNextPreload('completed', bytes: bytes);
          }
        } finally {
          if (identical(_mpvPreloadRelay, relay)) _mpvPreloadRelay = null;
          await relay.dispose();
        }
        return;
      }
      final status = await Media3Video.preloadNext(
        sessionId: sessionId,
        attemptId: generation,
        url: target.source,
        sourceMimeType: target.sourceMimeType,
        headers: target.mediaHeaders.isEmpty
            ? target.headers
            : target.mediaHeaders,
        cacheScopeKey: _media3CacheScope(
          _activeServer,
          next.id,
          target.mediaSourceId,
        ),
        maximumBytes: 8 * 1024 * 1024,
        startPosition: target.resumePosition,
        ignoreInvalidCertificates: widget.preferences.ignoreInvalidCertificates,
      );
      if (generation == _nextPreloadGeneration &&
          (status != 'started' || _inspectorSnapshot.preloadStatus == 'resolving')) {
        _recordNextPreload(
          status == 'started' ? status : 'skipped',
          reason: status == 'started' ? null : status,
        );
      }
    } on Object {
      if (generation == _nextPreloadGeneration) {
        if (negotiation.isRunning) {
          _inspectorSnapshot = _inspectorSnapshot.copyWith(
            preloadNegotiationMs: negotiation.elapsedMilliseconds,
          );
        }
        if (cacheClearGeneration != Media3Video.streamingCacheClearGeneration) {
          _recordNextPreload('canceled', reason: 'cache_clear_requested');
        } else {
          _recordNextPreload(
            'failed',
            reason: _nextPreloadResolving
                ? 'preload_negotiation_failed'
                : 'preload_request_failed',
          );
        }
      }
    } finally {
      if (identical(_nextPreloadAbort, abort)) _nextPreloadAbort = null;
      if (generation == _nextPreloadGeneration) _nextPreloadResolving = false;
    }
  }

  void _recordNextPreload(String status, {String? reason, int? bytes}) {
    if (status == 'skipped' || status == 'failed' || status == 'canceled') {
      _nextPreloadAttemptId = null;
    }
    _inspectorSnapshot = _inspectorSnapshot.copyWith(
      preloadStatus: status,
      preloadReason: reason,
      preloadBytes: bytes,
      resetPreloadTiming: status == 'resolving' ||
          (status == 'skipped' && _nextPreloadAbort == null),
      clearPreloadDetails: true,
    );
    if (mounted && !_isLeaving) _playbackStatisticsRefresh.value++;
    _sessionDiagnostics.recordPreload(status: status, reason: reason, bytes: bytes);
    RuntimeDiagnosticLog.instance.record(
      level: status == 'failed'
          ? RuntimeDiagnosticLevel.warning
          : RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'next_episode_preload',
      fields: {'status': status, 'reason': reason},
    );
  }

  Future<PlaybackTarget> _resolveEpisodeTarget(
    bool preferPreloadedFile,
    Future<PlaybackTarget> Function(bool directOnly) negotiate,
  ) async {
    // 重新协商直放，避免服务器优先返回无法复用静态文件缓存的会话地址。
    if (preferPreloadedFile) {
      try {
        final direct = await negotiate(true);
        if (!direct.isLive && direct.playMethod != 'Transcode') return direct;
      } on PlaybackException {
        // 版本或能力已变化，按正常播放能力重新选择。
      }
    }
    return negotiate(false);
  }

  Future<bool> _confirmOriginalBitrate(PlaybackBitrateLimitException error) {
    final text = context.l10n;
    return showCoveConfirmationDialog(context,
      title: text.text('以原码率播放？'),
      message: text.text('媒体码率约 {source} Mbps，超过当前 {limit} Mbps 上限。服务器没有提供转码流；继续播放可能增加移动流量消耗。')
          .replaceAll('{source}', (error.sourceBitrate / 1000000).toStringAsFixed(1))
          .replaceAll('{limit}', (error.limit / 1000000).toStringAsFixed(0)),
      confirmLabel: text.text('仅本次直流播放'),
    );
  }

  Future<void> _switchTo(
    int index, {
    List<MediaItem>? queue,
    Server? server,
    String? mediaSourceId,
    Duration? startPosition,
    bool recoveringSource = false,
  }) async {
    final keepPresentation = server != null && startPosition != null;
    final keepPaused = keepPresentation && !_playing && !_buffering;
    final nextQueue = queue ?? _queue;
    final targetServer = server ?? _activeServer;
    final switchingServer = targetServer.id != _activeServer.id ||
        targetServer.userId != _activeServer.userId;
    if (_switchingItem || _switchingEngine || _refreshingStream ||
        _isLeaving ||
        index < 0 ||
        index >= nextQueue.length ||
        (queue != null && !identical(queue, _queue) && _isLocalPlayback)) {
      return;
    }
    final switchTimer = switchingServer || nextQueue[index].id != _currentItem?.id
        ? (Stopwatch()..start())
        : null;
    _stopAiTranslation();
    final switchingToNext = !switchingServer && identical(nextQueue, _queue) &&
        index == _nextQueueIndex && _nextPreloadAvailable;
    final preferPreloadedFile = switchingToNext && mediaSourceId == null &&
        _nextPreloadSession == _media3SessionId &&
        _inspectorSnapshot.preloadStatus == 'completed';
    _cancelNextPreload(keepPreparedSource: switchingToNext);
    _dismissPlaybackErrorFeedback();
    _cancelNextEpisode();
    _networkFailurePlaybackRun = null;
    _sleepTimer.cancelForPlaybackReplacement();
    _cancelTransientPlayerInteractions();
    _completedDuringItemSwitch = false;
    _switchingItem = true;
    final replacement = _playbackRuns.beginReplacement();
    final item = nextQueue[index];
    var acknowledgeSimklFailure = false;
    var switchCommitted = false;
    var currentPlaybackStopRequested = false;
    Future<void> waitForNativeCompletion() async {
      final completion = _pendingNativeCompletion;
      if (completion?.run == replacement.run) await completion!.future;
    }

    final savedSelection = _isLocalPlayback
        ? const PlaybackSelectionPreference()
        : widget.preferences.playbackSelection(
            targetServer.id,
            targetServer.userId,
            item.id,
            seriesId: item.seriesId,
            seasonId: item.seasonId,
          );
    try {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (_isLocalPlayback) {
        final session = widget.localSession!;
        final resource = session.queue.items[index];
        MediaPlayback? resolvedPlayback;
        var adoptedPlayback = false;
        try {
          final playback = await session.source.resolvePlayback(resource.ref);
          resolvedPlayback = playback;
          if (!_ownsPlaybackReplacement(replacement)) return;
          currentPlaybackStopRequested = true;
          final stopped = await _endCurrentPlaybackForReplacement(
            replacement,
            _position,
          );
          if (!stopped || !_ownsPlaybackReplacement(replacement)) return;
          await waitForNativeCompletion();
          if (!_ownsPlaybackReplacement(replacement)) return;
          if (!_playbackRuns.commit(replacement)) return;
          switchCommitted = true;
          if (_completedDuringItemSwitch) {
            unawaited(_recordLocalProgress(completed: true));
          }
          _localPlaybackCompleted = false;
          _ownedPlaybackPlans.add(playback);
          adoptedPlayback = true;
          _updatePlayerState(() {
            _cancelEmbyDanmakuLoad();
            _source = _localPlayerSource(resource, playback, const []);
            _externalAudioFailures = _source.externalAudioFailures;
            _skippedSegmentIds.clear();
            _currentItem = _localMediaItem(resource);
            _programDetailItem = null;
            _target = _localPlaybackTarget(resource, playback).copyWith(
              resumePosition: startPosition ?? playback.resumePosition,
            );
            _manualMarkerItemId = null;
            _manualIntroStart = null;
            _manualIntroEnd = null;
            _manualIntroDraftStart = null;
            _manualOutroStart = null;
            unawaited(_loadManualMarkers());
            _queueIndex = index;
            if (widget.preferences.playerUiPreferences.speedCarryMode ==
                SpeedCarryMode.currentItem) {
              _speed = _preferences.defaultSpeed;
            }
            _position = startPosition ?? playback.resumePosition;
            _duration = resource.duration ?? Duration.zero;
            _bufferedPosition = Duration.zero;
            _audioTracks = const [];
            _subtitleTracks = const [];
            _mpvCoreCapabilities = const MpvCoreCapabilities.unknown();
            _mpvAnime4kPlan = null;
            _preferredSourceFingerprint = null;
            _mediaSourceLocked = false;
            _triedAlternateRoute = false;
            _attemptedMediaSourceIds.clear();
            _preferredAudioStreamIndex = null;
            _preferredSubtitleStreamIndex = null;
            _preferredSecondarySubtitleStreamIndex = null;
            _clearNonMpvSecondarySubtitle();
            _secondarySubtitleSelectionDisabled = false;
            _localSavedSelection = widget.preferences.playbackSelection(
              'local:${session.source.descriptor.id}',
              'local',
              resource.ref.resourceId,
              seriesId: localDirectorySelectionScope(resource, playback.uri),
            );
            _subtitleSelectionDisabled =
                _localSavedSelection?.subtitlesDisabled == true;
            _danmakuTracks = _tracksForSource(_source);
            _danmakuLoadState = _danmakuCommentCount == 0
                ? _DanmakuLoadState.empty
                : _DanmakuLoadState.loaded;
            _danmakuLoadError = null;
            _sessionDanmakuEnabled =
                widget.initialDanmakuEnabled ?? _preferences.danmakuEnabled;
            _loadingDanmakuFromApi = false;
            _danmakuLoadGeneration += 1;
            _dynamicBlackBarCropEnabled = false;
            _nativePrimaryMediaOpened = false;
            _media3PrimaryMediaOpened = false;
            _primaryFirstFrameRendered = false;
            _startupTimeoutRetryUsed = false;
            _automaticPrematureEndRecoveryAttempts = 0;
            _prematureEndRecoveryBaseline = null;
            _appliedAudioLanguage = false;
            _appliedSubtitleLanguage = false;
            _appliedSecondarySubtitleLanguage = false;
            _appliedInitialAudioSelection = false;
            _appliedInitialSubtitleSelection = false;
            _seekPreview = null;
            _playing = true;
            _buffering = true;
            _refreshedCurrentStream = false;
            _remoteDirectFallbackAttempted = false;
            _beginInspectorSession(switchTimer: switchTimer);
          });
          _loadPlaybackMetadata(_target);
          _armPrimaryMediaStartupTimeout();
          unawaited(_loadDanmakuForCurrentItem());
          return;
        } finally {
          if (!adoptedPlayback && resolvedPlayback != null) {
            await _releasePlayback(resolvedPlayback);
          }
        }
      }
      var simklPlayback = _privatePlayback ? null : _simklPlayback;
      if (!_privatePlayback && startPosition == null) {
        final previousSyncSucceeded = await _simklPlaybackReporter
            .waitForPending();
        acknowledgeSimklFailure = !previousSyncSucceeded;
        if (!_ownsPlaybackReplacement(replacement) || !mounted) return;
        simklPlayback = await resolveSimklPlayback(
          context: context,
          simkl: widget.preferences.simkl,
          repository: _repository,
          server: targetServer,
          item: item,
          series: switchingServer ? null : _programDetailItem,
          serverPosition: null,
          previousSyncFailed: !previousSyncSucceeded,
        );
        if (!_ownsPlaybackReplacement(replacement) || simklPlayback == null) {
          return;
        }
      }
      int? bitrateOverrideMbps = _sessionMaxStreamingBitrateMbps;
      Future<PlaybackTarget> resolveSwitchTarget(int? maxBitrateMbps) =>
          _resolveEpisodeTarget(preferPreloadedFile, (directOnly) {
            return _repository.playbackTarget(
              targetServer,
              item.id,
              routeUrl: switchingServer ? null : _playbackRouteUrl,
              preloadOnly: directOnly,
              preferences: _preferences,
              runtime: _runtime,
              mediaSourceId: mediaSourceId,
              startPosition: startPosition ?? simklPlayback?.position,
              maxStreamingBitrateMbps: maxBitrateMbps,
              mediaSourceFingerprint: savedSelection.sourceDefault == true
                  ? null
                  : savedSelection.source,
            );
          });
      late PlaybackTarget target;
      try {
        target = await resolveSwitchTarget(bitrateOverrideMbps);
      } on PlaybackBitrateLimitException catch (error) {
        if (!mounted || !_ownsPlaybackReplacement(replacement)) return;
        final ok = await _confirmOriginalBitrate(error);
        if (!ok || !mounted || !_ownsPlaybackReplacement(replacement)) return;
        bitrateOverrideMbps = (error.sourceBitrate / 1000000).ceil() + 1;
        target = await resolveSwitchTarget(bitrateOverrideMbps);
      }
      if (!_ownsPlaybackReplacement(replacement)) return;
      final preferredSourceFingerprint = mediaSourceId != null
          ? target.mediaSourceFingerprint
          : savedSelection.sourceDefault == true
          ? null
          : savedSelection.source;
      final mediaSourceLocked =
          mediaSourceId != null ||
          (savedSelection.sourceDefault != true &&
              savedSelection.source != null);
      final preferredAudioStreamIndex = savedSelection.audioDefault == true
          ? null
          : _streamIndexForFingerprint(
                  target.audioStreams,
                  savedSelection.audio,
                ) ??
                _defaultStreamIndex(target.audioStreams);
      final preferredSubtitleStreamIndex =
          savedSelection.subtitlesDisabled == true ||
              savedSelection.primarySubtitleDefault == true
          ? null
          : _streamIndexForFingerprint(
                  target.subtitleStreams,
                  savedSelection.primarySubtitle,
                ) ??
                _defaultStreamIndex(target.subtitleStreams);
      final preferredSecondarySubtitleStreamIndex =
          savedSelection.secondarySubtitleDisabled == true
          ? null
          : _streamIndexForFingerprint(
              target.subtitleStreams,
              savedSelection.secondarySubtitle,
            );
      final previousSource = switchingServer && !recoveringSource
          ? (
              server: _activeServer,
              queue: _queue,
              index: _queueIndex,
              position: _position,
              mediaSourceId: _target.mediaSourceId,
            )
          : null;
      final previousPosition = _position;
      final previousDuration = _duration;
      currentPlaybackStopRequested = true;
      final stopped = await _endCurrentPlaybackForReplacement(
        replacement,
        previousPosition,
      );
      if (!stopped || !_ownsPlaybackReplacement(replacement)) return;
      await waitForNativeCompletion();
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!_playbackRuns.commit(replacement)) return;
      _pauseOnFrameRun = keepPaused ? _playbackRuns.run : null;
      _pendingDecoder = null;
      switchCommitted = true;
      if (_completedDuringItemSwitch) _recordCurrentTraktCompletion();
      if (switchingServer || item.id != _currentItem?.id) {
        if (!_privatePlayback) {
          _weTrakr?.stop(position: previousPosition, duration: previousDuration, completed: _completedDuringItemSwitch);
          unawaited(_traktPlaybackReporter.flushStop(
          item: _currentItem,
          position: previousPosition,
          duration: previousDuration,
        ));
        }
        _completedHistoryAccounts.clear();
        _historyAttempts.clear();
      }
      if (!_privatePlayback) {
        if (startPosition != null) {
          _simklPlaybackReporter.switchSource(
            itemId: item.id,
            serverId: targetServer.id,
          );
        } else if (simklPlayback?.preserveRemoteProgress == true ||
            acknowledgeSimklFailure) {
          _simklPlaybackReporter.abandonSession();
        } else {
          _simklPlaybackReporter.stop(
            position: previousPosition,
            duration: previousDuration,
            completed: _completedDuringItemSwitch,
          );
        }
        if (acknowledgeSimklFailure && simklPlayback?.media == null) {
          _simklPlaybackReporter.acknowledgeFailure();
        }
      }
      _simklPlayback = simklPlayback;
      _activeServer = targetServer;
      if (switchingServer) _playbackRouteUrl = null;
      final displayPreference = widget.preferences.mediaDisplayPreference(
        targetServer.id,
        item.id,
      );
      _preferredSourceFingerprint = preferredSourceFingerprint;
      _mediaSourceLocked = mediaSourceLocked;
      _sessionMaxStreamingBitrateMbps = bitrateOverrideMbps;
      _triedAlternateRoute = false;
      _attemptedMediaSourceIds
        ..clear()
        ..add(target.mediaSourceId);
      if (keepPresentation) {
        _preferredAudioStreamIndex = _matchingMediaStream(target.audioStreams,
            _preferredMediaStream(_audioTracks,_target.audioStreams,_preferredAudioStreamIndex))?.index ?? preferredAudioStreamIndex;
        _preferredSubtitleStreamIndex = _matchingMediaStream(target.subtitleStreams,
            _preferredMediaStream(_subtitleTracks,_target.subtitleStreams,_preferredSubtitleStreamIndex))?.index ?? preferredSubtitleStreamIndex;
        _preferredSecondarySubtitleStreamIndex = _matchingMediaStream(target.subtitleStreams,
            _target.subtitleStreams.where((s) => s.index == _preferredSecondarySubtitleStreamIndex).firstOrNull)?.index;
      } else {
        _preferredAudioStreamIndex = preferredAudioStreamIndex;
        _preferredSubtitleStreamIndex = preferredSubtitleStreamIndex;
        _preferredSecondarySubtitleStreamIndex = preferredSecondarySubtitleStreamIndex;
        _secondarySubtitleSelectionDisabled = savedSelection.secondarySubtitleDisabled == true;
        _subtitleSelectionDisabled = savedSelection.subtitlesDisabled == true;
      }
      _updatePlayerState(() {
        _cancelEmbyDanmakuLoad();
        _previousPlaybackSource = previousSource;
        _clearNonMpvSecondarySubtitle();
        _source = PlayerSource(
          url: target.source,
          title: item.title,
          subtitle: nextQueue.length < 2
              ? item.seriesName
              : context.l10n.format('第 {index} 集 / 共 {total} 集', {
                  'index': index + 1,
                  'total': nextQueue.length,
                }),
          artworkUri: _artworkForTarget(target, item),
          headers: target.headers,
          mediaHeaders: target.mediaHeaders,
          externalSubtitles: _mergePlayerSubtitles(
            _externalSubtitlesForTarget(
              target,
              primarySubtitleStreamIndex: _preferredSubtitleStreamIndex,
              secondarySubtitleStreamIndex:
                  _preferredSecondarySubtitleStreamIndex,
              burnedSubtitleStreamIndex: target.burnedSubtitleStreamIndex(
                _preferredSubtitleStreamIndex,
                PlaybackSubtitleMode.automatic,
                subtitlesDisabled: _subtitleSelectionDisabled,
              ),
              subtitlesDisabled: _subtitleSelectionDisabled,
            ),
            switchingServer
                ? const <PlayerSubtitle>[]
                : _source.externalSubtitles.where(
                    (subtitle) =>
                        (subtitle.url.scheme == 'file' ||
                            subtitle.url.scheme == 'content') &&
                        (item.id == _target.itemId ||
                            !(subtitle.url.pathSegments.contains('translated_subtitles') ||
                                subtitle.url.pathSegments.contains('converted_subtitles') ||
                                _automaticSubtitleBindings.values.any(
                                  (binding) => binding.converted.url == subtitle.url))),
                  ),
          ),
          externalAudioFailures: const [],
          danmakuComments: const [],
        );
        _skippedSegmentIds.clear();
        _currentItem = item;
        _programDetailItem = null;
        _target = target;
        _manualMarkerItemId = null;
        _manualIntroStart = null;
        _manualIntroEnd = null;
        _manualIntroDraftStart = null;
        _manualOutroStart = null;
        unawaited(_loadManualMarkers());
        _queue = nextQueue;
        _queueIndex = index;
        if (!keepPresentation) {
          _resizeMode = displayPreference.resizeMode ?? _preferences.defaultResizeMode;
          _videoZoom = displayPreference.videoZoom ?? 1;
          if (widget.preferences.playerUiPreferences.speedCarryMode == SpeedCarryMode.currentItem) {
            _speed = _preferences.defaultSpeed;
          }
        }
        _position = target.resumePosition;
        _duration = _knownPlaybackDuration();
        _bufferedPosition = Duration.zero;
        _audioTracks = const [];
        _externalAudioFailures = const [];
        _subtitleTracks = const [];
        _mpvCoreCapabilities = const MpvCoreCapabilities.unknown();
        _mpvAnime4kPlan = null;
        _danmakuTracks = const [];
        _danmakuLoadState = _DanmakuLoadState.empty;
        _danmakuLoadError = null;
        if (!keepPresentation) {
          _sessionDanmakuEnabled = widget.initialDanmakuEnabled ?? _preferences.danmakuEnabled;
        }
        _loadingDanmakuFromApi = false;
        _danmakuLoadGeneration += 1;
        _dynamicBlackBarCropEnabled = false;
        _nativePrimaryMediaOpened = false;
        _media3PrimaryMediaOpened = false;
        _primaryFirstFrameRendered = false;
        _startupTimeoutRetryUsed = false;
        _automaticPrematureEndRecoveryAttempts = 0;
        _prematureEndRecoveryBaseline = null;
        _appliedAudioLanguage = false;
        _appliedSubtitleLanguage = false;
        _appliedSecondarySubtitleLanguage = false;
        _appliedInitialAudioSelection = false;
        _appliedInitialSubtitleSelection = false;
        _seekPreview = null;
        _playing = true;
        _buffering = true;
        _refreshedCurrentStream = false;
        _remoteDirectFallbackAttempted = false;
        _beginInspectorSession(switchTimer: switchTimer);
      });
      if (_usesNativeVideo) _nativeReporter = _createNativeReporter(target);
      unawaited(_loadProgramDetailItem(item));
      _armPrimaryMediaStartupTimeout();
      _loadPlaybackMetadata(target);
      unawaited(_loadDanmakuForCurrentItem());
    } on http.RequestAbortedException {
      if (_ownsPlaybackReplacement(replacement)) {
        final diagnostic = _recordPlaybackDiagnostic(
          '播放请求已取消，请重试。',
          category: 'queue',
        );
        _showPlaybackError(diagnostic.message, category: 'queue');
      }
    } on MediaServerException catch (error) {
      if (_ownsPlaybackReplacement(replacement)) {
        final diagnostic = _recordPlaybackDiagnostic(
          error.message,
          category: 'queue',
        );
        _showPlaybackError(diagnostic.message, category: 'queue');
      }
    } on PlaybackException catch (error) {
      if (_ownsPlaybackReplacement(replacement)) {
        final diagnostic = _recordPlaybackDiagnostic(
          error.message,
          category: 'queue',
        );
        _showPlaybackError(diagnostic.message, category: 'queue');
      }
    } on MediaSourceException catch (error) {
      if (_ownsPlaybackReplacement(replacement)) {
        final diagnostic = _recordPlaybackDiagnostic(
          error.message,
          category: 'queue',
        );
        _showPlaybackError(diagnostic.message, category: 'queue');
      }
    } finally {
      try {
        if (!switchCommitted && _ownsPlaybackReplacement(replacement)) {
          await waitForNativeCompletion();
        }
      } finally {
        _switchingItem = false;
        final completedDuringSwitch = _completedDuringItemSwitch;
        _completedDuringItemSwitch = false;
        if (!switchCommitted && _ownsPlaybackReplacement(replacement)) {
          if (completedDuringSwitch) {
            _onCompleted();
          } else {
            _updateSimklPlayback();
            if (!currentPlaybackStopRequested && _media3PrimaryMediaOpened) {
              unawaited(_preloadNextEpisode());
            }
          }
        }
      }
    }
  }

  Future<void> _switchToMpv({required String reason}) =>
      _switchPlaybackEngine(PlayerEnginePreference.mpv, reason: reason);

  Future<void> _togglePlaybackEngine([BuildContext? anchorContext]) async {
    if (!_supportsInSessionEngineSwitch || _switchingEngine) return;
    String choiceLabel(PlayerEnginePreference choice) => switch (choice) {
      PlayerEnginePreference.exoPlayer => _playerEngineDisplayName('Media3'),
      PlayerEnginePreference.mdk => 'MDK',
      PlayerEnginePreference.mpv => 'MPV',
      PlayerEnginePreference.automatic => context.l10n.text('自动'),
    };

    final position = _isAndroid &&
            anchorContext != null &&
            anchorContext.mounted
        ? _playerMenuPosition(anchorContext)
        : null;
    if (position != null && anchorContext != null) {
      final menuWidth = _playerTouchMenuWidth(anchorContext);
      final selected = await showCoveCupertinoGlassMenu<PlayerEnginePreference>(
        context: anchorContext,
        position: position,
        constraints: BoxConstraints(
          minWidth: menuWidth,
          maxWidth: menuWidth,
          maxHeight: MediaQuery.sizeOf(anchorContext).height * .68,
        ),
        fallbackColor: const Color(0xFF1D1D20),
        borderColor: Colors.transparent,
        radius: 16,
        fitToContent: true,
        builder: (menuContext) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final choice in [
                PlayerEnginePreference.exoPlayer,
                PlayerEnginePreference.mdk,
                PlayerEnginePreference.mpv,
              ])
                CoveCupertinoGlassMenuRow(
                  minHeight: 48,
                  onPressed: () => Navigator.of(menuContext).pop(choice),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            choiceLabel(choice),
                            style: TextStyle(
                              color: choice == _engine
                                  ? const Color(0xFF53A4FF)
                                  : Colors.white,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (choice == _engine)
                          const Icon(
                            Icons.check_rounded,
                            color: Color(0xFF53A4FF),
                            size: 20,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      if (mounted && selected != null) await _switchPlaybackEngine(selected);
      return;
    }
    final selected = _isWindows
        ? await fluent.showDialog<PlayerEnginePreference>(
            context: context,
            barrierDismissible: true,
            builder: (dialogContext) => Theme(
              data: ThemeData.dark(useMaterial3: true),
              child: CoveWindowsFluentTheme(
                child: Builder(
                  builder: (context) {
                    final fluentTheme = fluent.FluentTheme.of(context);
                    return fluent.ContentDialog(
                      title: Text(context.l10n.text('播放内核')),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final choice in const [
                            PlayerEnginePreference.mdk,
                            PlayerEnginePreference.mpv,
                          ])
                            fluent.ListTile.selectable(
                              title: Text(choiceLabel(choice)),
                              subtitle: Text(
                                choice == PlayerEnginePreference.mdk
                                    ? context.l10n.text('硬解优先 · 低延迟响应')
                                    : context.l10n.text('强兼容 · 支持动漫滤镜与精准音画'),
                                style: fluentTheme.typography.caption?.copyWith(
                                  color: fluentTheme
                                      .resources
                                      .textFillColorSecondary,
                                ),
                              ),
                              selected: choice == _engine,
                              trailing: choice == _engine
                                  ? const Icon(Icons.check_rounded, size: 16)
                                  : null,
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(choice),
                            ),
                        ],
                      ),
                      actions: [
                        fluent.Button(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          child: Text(context.l10n.text('取消')),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          )
        : await showCoveAdaptiveSheet<PlayerEnginePreference>(
            _playerModalContext,
            interfaceStyle: _playerModalStyle(context),
            builder: (sheetContext) => _PlayerOverlayPanel(
              title: context.l10n.text('播放内核'),
              children: [
                for (final choice in [
                  if (_isAndroid) PlayerEnginePreference.exoPlayer,
                  PlayerEnginePreference.mpv,
                  PlayerEnginePreference.mdk,
                ])
                  _PlayerOverlayPanelAction(
                    icon: Icons.play_circle_outline,
                    label: choiceLabel(choice),
                    selected: choice == _engine,
                    onTap: () => Navigator.of(sheetContext).pop(choice),
                  ),
              ],
            ),
          );
    if (mounted && selected != null) await _switchPlaybackEngine(selected);
  }

  Future<void> _switchPlaybackEngine(
    PlayerEnginePreference targetEngine, {
    String reason = 'manual',
    DecoderPreference? decoder,
  }) async {
    final keepPaused = !_playing && !_buffering;
    if (_isBlurayIso && targetEngine != PlayerEnginePreference.mpv) {
      if (mounted) showCoveFeedback(context, '蓝光 ISO 需要使用 MPV 播放');
      return;
    }
    final switchingToNative =
        targetEngine == PlayerEnginePreference.mpv ||
        targetEngine == PlayerEnginePreference.mdk;
    final canSwitch = targetEngine == PlayerEnginePreference.mpv
        ? _canRecoverMedia3WithMpv
        : _supportsInSessionEngineSwitch;
    if (_switchingEngine || _switchingItem || _refreshingStream ||
        _isLeaving ||
        (decoder == null && (!canSwitch || targetEngine == _engine))) {
      return;
    }
    _stopAiTranslation();
    _cancelNextPreload();
    _dismissPlaybackErrorFeedback();
    _networkFailurePlaybackRun = null;
    _sleepTimer.cancelForPlaybackReplacement();
    _cancelTransientPlayerInteractions();
    _switchingEngine = true;
    final replacement = _playbackRuns.beginReplacement();
    final previousEngine = _engineLabel;
    final position = _isLocalPlayback && !_primaryMediaOpened
        ? _target.resumePosition
        : _position;
    final itemId = _target.itemId;
    final mediaSourceId = _target.mediaSourceId;
    final runtime = resolveCurrentPlaybackRuntime(targetEngine).runtime;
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
    int? switchedRun;
    try {
      if (!_ownsPlaybackReplacement(replacement)) return;
      final stopped = await _endCurrentPlaybackForReplacement(
        replacement,
        position,
        retainLocalPlayback: true,
      );
      if (!stopped || !_ownsPlaybackReplacement(replacement)) return;
      final target = (_isLocalPlayback || _source.offlineOnly)
          ? _target
          : await _repository.playbackTarget(
              _activeServer,
              itemId,
              routeUrl: _playbackRouteUrl,
              preferences: _preferences,
              runtime: runtime,
              mediaSourceId: mediaSourceId.isEmpty ? null : mediaSourceId,
              mediaSourceFingerprint: _preferredSourceFingerprint,
              audioStreamIndex: selectedAudioStream?.index,
              subtitleStreamIndex: selectedSubtitleStream?.index,
              startPosition: position,
              enableDirectPlay: !_remoteDirectFallbackAttempted,
            );
      if (!_ownsPlaybackReplacement(replacement)) return;
      final switchedTarget = target.copyWith(resumePosition: position);
      if (!_playbackRuns.commit(replacement)) return;
      _pendingDecoder = decoder;
      _pauseOnFrameRun = keepPaused ? _playbackRuns.run : null;
      _preferredSourceFingerprint =
          target.mediaSourceFingerprint ?? _preferredSourceFingerprint;
      _preferredAudioStreamIndex = _matchingMediaStream(
        target.audioStreams,
        selectedAudioStream,
      )?.index;
      _preferredSubtitleStreamIndex = _matchingMediaStream(
        target.subtitleStreams,
        selectedSubtitleStream,
      )?.index;
      _preferredSecondarySubtitleStreamIndex = _matchingMediaStream(
        target.subtitleStreams,
        selectedSecondarySubtitleStream,
      )?.index;
      _updatePlayerState(() {
        _cancelEmbyDanmakuLoad();
        _runtime = runtime;
        _clearNonMpvSecondarySubtitle();
        _engine = targetEngine;
        _target = switchedTarget;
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
                _subtitleMode,
                subtitlesDisabled: _subtitleSelectionDisabled,
              ),
              subtitlesDisabled: _subtitleSelectionDisabled,
            ),
            _source.externalSubtitles
                .where(
                  (subtitle) =>
                      subtitle.url.scheme == 'file' ||
                      subtitle.url.scheme == 'content',
                )
                .map(
                  (subtitle) => PlayerSubtitle(
                    url: subtitle.url,
                    label: subtitle.label,
                    codec: subtitle.codec,
                    selectedByDefault:
                        !_subtitleSelectionDisabled &&
                        subtitle.selectedByDefault,
                    cues: subtitle.cues,
                  ),
                ),
          ),
        );
        _externalAudioFailures = _source.externalAudioFailures;
        _position = position;
        _duration = _knownPlaybackDuration();
        _buffering = true;
        _audioTracks = const [];
        _subtitleTracks = const [];
        _mpvCoreCapabilities = const MpvCoreCapabilities.unknown();
        _mpvAnime4kPlan = null;
        _dynamicBlackBarCropEnabled = false;
        _nativePrimaryMediaOpened = false;
        _media3PrimaryMediaOpened = false;
        _primaryFirstFrameRendered = false;
        _startupTimeoutRetryUsed = reason == 'first_frame_timeout';
        _appliedAudioLanguage = false;
        _appliedSubtitleLanguage = false;
        _appliedSecondarySubtitleLanguage = false;
        _appliedInitialAudioSelection = false;
        _appliedInitialSubtitleSelection = false;
        _refreshedCurrentStream = false;
        _resetInspectorSnapshot();
        _inspectorSnapshot = _inspectorSnapshot.copyWith(engineReason: reason);
      });
      switchedRun = _playbackRuns.run;
      _armPrimaryMediaStartupTimeout();
      CrashReporter.instance.setPlaybackContext(
        engine: _engineLabel,
        playMethod: _target.playMethod,
      );
      _sessionDiagnostics.recordEngineSwitch(
        fromEngine: previousEngine,
        toEngine: _engineLabel,
        reason: reason,
      );
      if (switchingToNative) {
        await _cancelMedia3Events();
        if (!mounted || _isLeaving || switchedRun != _playbackRuns.run) return;
        if (_isServerPlayback) {
          _nativeReporter = _createNativeReporter(switchedTarget);
        }
      } else {
        await _listenToMedia3Events();
        if (!mounted || _isLeaving || switchedRun != _playbackRuns.run) return;
        Media3Video.control.invokeMethod<void>('requestNotifications');
        _control('setSpeed', {'speed': _speed});
        _control('setResizeMode', {'mode': _resizeMode});
        _control('setSeekMode', {'mode': _preferences.seekMode.name});
        _loadDuration();
      }
      _loadPlaybackMetadata(switchedTarget);
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.format('正在切换至 {engine} 播放器', {
            'engine': _playerEngineDisplayName(_engineLabel),
          }),
          severity: CoveFeedbackSeverity.info,
        );
      }
    } on http.RequestAbortedException {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        position,
        alreadyStopped: true,
      )) {
        return;
      }
      if (!mounted) return;
      final diagnostic = _recordPlaybackDiagnostic(
        '播放请求已取消，请重试。',
        category: 'engine-switch',
      );
      _showPlaybackError(diagnostic.message, category: 'engine-switch');
    } on MediaServerException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        position,
        alreadyStopped: true,
      )) {
        return;
      }
      if (!mounted) return;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'engine-switch',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text('切换播放内核'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'engine-switch',
      );
    } on PlaybackException catch (error) {
      if (!_ownsPlaybackReplacement(replacement)) return;
      if (!await _finishFailedPlaybackReplacement(
        replacement,
        position,
        alreadyStopped: true,
      )) {
        return;
      }
      if (!mounted) return;
      final diagnostic = _recordPlaybackDiagnostic(
        error.message,
        category: 'engine-switch',
      );
      _showPlaybackError(
        context.l10n.format('{reason}失败：{error}', {
          'reason': context.l10n.text('切换播放内核'),
          'error': context.l10n.text(diagnostic.message),
        }),
        category: 'engine-switch',
      );
    } finally {
      _switchingEngine = false;
      if (switchedRun != null &&
          switchedRun == _playbackRuns.run &&
          _media3PrimaryMediaOpened) {
        unawaited(_preloadNextEpisode());
      }
    }
  }
}
