part of 'mpv_video.dart';

extension _MpvOpening on _MpvVideoState {
  Future<bool> _configureMediaProxy(Uri? proxyUri) async {
    // 本机中继已由应用 HTTP 客户端执行代理策略，只有直接播放才配置 MPV 代理。
    if (_tlsRelay == null && proxyUri != null) {
      try {
        await runMpvCommand(_player, [
          'set',
          'http-proxy',
          proxyUri.toString(),
        ], throwOnError: true);
      } on Object {
        widget.onError(MpvNetworkPolicy.proxyConfigurationFailure);
        return false;
      }
    }
    return true;
  }

  Future<MpvDirect?>? _probeDirect(
    Uri mediaUrl,
    Map<String, String> requestHeaders,
  ) {
    Future<MpvDirect?>? probing;
    if (!kIsWeb &&
        _tlsRelay == null &&
        const {'http', 'https'}.contains(mediaUrl.scheme)) {
      _signed = MpvSignedUrlSession(
        mediaUrl,
        requestHeaders,
        _resumeDirect,
        onExhausted: () {
          if (!_disposed) widget.onError('直链续期失败，请重试');
        },
      );
      final watch = Stopwatch()..start();
      probing = _signed!.resolve().then((result) {
        if (!_disposed && result != null) {
          widget.source.startup?.redirectMs = watch.elapsedMilliseconds;
          widget.source.startup?.response();
        }
        return result;
      });
    }
    return probing;
  }

