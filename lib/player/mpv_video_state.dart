part of 'mpv_video.dart';

class _MpvVideoState extends State<MpvVideo> {
  static const _maximumPendingOpenErrors = 6;
  Duration get _firstFrameTimeout => widget.remoteDirect
      ? MpvNetworkPolicy.remoteFrameTimeout
      : MpvNetworkPolicy.initialReadTimeout;

  bool get _useNativeLibass => !kIsWeb;

  final _compat = MpvDeviceCompatPolicy(DeviceCapabilities.deviceKey);
  String _codec = '';
  bool _switchingDecoder = false;
  MpvSignedUrlSession? _signed;
  late final Player _player;
  late final VideoController _videoController;
  late final int _initialSubtitleSelectionRevision;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Completer<void> _primaryMediaReady = Completer<void>();
  final List<String> _pendingPrimaryMediaErrors = [];
  late final List<PlayerAudioTrack> _externalAudioTracks;
  final Set<String> _reportedExternalAudioFailureKeys = {};
  List<PlaybackVideoTrack> _lastAudioTracks = const [];
  List<PlaybackVideoTrack> _lastSubtitleTracks = const [];
  List<String> _subtitle = const ['', ''];
  var _reportedEnd = false;
  var _reportedOpenFailure = false;
  MpvTlsRelay? _tlsRelay;
  BlurayStream? _disc;
  var _reportedFirstFrame = false;
  var _reportedSubtitleCue = false;
  var _trackEmissionGeneration = 0;
  var _disposed = false;
  var _customSubtitleFontLoaded = false;
  var _musicSoundFilterApplied = false;
  var _videoAudioFilterApplied = false;
  Future<void> _musicSoundUpdate = Future.value();
  Future<void> _videoAudioUpdate = Future.value();
  Future<MpvNativeOptionsResult> Function()? _presentation;
  Future<void> _nativeOptionsUpdate = Future.value();
  Future<void>? _openingMedia;
  var _nativeOptionsGeneration = 0;
  var _tlsVerificationApplied = false;
  MpvCoreCapabilities _coreCapabilities = const MpvCoreCapabilities.unknown();
  bool? _lastNativeSecondaryVisible;
  late final MpvStreamRecovery _streamRecovery = MpvStreamRecovery();
  Timer? _restoreBudget;
  int _pressure = 0;

  void _trimBuffer(int level) {
    if (_disposed) return;
    _restoreBudget?.cancel();
    _pressure = level == 0
        ? _pressure - 1
        : math.max(_pressure, level >= 15 ? 2 : 1);
    final plan = MpvBufferPolicy.resolve(
      widget.bufferPreset,
      byteLimit: widget.bufferByteLimit,
      timeLimit: widget.bufferTimeLimit,
    );
    final native = _player.platform;
    if (native is NativePlayer) {
      for (final command in plan.memoryCommands(_pressure)) {
        unawaited(native.command(command, throwOnError: false));
      }
    }
    if (_pressure > 0) {
      _restoreBudget = Timer(const Duration(seconds: 45), () => _trimBuffer(0));
    }
  }

  String? _renderPath;
  final _sampleClock = Stopwatch()..start();
  bool _readingDecodeStats = false;
  bool? _hardware;
  int? _inputBitrate;
  int? _decoderDrops;
  int? _outputDrops;
  int? _bitDepth;
  String? _decoder;

