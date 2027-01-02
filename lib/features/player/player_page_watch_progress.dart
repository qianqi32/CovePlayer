part of 'player_page.dart';

extension _PlayerPageWatchProgress on _PlayerPageState {
  void _sampleWatch() {
    if (_privatePlayback) return;
    final item = _currentItem;
    if (item == null ||
        item.id != _target.itemId ||
        _isLocalPlayback ||
        !_primaryFirstFrameRendered) {
      _watchRecorder.clock.reset();
      _watchRecorder.flush();
      return;
    }
    _watchRecorder.tick(
      _activeServer.id,
      item,
      _position.inMilliseconds,
      _duration.inMilliseconds,
      _speed,
      _playing && !_buffering && _seekPreview == null,
      DateTime.now(),
    );
  }

  void _markPrimaryFirstFrameRendered() {
    if (_primaryFirstFrameRendered) return;
    final startup = _source.startup;
    if (startup != null) {
      startup.headCache =
          startup.headCache || _inspectorSnapshot.preloadRangeReused == true;
      final metrics = startup.finish();
      PlaybackStartupHistory.shared.record(_engineLabel, metrics);
      _inspectorSnapshot = _inspectorSnapshot.copyWith(startupMetrics: metrics);
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.playback,
        event: 'playback_startup',
        fields: {'engine': _engineLabel, ...metrics},
      );
    }
    if (mounted && _isAndroid) {
      _refreshView(() => _primaryFirstFrameRendered = true);
    } else {
      _primaryFirstFrameRendered = true;
    }
    if (!_privatePlayback && !_isLocalPlayback) {
      _watchTimer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => _sampleWatch(),
      );
      _sampleWatch();
      if (_isServerPlayback) {
        unawaited(
          widget.sessionController?.markWatched(_activeServer).catchError((
            Object error,
          ) {
            debugPrint('保号时间保存失败：${error.runtimeType}');
          }),
        );
      }
    }
    if (!_privatePlayback) _rememberSuccessfulVersion();
    if (_pauseOnFrameRun == _playbackRuns.run) {
      _pauseOnFrameRun = null;
      unawaited(_control('pause'));
    }
    final decoder = _pendingDecoder;
    if (decoder != null) {
      _pendingDecoder = null;
      unawaited(_persistDecoder(decoder, _usesMpv));
    }
    unawaited(_readDisplayHdr(_playbackRuns.run));
    final switchTimer = _episodeSwitchTimer;
    _episodeSwitchTimer = null;
    _prepareNextEpisode();
    if (_playbackRetry != null && mounted) {
      _refreshView(_dismissPlaybackErrorFeedback);
    }
    _inspectorSnapshot = _inspectorSnapshot.copyWith(
      engineStage: _usesMpv && !_isAndroid
          ? 'video_size_available'
          : 'first_frame',
      switchFirstFrameMs: switchTimer?.elapsedMilliseconds,
    );
    _cancelPrimaryMediaStartupTimeout();
    if (_previousPlaybackSource != null && mounted) {
      _refreshView(() => _previousPlaybackSource = null);
    }
  }

  void _prepareNextEpisode() {
    if (_isServerPlayback && !_target.isLive && _hasNext && _queueIndex >= 0) {
      final next = _queue[_nextQueueIndex];
      if (next.type.toLowerCase() == 'episode' &&
          next.seriesId != null &&
          next.seriesId == _queue[_queueIndex].seriesId) {
        if (widget.preferences.playerUiPreferences.prefetchEpisode) {
          _repository.prefetchChapters(_activeServer, next.id);
        }
        if (OfflineDownloads.isSupported &&
            SeriesDownloads.shared.ready &&
            widget.preferences.downloadNextEpisode &&
            SeriesDownloads.shared.rule(
                  SeriesDownloads.shared.key(_activeServer, next.seriesId!),
                ) ==
                null &&
            next.isPlayable &&
            !next.isPlayed &&
            next.canDownload != false &&
            next.parentIndexNumber != 0) {
          unawaited(_downloadNextEpisode(next));
        }
      }
    }
  }

  bool _tryNextMediaSourceFallback(String reason, {bool allowRoute = true}) {
    if (!_isServerPlayback ||
        _pendingDecoder != null ||
        _primaryFirstFrameRendered ||
        _refreshingStream ||
        _switchingItem ||
        _switchingEngine) {
      return false;
    }
    final policy = widget.preferences.playerUiPreferences;
    if (allowRoute &&
        policy.autoRoute &&
        _canSelectPlaybackRoute &&
        _playbackRouteUrl == null &&
        !_triedAlternateRoute) {
      final routes = _repository.playbackRouteUrls(_activeServer);
      final current =
          routes
              .where(
                (url) =>
                    _target.reportServerUrl == url ||
                    _target.reportServerUrl == '$url/emby',
              )
              .firstOrNull ??
          _activeServer.url;
      final alternative = routes.where((url) => url != current).firstOrNull;
      if (alternative != null) {
        _triedAlternateRoute = true;
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_route_fallback',
          fields: {'routes': routes.length},
        );
        unawaited(
          _refreshPlaybackTarget(
            routeUrl: alternative,
            retryReason: '$reason，正在尝试备用线路',
          ),
        );
        return true;
      }
    }
    if (_mediaSourceLocked || !policy.autoVersion) return false;
    if (_target.mediaSourceId.isNotEmpty) {
      _attemptedMediaSourceIds.add(_target.mediaSourceId);
    }
    final nextId = _target.mediaSourceCandidateIds
        .where((id) => id.isNotEmpty && !_attemptedMediaSourceIds.contains(id))
        .firstOrNull;
    if (nextId == null) return false;
    _attemptedMediaSourceIds.add(nextId);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_media_source_fallback',
      fields: {'reason': reason},
    );
    unawaited(
      _refreshPlaybackTarget(
        mediaSourceIdOverride: nextId,
        retryReason: '$reason，正在尝试其他版本',
      ),
    );
    return true;
  }

  Future<void> _loadAppVersion() async {
    final version = await CoveAppVersion.load();
    if (mounted) _refreshView(() => _appVersion = version);
  }
}