  // 在 loadfile 前完成首次输出绑定，避免首帧阶段再切换 vo 并触发精确 seek。
  Future<void> _prepareAndroidSurface() async {
    final width = widget.initialVideoWidth;
    final height = widget.initialVideoHeight;
    final native = _player.platform;
    if (native is! NativePlayer ||
        width == null ||
        height == null ||
        width <= 0 ||
        height <= 0 ||
        width > 4096 ||
        height > 4096 ||
        width * height > 4096 * 2160) {
      return;
    }
    const budget = Duration(milliseconds: 300);
    final watch = Stopwatch()..start();
    var ready = false;
    try {
      await _videoController.platform.future.timeout(budget);
      if (_disposed) return;
      final handle = await _player.handle.timeout(budget - watch.elapsed);
      if (_disposed || watch.elapsed >= budget) return;
      const channel = MethodChannel('com.alexmercerind/media_kit_video');
      await channel
          .invokeMethod<void>('VideoOutputManager.SetSurfaceSize', {
            'handle': handle.toString(),
            'width': width.toString(),
            'height': height.toString(),
          })
          .timeout(budget - watch.elapsed);
      while (!_disposed && watch.elapsed < budget) {
        final wid = int.tryParse(await native.getProperty('wid'));
        if (_disposed) return;
        if (wid != null && wid != 0 && wid != -1) {
          final vo = await native.getProperty('vo');
          if (vo == 'gpu' || vo == 'gpu-next') {
            ready = true;
            break;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    } on Exception catch (error) {
      if (_disposed) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_surface_prepare_failed',
        fields: {'error_type': error.runtimeType},
      );
      return;
    }
    if (_disposed) return;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_surface_prepare',
      fields: {'ready': ready, 'elapsed_ms': watch.elapsedMilliseconds},
    );
  }

  Future<void> _resumeDirect(MpvDirect direct) async {
    try {
      await _openingMedia;
      if (_disposed) return;
      final state = _player.state;
      if (_reportedEnd) return;
      await _openPreparedMedia(
        direct.url.toString(),
        direct.headers,
        verified: true,
        resume: state.position,
        play: state.playing,
      );
    } on Object {
      if (!_disposed) widget.onError('直链续播失败，请重试');
    }
  }

  Future<void> _openPreparedMedia(
    String mediaUrl,
    Map<String, String> requestHeaders, {
    required bool verified,
    Duration? resume,
    bool? play,
  }) async {
    final openStopwatch = Stopwatch()..start();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_open_started',
      fields: {
        'header_count': requestHeaders.length,
        'tls_relay': widget.useTlsRelay,
        'range_workers': _tlsRelay?.parallelProxy?.concurrency ?? 0,
        'resume': widget.startPosition > Duration.zero,
        'source_kind': _diagnosticSourceKind(widget.source.url),
      },
    );
    await _nativeOptionsUpdate;
    if (_disposed) return;
    await applyMpvNetworkRequestOptions(
      _player,
      headers: requestHeaders,
      source: widget.source.url,
      reconnect: widget.reconnect,
      verifiedDirect: verified,
      skipDurationProbe: widget.skipDurationProbe,
      hdr: widget.hdr || widget.dolbyVisionFixEnabled,
    );
    if (_disposed) return;
    if (!kIsWeb &&
        !widget.ignoreInvalidCertificates &&
        !_tlsVerificationApplied) {
      _reportPrimaryMediaOpenFailure(MpvNetworkPolicy.tlsVerificationFailure);
      return;
    }
    final native = _player.platform;
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        native is NativePlayer &&
        !widget.isMusic) {
      await MpvDeviceCompatPolicy.load();
      if (_disposed) return;
      if (_compat.audioTrack) await native.setProperty('ao', 'audiotrack');
      native.onPreloaded = () => _routeDolbyVision(native);
    }
    widget.source.startup?.opening();
    final opening = _player.open(
      Media(
        mediaUrl,
        httpHeaders: requestHeaders,
        start:
            resume ??
            (widget.startPosition > Duration.zero
                ? widget.startPosition
                : null),
      ),
      play: widget.controller.playWhenOpened && (play ?? true),
    );
    _openingMedia = opening;
    final apply = _presentation;
    _presentation = null;
    if (apply != null) unawaited(_finishPresentation(apply));
    try {
      await opening;
    } finally {
      if (identical(_openingMedia, opening)) _openingMedia = null;
    }
    if (_disposed) return;
    openStopwatch.stop();
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_open_returned',
      fields: {'elapsed_ms': openStopwatch.elapsedMilliseconds},
    );
    if (_disposed) return;
    _emitTracks();
    unawaited(_loadExternalAudioTracksAfterReady());
    unawaited(_loadPreferredExternalSubtitleAfterReady());
    unawaited(_probeCapabilities());
    unawaited(_syncSecondarySubtitleVisibility());
    try {
      await _player.setRate(widget.speed);
    } catch (_) {
      // 倍速失败不影响开流。
    }
  }

  Future<void> _finishPresentation(
    Future<MpvNativeOptionsResult> Function() apply,
  ) async {
    final generation = _nativeOptionsGeneration;
    try {
      final result = await _queueNativeOptions(apply);
      if (_disposed || generation != _nativeOptionsGeneration) return;
      if (widget.mirror && !kIsWeb) {
        await widget.controller.setMirror(true);
      }
      widget.controller.recordAnime4kPlan(result.anime4kPlan);
      widget.onAnime4kPlan(result.anime4kPlan);
      if (result.optionIssues.contains(MpvNativeOptionIssue.replayGain)) {
        widget.onNativeOptionsWarning?.call(result);
      }
    } on Object catch (error) {
      if (_disposed) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_presentation_failed',
        fields: {'error_type': error.runtimeType},
      );
    }
  }

  Future<void> _probeCapabilities() async {
    final coreCapabilities = await MpvCoreCapabilities.probe(_player);
    if (_disposed) return;
    _coreCapabilities = coreCapabilities;
    widget.controller._coreCapabilities = coreCapabilities;
    widget.onCoreCapabilities(coreCapabilities);
  }

  String _diagnosticSourceKind(Uri uri) {
    final path = uri.path.toLowerCase();
    if (path.contains('/original.strm')) return 'strm-redirect';
    if (path.contains('/stream')) return 'server-stream';
    if (path.contains('/transcode')) return 'server-transcode';
    return uri.host.isEmpty ? 'local' : 'http';
  }

  void _recordRejectedMpvConfiguration(int count) {
    if (count <= 0) return;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_custom_configuration_partial',
      fields: {'rejected_line_count': count},
    );
  }

  void _handleMpvLog(PlayerLog log) {
    if (_disposed) return;
    _streamRecovery.recordLog(log.prefix, log.text);
    if (!_reportedFirstFrame &&
        !widget.isMusic &&
        !_reportedOpenFailure &&
        log.prefix.startsWith('ffmpeg') &&
        MpvNetworkPolicy.httpFailureStatus(log.text) == 503) {
      _streamRecovery.start503Watchdog(
        onTimeout: () {
          if (_disposed ||
              _reportedFirstFrame ||
              _reportedOpenFailure ||
              _reportedEnd) {
            return;
          }
          _reportedOpenFailure = true;
          unawaited(_player.stop());
          widget.onError('HTTP error 503：等待首帧超时，请重试');
        },
      );
    }
    final level = log.level.trim().toLowerCase();
    final isError = level == 'error' || level == 'fatal';
    if (isError && !_switchingDecoder && _compat.device.isNotEmpty) {
      final gpu = log.prefix.startsWith('vo/gpu-next');
      if ((gpu ||
              log.prefix == 'vd' ||
              log.prefix.startsWith('ffmpeg/video')) &&
          RegExp(
            gpu
                ? 'failed to (initialize|create|render)'
                : 'mediacodec.*fail|failed to (open|initialize).*mediacodec',
            caseSensitive: false,
          ).hasMatch(log.text)) {
        unawaited(_fallbackDecoder(gpu));
      }
    }
    final isWarning = level == 'warn' || level == 'warning';
    // media_kit 的错误流会漏掉 FFmpeg 的 HTTP 警告，只保留明确的状态码。
    if ((isWarning || isError) &&
        !_reportedOpenFailure &&
        log.prefix.startsWith('ffmpeg')) {
      final status = MpvNetworkPolicy.httpFailureStatus(log.text);
      if (status != null) {
        _handlePlayerError('HTTP error $status');
      } else if (widget.reconnect && _primaryMediaReady.isCompleted) {
        _signed?.recover(log.text);
      }
    }
    if (defaultTargetPlatform == TargetPlatform.android &&
        !_dvSoftwareRetry &&
        _dvProfile == 7 &&
        _dvHardwareActive &&
        widget.dolbyVisionMode == MpvDolbyVisionMode.hardware &&
        log.prefix.startsWith('ffmpeg') &&
        (log.text.contains('Dolby Vision RPU conversion failed') ||
            log.text.contains('No usable Dolby Vision profile 7 path'))) {
      _finishDv(false);
      _dvSoftwareRetry = true;
      unawaited(_retryDvSoftware());
    }
    if (isWarning && defaultTargetPlatform != TargetPlatform.windows) return;
    if (isError || isWarning) {
      debugPrint(
        '[CoveMpv] level=$level prefix=${CrashSanitizer.redact(log.prefix)} '
        'message=${CrashSanitizer.redact(log.text)}',
      );
    }
    RuntimeDiagnosticLog.instance.record(
      level: isError
          ? RuntimeDiagnosticLevel.error
          : isWarning
          ? RuntimeDiagnosticLevel.warning
          : RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_native_log',
      verbose: !isError && !isWarning,
      fields: {'prefix': log.prefix, 'mpv_level': level, 'message': log.text},
    );
    if ((isWarning || isError) &&
        defaultTargetPlatform == TargetPlatform.windows) {
      final message = log.text;
      final failure = switch (message) {
        _
            when message.contains(
              "Dolby Vision EL: 'dovi_split' BSF not available",
            ) =>
          '内核缺少增强层拆分器',
        _ when message.contains('Failed to set up enhancement-layer decoder') =>
          '增强层解码器初始化失败',
        _ when message.contains('Failed to set up enhancement-layer pairing') =>
          '增强层配对失败',
        _
            when message.contains('Failed setting up enhancement layer') ||
                message.contains('Failed sampling enhancement layer') =>
          '增强层渲染失败，已回落至基础层',
        _ => null,
      };
      if (failure != null && _enhancementStatus != failure) {
        _enhancementStatus = failure;
        _emitSnapshot();
      }
    }
    _recordMpvTransportIssue(log.text);
    if (isError && !_primaryMediaReady.isCompleted && !_reportedOpenFailure) {
      final prefix = log.prefix.trim().toLowerCase();
      final text = log.text.trim();
      if (MpvNetworkPolicy.isTlsHandshakeError(text)) {
        _handlePlayerError(text);
      } else if (prefix == 'stream' &&
          text.toLowerCase().startsWith('failed to open') &&
          !MpvNetworkPolicy.isSubtitleError(text) &&
          playerAudioTrackForMpvError(_externalAudioTracks, text) == null) {
        _reportPrimaryMediaOpenFailure(_pendingOpenFailureMessage(text));
      }
    }
  }

  void _recordMpvTransportIssue(String message) {
    final normalized = message.toLowerCase();
    final issue = switch (true) {
      _ when normalized.contains('server ignored range request') => (
        'mpv_range_rejected',
        '服务器未遵守 MPV 的 Range 起始偏移请求',
      ),
      _ when normalized.contains('read interrupted') => (
        'mpv_read_interrupted',
        'MPV 网络读取被中断',
      ),
      _
          when normalized.contains('content-encoding') &&
              (normalized.contains('compress') ||
                  normalized.contains('gzip')) =>
        ('mpv_compressed_response', '媒体响应使用了不适合字节定位的压缩编码'),
      _ => null,
    };
    if (issue == null) return;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.warning,
      category: RuntimeDiagnosticCategory.network,
      event: issue.$1,
      fields: {'detail': issue.$2},
    );
  }

  Future<void> _retryDvSoftware() async {
    final native = _player.platform;
    if (native is! NativePlayer || _disposed) return;
    try {
      final options = (await native.getProperty('vd-lavc-o'))
          .split(',')
          .where(
            (v) =>
                v.isNotEmpty &&
                !v.startsWith('dolby_vision=') &&
                !v.startsWith('dv_p7_mode='),
          );
      if (_disposed) return;
      await native.setProperty(
        'vd-lavc-o',
        [...options, 'dolby_vision=1', 'dv_p7_mode=native'].join(','),
        throwOnError: true,
      );
      if (_disposed) return;
      await native.setProperty('hwdec', 'no', throwOnError: true);
      if (_disposed) return;
      await native.setProperty('interpolation', 'no', throwOnError: true);
      await native.setProperty('video-sync', 'audio', throwOnError: true);
      _enhancementStatus = 'P7 硬件路径失败，已请求软件重映射';
    } on Object {
      if (_disposed) return;
      _enhancementStatus = 'P7 硬件路径失败，无法切换软件重映射';
    }
    _emitSnapshot();
  }

  // 在解封装完成、视频解码器创建前读取码流，避免依赖服务器的 DV 标签。
  Future<void> _routeDolbyVision(NativePlayer native) async {
    try {
      await _restoreDv(native);
      if (_compat.gpuNextBroken &&
          await native.getProperty('vo') == 'gpu-next') {
        native.useAndroidGpuNext = false;
        await native.setProperty('vo', 'gpu');
      }
      final count =
          int.tryParse(await native.getProperty('track-list/count')) ?? 0;
      for (var index = 0; index < count; index++) {
        final track = 'track-list/$index';
        if (await native.getProperty('$track/type') != 'video' ||
            await native.getProperty('$track/albumart') == 'yes') {
          continue;
        }
        _codec = await native.getProperty('$track/codec');
        final current = await native.getProperty('hwdec');
        final adjusted = _compat.hwdec(current, _codec);
        if (adjusted != current) await native.setProperty('hwdec', adjusted);
        if (widget.dolbyVisionMode == MpvDolbyVisionMode.off ||
            _compat.gpuNextBroken) {
          return;
        }
        final profile = int.tryParse(
          await native.getProperty('$track/dolby-vision-profile'),
        );
        if (_disposed || !const {5, 7, 8}.contains(profile)) return;
        final codecs = DeviceCapabilities.dvProfiles;
        final supported = codecs.contains('dv$profile');
        final convert = profile == 7 && !supported && codecs.contains('dv8');
        // P5 没有可直接显示的兼容基础层，不能剥离元数据后按普通 HEVC 播放。
        final plan = resolveMpvDvPlan(
          dvProfile: profile,
          mode: widget.dolbyVisionMode,
          profiles: codecs,
          history: MpvDvCache.local.state(profile!),
        );
        final hwdec = _compat.hwdec(plan.hwdec, _codec);
        final reshape = hwdec == 'no';
        await _beginDv(native, plan);
        final mode = convert
            ? 'convert'
            : supported
            ? 'native'
            : 'strip';
        final options = (await native.getProperty('vd-lavc-o'))
            .split(',')
            .where(
              (v) =>
                  v.isNotEmpty &&
                  !v.startsWith('dolby_vision=') &&
                  !v.startsWith('dv_p7_mode='),
            );
        await native.setProperty(
          'vd-lavc-o',
          [
            ...options,
            'dolby_vision=${reshape || supported || convert ? 1 : 0}',
            'dv_p7_mode=${reshape ? 'native' : mode}',
          ].join(','),
          throwOnError: true,
        );
        await native.setProperty('hwdec', hwdec, throwOnError: true);
        native.useAndroidGpuNext = true;
        final wid = int.tryParse(await native.getProperty('wid'));
        if (wid != null && wid != 0 && wid != -1) {
          await native.setProperty(
            'vo',
            plan.vo,
            waitForInitialization: false,
            throwOnError: true,
          );
        }
        await native.setProperty('dither', 'fruit', throwOnError: false);
        _dvProfile = profile;
        _dvHardwareActive = _dvHardwarePending = !reshape;
        _enhancementStatus = reshape
            ? '请求 gpu-next 软件重映射'
            : convert
            ? '请求 P7 → P8.1'
            : supported
            ? '请求原生 P$profile'
            : '使用兼容基础层';
        return;
      }
    } on Object catch (error) {
      if (_disposed) return;
      await _restoreDv(native);
      _enhancementStatus = '杜比视界路由设置失败';
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_dv_route_failed',
        fields: {'error_type': error.runtimeType.toString()},
      );
    }
  }

  void _markPrimaryMediaReady() {
    if (_primaryMediaReady.isCompleted) return;
    _pendingPrimaryMediaErrors.clear();
    _primaryMediaReady.complete();
    _emitTracks();
  }

  void _markPrimaryMediaReadyIfAvailable() {
    final state = _player.state;
    if (!kIsWeb &&
        !widget.isMusic &&
        !_readingDecodeStats &&
        !_disposed &&
        _sampleClock.elapsedMilliseconds >= 2000 &&
        _player.platform is NativePlayer) {
      unawaited(_sampleDecodeStats(_player.platform as NativePlayer));
    }
    final video = state.track.video;
    final audio = state.track.audio;
    final videoParams = state.videoParams;
    final hasVideoDimensions =
        (videoParams.w ?? video.w ?? 0) > 0 &&
        (videoParams.h ?? video.h ?? 0) > 0;
    final hasPlayableTrack =
        state.tracks.video.any(
          (track) => track.id != 'auto' && track.id != 'no',
        ) ||
        state.tracks.audio.any(
          (track) => track.id != 'auto' && track.id != 'no',
        );
    final hasDecoder =
        video.codec?.isNotEmpty == true || audio.codec?.isNotEmpty == true;
    if (state.duration > Duration.zero ||
        hasVideoDimensions ||
        hasPlayableTrack ||
        hasDecoder) {
      _markPrimaryMediaReady();
    }
  }

  Future<void> _fallbackDecoder(bool gpu) async {
    final native = _player.platform;
    if (native is! NativePlayer || _disposed) return;
    _switchingDecoder = true;
    try {
      final key = gpu ? 'vo' : 'hwdec';
      final previous = await native.getProperty(key);
      if (gpu
          ? previous != 'gpu-next'
          : !const {'mediacodec', 'mediacodec-copy'}.contains(previous)) {
        return;
      }
      await _compat.record(previous, _codec);
      if (_disposed) return;
      if (gpu) native.useAndroidGpuNext = false;
      await native.setProperty(
        key,
        gpu ? 'gpu' : _compat.hwdec(previous, _codec),
        throwOnError: true,
      );
    } on Object {
      if (!_disposed) widget.onError('解码兼容模式切换失败');
    } finally {
      _switchingDecoder = false;
    }
  }

  void _handlePlayerError(Object error) {
    if (_disposed || _reportedOpenFailure) return;
    final message = WebPlaybackPolicy.errorMessage(error, web: kIsWeb).trim();
    if (_primaryMediaReady.isCompleted) {
      // media_kit 1.1.x forwards every error-level vd/ad/cplayer/stream log to
      // this stream. Once the primary media is usable, those messages are not
      // terminal; completion/early-EOF events own playback failure instead.
      final externalAudio = playerAudioTrackForMpvError(
        _externalAudioTracks,
        message,
      );
      if (externalAudio != null &&
          _reportedExternalAudioFailureKeys.add(externalAudio.url.toString())) {
        widget.onExternalAudioFailure?.call(
          PlayerAudioTrackFailure(
            label: externalAudio.label,
            codec: externalAudio.codec,
            language: externalAudio.language,
            message: _externalAudioFailureMessage(error),
            sourceKey: externalAudio.url.toString(),
          ),
        );
      } else if (MpvNetworkPolicy.isSubtitleError(message)) {
        widget.onError(message);
      } else if (widget.reconnect) {
        _signed?.recover(message);
      }
      return;
    }
    if (message.isEmpty ||
        (_pendingPrimaryMediaErrors.isNotEmpty &&
            _pendingPrimaryMediaErrors.last == message)) {
      return;
    }
    if (_pendingPrimaryMediaErrors.length >=
        _MpvVideoState._maximumPendingOpenErrors) {
      _pendingPrimaryMediaErrors.removeAt(0);
    }
    _pendingPrimaryMediaErrors.add(message);
  }

  String _pendingOpenFailureMessage(String fallback) =>
      _pendingPrimaryMediaErrors.isEmpty
      ? fallback
      : '${_pendingPrimaryMediaErrors.join('\n')}\n$fallback';

  void _reportPrimaryMediaOpenFailure(Object error) {
    if (_disposed || _reportedOpenFailure || _primaryMediaReady.isCompleted) {
      return;
    }
    _reportedOpenFailure = true;
    widget.onError(WebPlaybackPolicy.errorMessage(error, web: kIsWeb));
  }
}