  String? _videoFormat;
  double? _containerFps;
  String? _enhancementStatus;
  int? _dvProfile;
  bool _dvHardwarePending = false;
  bool _dvHardwareActive = false;
  Map<String, String>? _beforeDv;
  MpvRenderTelemetry? _telemetry;
  bool _dvSoftwareRetry = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCustomSubtitleFont());
    _externalAudioTracks = deduplicatePlayerAudioTracks(
      widget.source.externalAudioTracks,
    );
    MediaKit.ensureInitialized();
    _player = Player(
      configuration: PlayerConfiguration(
        logLevel: !kIsWeb && defaultTargetPlatform == TargetPlatform.windows
            ? MPVLogLevel.info
            : MPVLogLevel.warn,
        libass: _useNativeLibass,
        libassAndroidFont: _useNativeLibass
            ? SubtitlePlaybackPolicy.fallbackFontAsset
            : null,
        libassAndroidFontName: _useNativeLibass
            ? SubtitlePlaybackPolicy.fallbackFontFamily
            : null,
        bufferSize: MpvBufferPolicy.resolve(
          widget.bufferPreset,
          timeLimit: widget.bufferTimeLimit,
          byteLimit: widget.bufferByteLimit,
        ).maxBytes,
      ),
    );
    widget.controller._attach(
      _player,
      widget.source.externalSubtitles,
      _emitTracks,
      onSecondarySubtitleChanged: () =>
          unawaited(_syncSecondarySubtitleVisibility()),
    );
    _initialSubtitleSelectionRevision =
        widget.controller._subtitleSelectionRevision;
    widget.controller.onMemoryPressure = _trimBuffer;
    unawaited(widget.controller.setAudioDelay(widget.audioDelayMilliseconds));
    _videoController = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    if (!kIsWeb) {
      _subscriptions.add(_player.stream.log.listen(_handleMpvLog));
    }
    _subscriptions.add(
      _player.stream.position.listen((position) {
        if (position > Duration.zero) _markPrimaryMediaReady();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.duration.listen((duration) {
        if (duration > Duration.zero) _markPrimaryMediaReady();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(_player.stream.playing.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.buffering.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.buffer.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.volume.listen((_) => _emitSnapshot()));
    _subscriptions.add(_player.stream.subtitle.listen(_handleSubtitleCue));
    _subscriptions.add(
      _player.stream.audioParams.listen((_) => _emitSnapshot()),
    );
    _subscriptions.add(
      _player.stream.videoParams.listen((_) {
        _markPrimaryMediaReadyIfAvailable();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.tracks.listen((_) {
        _markPrimaryMediaReadyIfAvailable();
        _emitTracks();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.track.listen((_) {
        _emitTracks();
        _emitSnapshot();
      }),
    );
    _subscriptions.add(
      _player.stream.completed
          .where((completed) => completed)
          .listen(_handleEnd),
    );
    _subscriptions.add(_player.stream.error.listen(_handlePlayerError));
    _open();
  }

  void _handleEnd(bool completed) {
    if (_reportedEnd || _reportedOpenFailure || _disposed) return;
    final state = _player.state;
    final duration = state.duration;
    final remaining = duration - state.position;
    if (duration <= Duration.zero) {
      if (!_primaryMediaReady.isCompleted) {
        _reportPrimaryMediaOpenFailure(
          _pendingOpenFailureMessage(
            'MPV primary media ended before it became ready',
          ),
        );
      }
      return;
    }
    if (_signed?.renewing == true && remaining > const Duration(seconds: 5)) {
      return;
    }
    _reportedEnd = true;
    _signed?.close();
    _streamRecovery.cancelWatchdog();
    if (remaining <= const Duration(seconds: 5)) {
      widget.onCompleted();
    } else {
      widget.onUnexpectedEnd(
        PlaybackUnexpectedEnd(
          position: state.position,
          duration: duration,
          transportInterrupted: _streamRecovery.shouldRecover(
            position: state.position,
            duration: duration,
            remoteStream:
                widget.remoteDirect ||
                const {
                  'http',
                  'https',
                  'smb',
                }.contains(widget.source.url.scheme),
          ),
        ),
      );
    }
  }

  MpvTlsRelay _createRelay(
    Uri mediaUrl,
    Map<String, String> requestHeaders,
    bool parallel,
    MpvOnlineCache? cache,
  ) {
    return MpvTlsRelay(
      mediaUrl,
      requestHeaders,
      cache: cache,
      startup: widget.source.startup,
      onRangeStartupFailure: () {
        if (_disposed ||
            _reportedFirstFrame ||
            _reportedOpenFailure ||
            widget.useTlsRelay ||
            widget.onRangeStartupFailure?.call() != true) {
          return false;
        }
        _reportedOpenFailure = true;
        return true;
      },
      parallelProxy: parallel
          ? ParallelRangeProxy(
              firstFrameReady: () => _reportedFirstFrame,
              concurrency: widget.rangeWorkers,
              capacity: widget.streamingCacheLimit,
            )
          : null,
    );
  }

  Future<void> _open() async {
    try {
      await _applyOpeningOptions();
      await _nativeOptionsUpdate;
      if (_disposed) return;
      if (!kIsWeb &&
          !widget.ignoreInvalidCertificates &&
          !_tlsVerificationApplied) {
        _reportPrimaryMediaOpenFailure(MpvNetworkPolicy.tlsVerificationFailure);
        return;
      }
      final proxyUri = widget.useTlsRelay || widget.isBlurayIso
          ? null
          : MpvNetworkPolicy.proxyFor(widget.source.url);
      _musicSoundUpdate = _musicSoundUpdate.then((_) => _applyMusicSound());
      await _musicSoundUpdate;
      await _applyVideoAudioMode();
      final webDecision = WebPlaybackPolicy.decide(
        source: widget.source.url,
        headers: widget.source.requestHeaders,
        web: kIsWeb,
      );
      if (!webDecision.isAllowed) {
        widget.onError(webDecision.message!);
        return;
      }
      var requestHeaders = kIsWeb
          ? webDecision.headers
          : MpvNetworkPolicy.requestHeadersFor(webDecision.headers);
      var mediaUrl = widget.source.url;
      final scope = widget.streamingCacheScope;
      final parallel =
          widget.rangeWorkers > 0 &&
          !widget.isBlurayIso &&
          ParallelRangeProxy.supports(mediaUrl);
      final cache = !parallel && scope != null && widget.streamingCacheLimit > 0
          ? MpvOnlineCache(
              scope,
              widget.streamingCacheLimit,
              onReuse: widget.onPreloadReuse,
            )
          : null;
      String? discUrl;
      if (widget.isBlurayIso) {
        final disc = BlurayStream();
        _disc = disc;
        try {
          discUrl = await disc.open(mediaUrl, requestHeaders);
          if (_disposed) return;
          if (disc.chapters.isNotEmpty) {
            widget.onDiscChapters?.call(disc.chapters);
          }
          requestHeaders = MpvNetworkPolicy.requestHeadersFor(const {});
        } on Object catch (error) {
          await disc.dispose();
          if (!_disposed) {
            widget.onError(
              error is FormatException
                  ? error.message
                  : '无法读取蓝光原盘，请检查文件和分段读取权限',
            );
          }
          return;
        }
      } else if (widget.useTlsRelay || cache != null || parallel) {
        final relay = _createRelay(mediaUrl, requestHeaders, parallel, cache);
        _tlsRelay = relay;
        try {
          final opening = relay.open();
          mediaUrl = parallel && !widget.useTlsRelay
              ? await opening.timeout(ParallelRangeProxy.startupIdle)
              : await opening;
          requestHeaders = MpvNetworkPolicy.requestHeadersFor(const {});
        } on Object catch (error) {
          await relay.dispose();
          _tlsRelay = null;
          final status = MpvNetworkPolicy.httpFailureStatus(error.toString());
          if (widget.useTlsRelay ||
              (!parallel && (status == 404 || status == 410))) {
            rethrow;
          }
          MpvOnlineCache.status = 'Range 探测失败，已切回 MPV 直连';
        }
        if (_disposed) return;
      }
      final probing = discUrl == null
          ? _probeDirect(mediaUrl, requestHeaders)
          : null;
      if (!await _configureMediaProxy(proxyUri)) return;
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android &&
          !widget.isMusic &&
          !widget.hdr &&
          !widget.isBlurayIso &&
          const {'http', 'https'}.contains(widget.source.url.scheme)) {
        await _prepareAndroidSurface();
        if (_disposed) return;
      }
      if (!kIsWeb) unawaited(_observeFirstFrame());
      final direct = await probing?.timeout(
        const Duration(milliseconds: 150),
        onTimeout: () => null,
      );
      if (_disposed) return;
      await _openPreparedMedia(
        discUrl ?? (direct?.url ?? mediaUrl).toString(),
        direct?.headers ?? requestHeaders,
        verified: direct != null,
      );
      if (direct != null) {
        _signed?.schedule(direct);
      } else if (probing != null) {
        unawaited(probing.then((lateResult) => _signed?.schedule(lateResult)));
      }
    } catch (error) {
      _reportPrimaryMediaOpenFailure(_pendingOpenFailureMessage('$error'));
    }
  }

  void _handleSubtitleCue(List<String> subtitles) {
    if (_disposed) return;
    final primary = subtitles.isNotEmpty ? subtitles[0].trim() : '';
    final secondary = widget.controller._secondarySubtitleId == null
        ? ''
        : (subtitles.length > 1 ? subtitles[1].trim() : '');
    final nextSubtitle = [primary, secondary];
    if (!listEquals(_subtitle, nextSubtitle)) {
      _subtitle = nextSubtitle;
      if (mounted) setState(() {});
    }
    if (primary.isEmpty && secondary.isEmpty) return;
    if (_reportedSubtitleCue) return;
    _reportedSubtitleCue = true;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_subtitle_cue_observed',
      fields: {
        'primary_length': primary.length,
        'secondary_length': secondary.length,
        'render_path': _useNativeLibass ? 'native_libass' : 'flutter_overlay',
      },
    );
  }

  @override
  void didUpdateWidget(covariant MpvVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.musicSoundPreferences != widget.musicSoundPreferences) {
      _musicSoundUpdate = _musicSoundUpdate.then((_) => _applyMusicSound());
    }
    if (oldWidget.videoAudioMode != widget.videoAudioMode ||
        oldWidget.isMusic != widget.isMusic) {
      _videoAudioUpdate = _videoAudioUpdate.then((_) => _applyVideoAudioMode());
    }
    if (!listEquals(
      oldWidget.source.externalSubtitles,
      widget.source.externalSubtitles,
    )) {
      widget.controller._updateExternalSubtitles(
        widget.source.externalSubtitles,
      );
      _emitTracks();
    }
    final subtitleStyleChanged =
        oldWidget.subtitleScale != widget.subtitleScale ||
        oldWidget.subtitleBold != widget.subtitleBold ||
        oldWidget.secondarySubtitleScale != widget.secondarySubtitleScale ||
        oldWidget.secondarySubtitlePosition !=
            widget.secondarySubtitlePosition ||
        oldWidget.primaryAssOverride != widget.primaryAssOverride ||
        oldWidget.secondaryAssOverride != widget.secondaryAssOverride ||
        oldWidget.subtitleBottomPadding != widget.subtitleBottomPadding ||
        oldWidget.subtitleTopPadding != widget.subtitleTopPadding ||
        oldWidget.subtitleBackgroundColor != widget.subtitleBackgroundColor ||
        oldWidget.subtitleBackgroundOpacity !=
            widget.subtitleBackgroundOpacity ||
        oldWidget.subtitleColor != widget.subtitleColor ||
        oldWidget.subtitleOpacity != widget.subtitleOpacity ||
        oldWidget.subtitleOutlineSize != widget.subtitleOutlineSize ||
        oldWidget.subtitleShadowOffset != widget.subtitleShadowOffset;
    final subtitleDelayChanged =
        oldWidget.subtitleDelayMilliseconds != widget.subtitleDelayMilliseconds;
    if (oldWidget.audioDelayMilliseconds != widget.audioDelayMilliseconds) {
      unawaited(widget.controller.setAudioDelay(widget.audioDelayMilliseconds));
    }
    final nativeOptionsChanged =
        oldWidget.anime4kMode != widget.anime4kMode ||
        oldWidget.customConfiguration != widget.customConfiguration ||
        oldWidget.smoothMotion != widget.smoothMotion ||
        oldWidget.gpuNextEnabled != widget.gpuNextEnabled ||
        oldWidget.hdrSubtitleBrightnessEnabled !=
            widget.hdrSubtitleBrightnessEnabled ||
        oldWidget.hdrSubtitlePeakNits != widget.hdrSubtitlePeakNits ||
        oldWidget.hdrToneMapping != widget.hdrToneMapping ||
        oldWidget.hdrTargetPeakNits != widget.hdrTargetPeakNits ||
        oldWidget.fastDecodeEnabled != widget.fastDecodeEnabled ||
        oldWidget.dolbyVisionFixEnabled != widget.dolbyVisionFixEnabled ||
        oldWidget.stretchImageSubtitlesEnabled !=
            widget.stretchImageSubtitlesEnabled ||
        oldWidget.bufferPreset != widget.bufferPreset ||
        oldWidget.decoderPreference != widget.decoderPreference ||
        oldWidget.bufferTimeLimit != widget.bufferTimeLimit ||
        oldWidget.bufferByteLimit != widget.bufferByteLimit ||
        oldWidget.audioOutputMode != widget.audioOutputMode ||
        oldWidget.musicReplayGainMode != widget.musicReplayGainMode ||
        oldWidget.subtitleFontPath != widget.subtitleFontPath ||
        oldWidget.subtitleFontFamily != widget.subtitleFontFamily ||
        oldWidget.ignoreInvalidCertificates != widget.ignoreInvalidCertificates;
    if (nativeOptionsChanged) {
      _refreshNativeOptions(oldWidget);
      return;
    }
    if (subtitleStyleChanged || subtitleDelayChanged) {
      unawaited(
        applyMpvSubtitleStyle(
          _player,
          subtitleScale: widget.subtitleScale,
          subtitleBold: widget.subtitleBold,
          secondarySubtitleScale: widget.secondarySubtitleScale,
          secondarySubtitlePosition: widget.secondarySubtitlePosition,
          primaryAssOverride: widget.primaryAssOverride,
          secondaryAssOverride: widget.secondaryAssOverride,
          subtitleBottomPadding: widget.subtitleBottomPadding,
          subtitleTopPadding: widget.subtitleTopPadding,
          subtitleBackgroundColor: widget.subtitleBackgroundColor,
          subtitleBackgroundOpacity: widget.subtitleBackgroundOpacity,
          subtitleDelayMilliseconds: widget.subtitleDelayMilliseconds,
          subtitleColor: widget.subtitleColor,
          subtitleOpacity: widget.subtitleOpacity,
          subtitleOutlineSize: widget.subtitleOutlineSize,
          subtitleShadowOffset: widget.subtitleShadowOffset,
          subtitleFontPath: widget.subtitleFontPath,
          subtitleFontFamily: widget.subtitleFontFamily,
          coreCapabilities: _coreCapabilities,
        ),
      );
    }
    if (oldWidget.subtitleFontPath != widget.subtitleFontPath) {
      unawaited(_loadCustomSubtitleFont());
    }
  }

  Future<void> _loadCustomSubtitleFont() async {
    final path = widget.subtitleFontPath;
    final loaded = await SubtitleFontRuntime.load(path);
    if (!mounted || widget.subtitleFontPath != path) return;
    setState(() => _customSubtitleFontLoaded = loaded);
  }

  @override
  void dispose() {
    _disposed = true;
    _signed?.close();
    _streamRecovery.dispose();
    _restoreBudget?.cancel();
    unawaited(_tlsRelay?.dispose());
    unawaited(_disc?.dispose());
    if (!_primaryMediaReady.isCompleted) _primaryMediaReady.complete();
    final subscriptions = List<StreamSubscription<dynamic>>.of(_subscriptions);
    _subscriptions.clear();
    widget.controller._detach(_player);
    unawaited(_disposePlayer(subscriptions));
    super.dispose();
  }

  Future<void> _disposePlayer(
    List<StreamSubscription<dynamic>> subscriptions,
  ) async {
    await _cancelSubscriptions(subscriptions);
    await _player.dispose();
  }

  Future<void> _cancelSubscriptions(
    List<StreamSubscription<dynamic>> subscriptions,
  ) async {
    Object? firstError;
    StackTrace? firstStackTrace;
    await Future.wait(
      subscriptions.map((subscription) async {
        try {
          await subscription.cancel();
        } catch (error, stackTrace) {
          firstError ??= error;
          firstStackTrace ??= stackTrace;
        }
      }),
    );
    if (firstError == null) return;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: firstError!,
        stack: firstStackTrace!,
        library: 'cove_player',
        context: ErrorDescription('cancelling MPV stream subscriptions'),
      ),
    );
  }

  Color _subtitleColor() {
    final source = Color(widget.subtitleColor);
    final opacity = widget.subtitleOpacity.clamp(0.0, 1.0).toDouble();
    return Color.fromARGB(
      (source.a * 255 * opacity).round().clamp(0, 255).toInt(),
      (source.r * 255).round().clamp(0, 255).toInt(),
      (source.g * 255).round().clamp(0, 255).toInt(),
      (source.b * 255).round().clamp(0, 255).toInt(),
    );
  }

  List<Shadow> _subtitleShadows() {
    final opacity = widget.subtitleOpacity.clamp(0.0, 1.0).toDouble();
    final black = Color.fromARGB((255 * opacity).round(), 0, 0, 0);
    final outline = widget.subtitleOutlineSize.clamp(0.0, 8.0).toDouble();
    final shadow = widget.subtitleShadowOffset.clamp(0.0, 8.0).toDouble();
    return [
      if (outline > 0 || shadow > 0)
        Shadow(
          color: black,
          offset: Offset(0, shadow),
          blurRadius: outline / 2,
        ),
    ];
  }

  Widget _buildSubtitleLine(String text, double scale, double textScaleFactor) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color(widget.subtitleBackgroundColor)
            .withValues(alpha: widget.subtitleBackgroundOpacity),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Text(
          text,
          textAlign: TextAlign.center,
          textScaler: TextScaler.linear(textScaleFactor),
          style: TextStyle(
            color: _subtitleColor(),
            fontFamily: _customSubtitleFontLoaded
                ? SubtitleFontRuntime.family
                : SubtitlePlaybackPolicy.fallbackFontFamily,
            fontSize: 55 * scale,
            height: 1.25,
            shadows: _subtitleShadows(),
          ),
        ),
      ),
    );
  }

  Widget _buildAndroidSubtitleOverlay(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android || _useNativeLibass) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final area = size.width * size.height;
    const referenceArea = 1920.0 * 1080.0;
    final textScaleFactor = math.sqrt(
      (area / referenceArea).clamp(0.0, 1.0).toDouble(),
    );
    final primary = _subtitle[0];
    final secondary = _subtitle[1];
    if (primary.isEmpty && secondary.isEmpty) return const SizedBox.shrink();
    return Positioned.fill(
      top: size.height * widget.subtitleTopPadding,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment(0, 1 - 2 * widget.subtitleBottomPadding),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (primary.isNotEmpty)
                  _buildSubtitleLine(
                    primary,
                    widget.subtitleScale,
                    textScaleFactor,
                  ),
                if (secondary.isNotEmpty)
                  _buildSubtitleLine(
                    secondary,
                    widget.secondarySubtitleScale,
                    textScaleFactor,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isSecondarySubtitleBitmapTrack() {
    final secondaryNativeId = widget.controller._resolveSubtitleNativeId(
      widget.controller._secondarySubtitleId,
    );
    if (secondaryNativeId == null) return false;
    final track = _player.state.tracks.subtitle
        .where((entry) => entry.id == secondaryNativeId)
        .firstOrNull;
    return SubtitleLayoutPolicy.isBitmapSubtitleCodec(track?.codec);
  }

  bool get _useFlutterSecondarySubtitleOverlay {
    if (!_useNativeLibass) return false;
    if (widget.controller._secondarySubtitleId == null) return false;
    if (_isSecondarySubtitleBitmapTrack()) return false;
    if (!_coreCapabilities.probed) {
      return defaultTargetPlatform == TargetPlatform.android;
    }
    return !_coreCapabilities.supportsNativeSecondaryLayout;
  }

  Future<void> _syncSecondarySubtitleVisibility() async {
    if (_disposed || !_useNativeLibass) return;
    if (widget.controller._secondarySubtitleId == null &&
        _subtitle[1].isNotEmpty) {
      _subtitle = [_subtitle[0], ''];
    }
    final nativeVisible = !_useFlutterSecondarySubtitleOverlay;
    if (_lastNativeSecondaryVisible != nativeVisible) {
      _lastNativeSecondaryVisible = nativeVisible;
      try {
        await runMpvCommand(_player, [
          'set',
          'secondary-sub-visibility',
          nativeVisible ? 'yes' : 'no',
        ]);
      } on Object {
        // Older libmpv builds may reject secondary-sub-visibility changes.
      }
    }
    if (mounted) setState(() {});
  }

  Widget _buildMpvSecondarySubtitleOverlay(BuildContext context) {
    if (!_useFlutterSecondarySubtitleOverlay) {
      return const SizedBox.shrink();
    }
    final cleanedText = SubtitleLayoutPolicy.normalizeOverlaySubtitleText(
      _subtitle[1],
    );
    if (cleanedText.isEmpty) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final area = size.width * size.height;
    const referenceArea = 1920.0 * 1080.0;
    final textScaleFactor = math.sqrt(
      (area / referenceArea).clamp(0.0, 1.0).toDouble(),
    );
    final resolvedPos = SubtitleLayoutPolicy.resolveSecondaryPosition(
      requestedSecondaryPos: widget.secondarySubtitlePosition,
      primaryBottomPadding: widget.subtitleBottomPadding,
      primaryScale: widget.subtitleScale,
      secondaryScale: widget.secondarySubtitleScale,
    );
    final alignY = (resolvedPos / 50.0 - 1.0).clamp(-1.0, 1.0);
    return Positioned.fill(
      top: size.height * widget.subtitleTopPadding,
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Align(
            alignment: Alignment(0, alignY),
            child: _buildSubtitleLine(
              cleanedText,
              SubtitleLayoutPolicy.clampScale(widget.secondarySubtitleScale),
              textScaleFactor,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Transform.flip(
        flipX: kIsWeb && widget.mirror,
        child: Video(
          controller: _videoController,
          pauseUponEnteringBackgroundMode: false,
          resumeUponEnteringForegroundMode: false,
          fit: switch (widget.resizeMode) {
            'fill' => BoxFit.cover,
            'original' => BoxFit.fitWidth,
            'stretch' => BoxFit.fill,
            _ => BoxFit.contain,
          },
          controls: NoVideoControls,
          subtitleViewConfiguration: const SubtitleViewConfiguration(
            visible: false,
          ),
        ),
      ),
      _buildAndroidSubtitleOverlay(context),
      _buildMpvSecondarySubtitleOverlay(context),
    ],
  );
}
