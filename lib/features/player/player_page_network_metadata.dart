part of 'player_page.dart';

extension _PlayerPageNetworkMetadata on _PlayerPageState {
  int? get _mobileMb => _cellular ? widget.preferences.cellularMb : null;

  int _diskCacheBytes(StreamingCacheSize size) =>
      size.limitBytes(onWifi: _wifi, windows: _isWindows);

  bool get _preloadNetworkAllowed {
    if (_wifi && _deviceStatus.networkType != PlayerNetworkType.cellular) {
      return true;
    }
    if (!_networkReady || widget.preferences.nextPreloadWifiOnly) return false;
    return _diskCacheBytes(
          _usesMpv
              ? _preferences.mpvStreamingCacheSize
              : _preferences.exoStreamingCacheSize,
        ) >
        0;
  }

  bool get _canSpendPreloadBudget =>
      _preloadNetworkAllowed &&
      (_deviceStatus.availableMemoryBytes ?? _minimumFreeBytes) >=
          _minimumFreeBytes;

  static const _mib = 1024 * 1024;
  static const _minimumFreeBytes = 256 * _mib;

  bool get _waitingForBandwidth {
    final speed = _deviceStatus.receiveBytesPerSecond;
    // 首次采样只有累计流量。最多等两次定时更新，避免无测速能力时一直等待。
    if (speed == null) return (_deviceStatusTimer?.tick ?? 2) < 2;
    final bitrate = _target.videoBitrate ?? _inspectorSnapshot.videoBitrate;
    return speed > 0 &&
        bitrate != null &&
        speed * 8 <= bitrate &&
        _inspectorSnapshot.bufferAhead < const Duration(seconds: 15);
  }

  // 以约 15 秒视频为目标，预读上限同时受可用内存和实测接收速率限制。
  int _preloadBudget(PlaybackTarget next) {
    final bitrate =
        next.videoBitrate ??
        _target.videoBitrate ??
        _inspectorSnapshot.videoBitrate ??
        _inspectorSnapshot.inputBitrate;
    final speed = _deviceStatus.receiveBytesPerSecond;
    final free = _deviceStatus.availableMemoryBytes;
    final preset = _usesMpv
        ? _preferences.mpvBufferPreset
        : _preferences.exoBufferPreset;
    if (preset == BufferPreset.dataSaver) return 32 * _mib;
    final target = bitrate == null || bitrate <= 0
        ? 64 * _mib
        : bitrate * 15 ~/ 8;
    // 当前影片缓冲已满时常出现零速率，采用保守预算。
    final throughputLimit = speed == null || speed <= 0 ? 32 * _mib : speed * 8;
    final memoryLimit = free == null ? 32 * _mib : free ~/ 16;
    final bytes = math.min(target, math.min(throughputLimit, memoryLimit));
    return (bytes ~/ _mib).clamp(32, 128) * _mib;
  }

  void _networkChanged(List<ConnectivityResult> types) {
    if (!mounted || _isLeaving) return;
    final cellular = types.contains(ConnectivityResult.mobile);
    final wifi = !cellular && types.contains(ConnectivityResult.wifi);
    if (!_networkReady || _cellular != cellular || _wifi != wifi) {
      if (_wifi && !wifi && _nextPreloadSession != null) {
        _cancelNextPreload(reason: 'wifi_disconnected');
      }
      _cancelSeekThumbnail();
      _refreshView(() {
        _networkReady = true;
        _cellular = cellular;
        _wifi = wifi;
        _lastNextPreloadAvailable = _nextPreloadAvailable;
      });
    }
    _applyNetworkLimit();
  }

  void _applyNetworkLimit() {
    if (_isAndroid && _PlayerPageState._actionOwner == _media3OwnerId) {
      unawaited(
        _PlayerPageState._actions.invokeMethod<void>(
          'mobileLimit',
          (_mobileMb ?? 0) * 1024 * 1024,
        ),
      );
    }
  }

  void _syncPipActions({bool force = false}) {
    if (!_isAndroid ||
        _PlayerPageState._actionOwner != _media3OwnerId ||
        (!force && _playing == _pipPlaying)) {
      return;
    }
    _pipPlaying = _playing;
    unawaited(
      _PlayerPageState._actions.invokeMethod<void>('pip', {
        'playing': _playing,
        'seek': widget.preferences.pipSeek && !_target.isLive,
      }),
    );
  }

  Future<void> _startNetworkMonitor() async {
    if (!_isAndroid && !_isWindows) return;
    try {
      final monitor = Connectivity();
      final types = await monitor.checkConnectivity().timeout(
        const Duration(milliseconds: 500),
        onTimeout: () => const <ConnectivityResult>[],
      );
      if (!mounted || _isLeaving) return;
      _networkChanged(types);
      _connections = monitor.onConnectivityChanged.listen(
        _networkChanged,
        onError: (Object _) => _networkChanged(const []),
      );
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    } finally {
      if (!_networkReady) _networkChanged(const []);
    }
  }

