part of 'player_page.dart';

extension _PlayerPageInspectorSession on _PlayerPageState {
  void _beginInspectorSession({Stopwatch? switchTimer}) {
    _prepareDisc();
    if (_isBlurayIso && !_usesMpv) {
      _runtime = resolveCurrentPlaybackRuntime(PlayerEnginePreference.mpv)
          .runtime;
      _engine = PlayerEnginePreference.mpv;
    }
    _episodeSwitchTimer = _usesMdk ? null : switchTimer;
    final startup = _source.startup ?? PlaybackStartup(switchTimer);
    if (_source.startup == null) _source = _source.copyWith(startup: startup);
    startup.beginEngine();
    _resetAutomaticSubtitleSession();
    final resolution = resolveCurrentPlaybackRuntime(widget.engine);
    final reason = _inspectorHasStarted
        ? _inspectorSnapshot.engineReason
        : widget.initialEngineReason ??
              (resolution.fallbackApplied ? 'platform_fallback' : null);
    // 内核切换期间沿用当前帧率，直到新内核上报有效值。
    if (!_switchingEngine) _matchRefreshRate(null);
    _inspectorHasStarted = true;
    _inspectorSnapshot =
        PlaybackInspectorSnapshot.initial(
          engine: _engineLabel,
          playMethod: _target.playMethod,
        ).copyWith(
          requestedEngine: _requestedEngineLabel,
          engineReason: reason,
          engineStage: 'preparing',
          decoderRequest: _decoderRequest,
          videoBitrate: _inspectorUsesSourceVideoMetadata
              ? _target.videoBitrate
              : null,
          videoHdrFormat: _inspectorUsesSourceVideoMetadata
              ? _target.videoHdrFormat
              : null,
          networkRoute: _networkRoute,
          transcodingReasons: _target.transcodingReasons,
        );
    _sessionDiagnostics.begin();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_started',
      fields: {
        'engine': _engineLabel,
        'play_method': _target.playMethod,
        'network_route': _networkRoute,
      },
    );
  }

  void _resetInspectorSnapshot({bool clearDiagnostics = false}) {
    _episodeSwitchTimer = null;
    _source = _source.copyWith(startup: PlaybackStartup()..beginEngine());
    _resetAutomaticSubtitleSession();
    _inspectorSnapshot =
        PlaybackInspectorSnapshot.initial(
          engine: _engineLabel,
          playMethod: _target.playMethod,
        ).copyWith(
          requestedEngine: _requestedEngineLabel,
          engineReason: _inspectorSnapshot.engineReason,
          engineStage: 'preparing',
          decoderRequest: _decoderRequest,
          videoBitrate: _inspectorUsesSourceVideoMetadata
              ? _target.videoBitrate
              : null,
          videoHdrFormat: _inspectorUsesSourceVideoMetadata
              ? _target.videoHdrFormat
              : null,
          networkRoute: _networkRoute,
          transcodingReasons: _target.transcodingReasons,
        );
    if (clearDiagnostics) {
      _sessionDiagnostics.begin();
    }
  }

  String? _technicalEventValue(Object? value) =>
      value is String ? sanitizePlaybackTechnicalValue(value) : null;

  int? _eventInt(Object? value) => value is num ? value.toInt() : null;

  double? _eventDouble(Object? value) => value is num ? value.toDouble() : null;

  bool get _inspectorUsesSourceVideoMetadata =>
      _usesNativeVideo &&
      (_target.playMethod == 'DirectPlay' ||
          _target.playMethod == 'DirectStream');

  String get _networkRoute => _target.isRemoteDirectSource
      ? 'remote-direct'
      : switch (_target.playMethod) {
          'Transcode' => 'server-transcode',
          _ => 'server-direct',
        };

  void _recordRuntimeState({
    required bool isPlaying,
    required bool isBuffering,
  }) {
    _sessionDiagnostics.recordEvent(
      isBuffering
          ? PlaybackSessionEventKind.buffering
          : isPlaying
          ? PlaybackSessionEventKind.playing
          : PlaybackSessionEventKind.paused,
    );
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_state',
      fields: {
        'engine': _engineLabel,
        'playing': isPlaying,
        'buffering': isBuffering,
      },
    );
  }

  void _recordMedia3State(String state) {
    switch (state) {
      case 'ready':
        _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.ready);
        CrashReporter.instance.recordBreadcrumb(
          CrashBreadcrumbKind.playerReady,
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_ready',
          fields: {'engine': 'Media3'},
        );
      case 'buffering':
      case 'idle':
        _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.buffering);
        CrashReporter.instance.recordBreadcrumb(
          CrashBreadcrumbKind.playerBuffering,
        );
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_buffering',
          fields: {'engine': 'Media3'},
        );
      case 'completed':
        _sessionDiagnostics.recordEvent(PlaybackSessionEventKind.stopped);
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.info,
          category: RuntimeDiagnosticCategory.playback,
          event: 'playback_completed',
          fields: {'engine': 'Media3'},
        );
    }
  }

  Future<void> _listenToMedia3Events() async {
    final pendingCancellation = _eventsCancellation;
    if (pendingCancellation != null) await pendingCancellation;
    if (!mounted || _isLeaving || _usesNativeVideo || _events != null) return;
    _events = Media3Video.events
        .receiveBroadcastStream()
        .cast<Map<dynamic, dynamic>>()
        .listen(_handleEvent);
  }

  Future<void> _cancelMedia3Events() {
    final pendingCancellation = _eventsCancellation;
    if (pendingCancellation != null) return pendingCancellation;

    // Clear the subscription synchronously so page disposal and an in-flight
    // engine switch cannot both start a platform stream cancellation.
    final subscription = _events;
    _events = null;
    if (subscription == null) return Future<void>.value();

    late final Future<void> cancellation;
    cancellation = () async {
      try {
        await cancelPlatformStream(subscription);
      } finally {
        if (identical(_eventsCancellation, cancellation)) {
          _eventsCancellation = null;
        }
      }
    }();
    _eventsCancellation = cancellation;
    return cancellation;
  }
}
