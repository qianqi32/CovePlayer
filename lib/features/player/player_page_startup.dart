part of 'player_page.dart';

extension _PlayerPageStartup on _PlayerPageState {
  Future<void> _loadEpisodeQueue(Server server, MediaItem item) async {
    final initialQueue = _queue;
    bool current() =>
        mounted &&
        !_isLeaving &&
        identical(initialQueue, _queue) &&
        identical(_activeServer, server) &&
        _target.itemId == item.id;
    final routeServer = _serverForTarget(_target);
    final List<MediaItem> episodes;
    final int index;
    try {
      final episode = item.seriesId == null && item.seasonId == null
          ? await _repository.playbackItem(routeServer, item.id)
          : item;
      if (!current()) return;
      episodes = await _repository.episodeQueue(routeServer, episode);
      if (!current()) return;
      index = episodes.indexWhere((entry) => entry.id == item.id);
      if (index < 0) {
        throw const MediaServerException('无法加载分集列表，仅播放当前集');
      }
    } on Object catch (error) {
      if (!mounted || !current()) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'episode_queue_failed',
        fields: {'error_type': error.runtimeType},
      );
      showCoveFeedback(
        context,
        context.l10n.text('无法加载分集列表，仅播放当前集'),
        severity: CoveFeedbackSeverity.warning,
      );
      return;
    }
    _refreshView(() {
      _queue = episodes;
      _queueIndex = index;
      _nextPreloadSession = null;
    });
    _trackPanelRevision.value++;
    if (_isWindows) _syncWindowsTaskbarPlaybackState(force: true);
    if (_primaryFirstFrameRendered) {
      _prepareNextEpisode();
      unawaited(_preloadNextEpisode());
    }
  }

  void _cancelPrimaryMediaStartupTimeout() {
    _primaryMediaStartupTimer?.cancel();
    _primaryMediaStartupTimer = null;
    _media3StartupElapsed.stop();
  }

  void _armPrimaryMediaStartupTimeout({Duration? retryDelay}) {
    if (_startupSuspended ||
        _primaryFirstFrameRendered ||
        !_isServerPlayback ||
        _isLeaving ||
        !_acceptsPlaybackEvents) {
      _cancelPrimaryMediaStartupTimeout();
      return;
    }
    if (retryDelay == null) {
      _media3StartupElapsed
        ..reset()
        ..start();
    }
    final run = _playbackRuns.run;
    final baseTimeout = _usesNativeVideo
        ? MpvNetworkPolicy.initialReadTimeout + const Duration(seconds: 5)
        : const Duration(seconds: 30);
    final requestedTimeout = baseTimeout + (retryDelay ?? Duration.zero);
    final elapsed = _media3StartupElapsed.elapsed;
    final requestedDeadline = elapsed + requestedTimeout;
    final maxWait = _usesMpv && _target.isRemoteDirectSource
        ? MpvNetworkPolicy.remoteFrameTimeout
        : const Duration(seconds: 120);
    final deadline = requestedDeadline > maxWait ? maxWait : requestedDeadline;
    if (retryDelay != null &&
        _primaryMediaStartupTimer?.isActive == true &&
        deadline <= _media3StartupDeadline) {
      return;
    }
    _primaryMediaStartupTimer?.cancel();
    _media3StartupDeadline = deadline;
    final timeout = deadline > elapsed ? deadline - elapsed : Duration.zero;
    _primaryMediaStartupTimer = Timer(timeout, () {
      if (!mounted ||
          _isLeaving ||
          run != _playbackRuns.run ||
          !_acceptsPlaybackEvents) {
        return;
      }
      if (_primaryFirstFrameRendered) return;
      final elapsed = _media3StartupElapsed.elapsed;
      if ((_buffering && elapsed < const Duration(seconds: 60)) ||
          MpvNetworkPolicy.waitForFirstFrame(
            elapsed: elapsed,
            opened: _nativePrimaryMediaOpened,
            remote: _usesMpv && _target.isRemoteDirectSource,
          )) {
        _armPrimaryMediaStartupTimeout(retryDelay: Duration.zero);
        return;
      }
      if (_refreshingStream || _switchingItem || _switchingEngine) {
        _armPrimaryMediaStartupTimeout();
        return;
      }
      _handlePrimaryFirstFrameTimeout();
    });
  }

  void _extendMedia3StartupTimeout(int delayMs) {
    if (_usesNativeVideo || !_isServerPlayback || _primaryFirstFrameRendered) {
      return;
    }
    _armPrimaryMediaStartupTimeout(
      retryDelay: Duration(milliseconds: delayMs.clamp(0, 30000)),
    );
  }

  void _armMedia3ReadyNoFrameTimeout() {
    if (_startupSuspended ||
        _usesNativeVideo ||
        !_isServerPlayback ||
        _isLeaving ||
        !_acceptsPlaybackEvents ||
        _primaryFirstFrameRendered ||
        _isCurrentQueueItemAudio) {
      return;
    }
    const shortTimeout = Duration(seconds: 8);
    final elapsed = _media3StartupElapsed.elapsed;
    if (_primaryMediaStartupTimer?.isActive == true &&
        _media3StartupDeadline - elapsed <= shortTimeout) {
      return;
    }
    final run = _playbackRuns.run;
    _primaryMediaStartupTimer?.cancel();
    _media3StartupDeadline = elapsed + shortTimeout;
    _primaryMediaStartupTimer = Timer(shortTimeout, () {
      if (!mounted ||
          _isLeaving ||
          run != _playbackRuns.run ||
          !_acceptsPlaybackEvents ||
          _primaryFirstFrameRendered) {
        return;
      }
      if (_buffering) {
        // 第 8 秒恰好重新进入缓冲时，重新挂载主启动超时保护，避免失去自动恢复能力。
        _armPrimaryMediaStartupTimeout(retryDelay: Duration.zero);
        return;
      }
      if (_refreshingStream || _switchingItem || _switchingEngine) {
        _armMedia3ReadyNoFrameTimeout();
        return;
      }
      _handlePrimaryFirstFrameTimeout();
    });
  }

  void _handlePrimaryFirstFrameTimeout() {
    _recordPlaybackDiagnostic(
      '加载超时，未收到视频画面',
      category: 'first_frame_timeout',
      failureStage: 'first-frame',
    );
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_first_frame_timeout',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'media_opened': _primaryMediaOpened,
        'action': _startupTimeoutRetryUsed
            ? 'other_source_or_error'
            : 'recover_startup',
        'fallback_engine': widget.preferences.playbackFallbackEngine.name,
      },
    );
    if (_pendingDecoder != null) {
      _showPlaybackError('加载超时，未收到视频画面', category: 'first_frame_timeout');
      return;
    }
    final retrySoftware = _isAndroid && _usesMpv &&
        _currentDecoder == DecoderPreference.automatic &&
        !_target.hasHdrVideo && _inspectorSnapshot.videoHardware == true &&
        _inspectorSnapshot.videoCodec?.toLowerCase() == 'h264';
    if (_tryRebuildCurrentEngine('first_frame_timeout', retrySoftware: retrySoftware)) {
      _startupTimeoutRetryUsed = true;
      return;
    }
    if (_playbackRuns.retryRun != null && _tryEngineFallback('first_frame_timeout')) return;
    if (!_startupTimeoutRetryUsed && _playbackRuns.retryRun == null) {
      _startupTimeoutRetryUsed = true;
      if (!_tryEngineFallback('first_frame_timeout')) {
        unawaited(
          _refreshPlaybackTarget(
            retrySoftware: retrySoftware,
            retryReason: retrySoftware
                ? '硬解未输出首帧，本次改用软解'
                : '播放启动超时，未收到首帧',
            forceTranscode: false,
          ),
        );
      }
    } else if (!_tryNextMediaSourceFallback('播放启动超时')) {
      if (_previousPlaybackSource != null) {
        final replacement = _playbackRuns.beginReplacement();
        unawaited(() async {
          if (await _finishFailedPlaybackReplacement(replacement, _position)) {
            _showPlaybackError(
              '加载超时，未收到视频画面',
              category: 'first_frame_timeout',
            );
            _revealControls();
          }
        }());
      } else {
        _showPlaybackError('加载超时，未收到视频画面', category: 'first_frame_timeout');
      }
    }
  }

  String? get _sourceDvDetails {
    if (_target.playMethod == 'Transcode' ||
        _target.videoHdrFormat != 'Dolby Vision') {
      return null;
    }
    return _target.mediaSources
        .where((source) => source.id == _target.mediaSourceId)
        .firstOrNull
        ?.dolbyVisionDetails;
  }

  Future<void> _readDisplayHdr(int run) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      const channel = MethodChannel(CovePlatformChannels.deviceCapabilities);
      final types = await channel.invokeListMethod<String>('displayHdrTypes');
      if (!mounted || run != _playbackRuns.run || types == null) return;
      _refreshView(() {
        _inspectorSnapshot = _inspectorSnapshot.copyWith(
          displayHdr: types.isEmpty ? '无 HDR 声明' : types.join(' / '),
        );
      });
    } on PlatformException catch (error) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'display_hdr_query_failed',
        fields: {'code': error.code},
      );
    }
  }
}