  void _loadPlaybackMetadata(PlaybackTarget target) {
    _syncPipActions(force: true);
    _crowdSegments = const [];
    final generation = ++_playbackMetadataGeneration;
    if (!_isServerPlayback) return;
    final server = _serverForTarget(target);
    unawaited(() async {
      try {
        final metadata = await _repository.playbackMetadata(
          server,
          target.itemId,
          mediaSourceId: target.mediaSourceId,
          duration: _segmentInferenceDuration(target),
        );
        if (!mounted ||
            _isLeaving ||
            generation != _playbackMetadataGeneration ||
            !identical(_target, target)) {
          return;
        }
        final resolvedTrickplay = target.trickplay == null
            ? TrickplayInfo.fromJson(
                metadata.trickplayJson,
                mediaSourceId: target.mediaSourceId,
              )
            : null;
        if (metadata.mediaSegments.isEmpty &&
            metadata.chapters.isEmpty &&
            resolvedTrickplay == null) {
          return;
        }
        final mediaSegments = metadata.mediaSegments.isNotEmpty
            ? metadata.mediaSegments
            : target.mediaSegments.isNotEmpty
            ? target.mediaSegments
            : inferMediaSegmentsFromChapters(
                metadata.chapters,
                duration: _segmentInferenceDuration(target),
              );
        _refreshView(() {
          _target = _target.copyWith(
            mediaSegments: mediaSegments,
            chapters: metadata.chapters,
            trickplay: resolvedTrickplay ?? _target.trickplay,
          );
        });
        _autoSkipSegmentAtPosition();
      } on Object {
        // Optional playback metadata must never surface as a playback error.
      } finally {
        unawaited(_lookupCrowd(generation, server));
      }
    }());
  }

  bool _canLoadServerSeekThumbnail(PlaybackTarget target) =>
      _isServerPlayback &&
      (target.trickplay != null ||
          _serverForTarget(target).kind == ServerKind.emby);

  bool _canLoadLocalSeekThumbnail(PlaybackTarget target) {
    if (_source.offlineOnly) {
      return _isAndroid && _source.offlineCacheKey != null;
    }
    if (target.source.scheme == 'content') return _isAndroid;
    return target.source.scheme == 'file' && (_isAndroid || _isWindows);
  }

  bool _allowRemotePreview(PlaybackTarget target) =>
      !_source.offlineOnly &&
      !_target.isLive &&
      (_isAndroid || _isWindows) &&
      _wifi &&
      widget.preferences.remoteThumbnails &&
      (target.source.scheme == 'http' || target.source.scheme == 'https');

  Future<Uint8List?> _loadSeekThumbnailForTarget(
    PlaybackTarget target,
    Duration position, {
    required bool Function() isCurrent,
    Stopwatch? dragTimer,
  }) async {
    if (!widget.preferences.playerUiPreferences.showSeekThumbnail ||
        !isCurrent()) {
      return null;
    }
    if (_canLoadServerSeekThumbnail(target)) {
      final server = _serverForTarget(target);
      if (target.trickplay != null) {
        final bytes = await _trickplayLoader.load(
          server: server,
          target: target,
          position: position,
        );
        if (bytes != null || !isCurrent()) return bytes;
      }
      if (server.kind == ServerKind.emby) {
        final bytes = await _embyBifLoader.load(
          server: server,
          target: target,
          position: position,
        );
        if (bytes != null || !isCurrent()) return bytes;
      }
    }
    final local = _canLoadLocalSeekThumbnail(target);
    if (!local) {
      if (!_allowRemotePreview(target)) return null;
      final remaining =
          _PlayerPageState._remotePreviewDelay -
          (dragTimer?.elapsed ?? Duration.zero);
      if (remaining > Duration.zero) await Future<void>.delayed(remaining);
      if (!isCurrent() || !_allowRemotePreview(target)) return null;
    }
    final latest = _duration - const Duration(milliseconds: 250);
    final source = _source.offlineOnly
        ? Uri(
            scheme: 'offline',
            queryParameters: {'id': _source.offlineCacheKey!},
          )
        : target.source;
    final bytes = await _localSeekThumbnail.load(
      source,
      latest > Duration.zero && position > latest ? latest : position,
      headers: _source.requestHeaders,
      ignoreInvalidCertificates: widget.preferences.ignoreInvalidCertificates,
      isCurrent: () => isCurrent() && (local || _allowRemotePreview(target)),
    );
    if (bytes == null &&
        local &&
        !_usesNativeVideo &&
        !_source.offlineOnly &&
        isCurrent()) {
      return Media3Video.control.invokeMethod<Uint8List>('thumbnail', {
        'positionMs': position.inMilliseconds,
      });
    }
    return bytes;
  }

  Future<void> _setKeepScreenOn(bool enabled) async {
    if (!_isAndroid) return;
    try {
      await Media3Video.control.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on Object {
      // Older platform builds may not expose this optional player command.
    }
  }

  Future<void> _setAutoPictureInPicture(bool enabled) async {
    if (!_isAndroid) return;
    await Media3Video.control.invokeMethod<void>('setAutoPictureInPicture', {
      'enabled': enabled,
    });
  }
}
