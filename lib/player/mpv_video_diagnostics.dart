part of 'mpv_video.dart';

extension _MpvDiagnostics on _MpvVideoState {
  Future<void> _observeFirstFrame() async {
    try {
      final elapsed = Stopwatch()..start();
      // 预先创建 Surface 后，尺寸相同的首帧不会再触发尺寸变更通知。
      // Android 只认实际视频输出和解码帧，不能把空纹理当成首帧。
      if (defaultTargetPlatform == TargetPlatform.android && !widget.isMusic) {
        final native = _player.platform as NativePlayer;
        while (!_disposed && !_reportedOpenFailure && !_reportedFirstFrame) {
          if (elapsed.elapsed >= _firstFrameTimeout) {
            throw TimeoutException('MPV video output');
          }
          final output = await native.getProperty('current-vo');
          if (_disposed || _reportedOpenFailure) return;
          if (output.isNotEmpty && output != 'null') {
            final frame = await native.getProperty(
              'video-frame-info/interlaced',
            );
            if (frame == 'yes' || frame == 'no') break;
          }
          await Future<void>.delayed(
            Duration(
              milliseconds: elapsed.elapsedMilliseconds < 1000 ? 40 : 150,
            ),
          );
        }
      } else {
        await _videoController.waitUntilFirstFrameRendered.timeout(
          _firstFrameTimeout,
        );
      }
      if (_disposed || _reportedOpenFailure) return;
      if (!_reportedFirstFrame) {
        _reportedFirstFrame = true;
        _streamRecovery.cancelWatchdog();
        widget.onFirstFrame();
        final native = _player.platform;
        if (!_readingDecodeStats && native is NativePlayer) unawaited(_sampleDecodeStats(native));
      }
      await _recordWindowsRenderState(
        event: 'mpv_first_frame_rendered',
        level: RuntimeDiagnosticLevel.info,
      );
    } on TimeoutException {
      if (_disposed || _reportedOpenFailure || _reportedFirstFrame) return;
      _finishDv(false);
      await _recordWindowsRenderState(
        event: 'mpv_first_frame_timeout',
        level: RuntimeDiagnosticLevel.warning,
      );
    } catch (error) {
      if (_disposed) return;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.error,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_video_output_failed',
        fields: {'error': error},
      );
    }
  }

  Future<void> _sampleDecodeStats(NativePlayer native) async {
    _readingDecodeStats = true;
    _sampleClock.reset();
    Future<String?> read(String key) async {
      try {
        final value = (await native.getProperty(key)).trim();
        return value.isEmpty || value == 'null' ? null : value;
      } on Object {
        // 不同 libmpv 构建可读取的属性不同。
        return null;
      }
    }

    try {
      final values = await Future.wait([
        read('hwdec-current'),
        read('decoder-frame-drop-count'),
        read('frame-drop-count'),
        read('video-params/pixelformat'),
        read('video-codec'),
        read('current-vo'),
        read('video-frame-info/interlaced'),
        read('cache-speed'),
        read('file-size'),
        read('file-format'),
      ]);
      if (_disposed || _reportedOpenFailure) return;
      _streamRecovery.fileSize ??= int.tryParse(values[8] ?? '');
      _streamRecovery.format ??= values[9];
      _hardware = switch (values[0]) {
        null => null,
        'no' => false,
        _ => true,
      };
      if (_dvSoftwareRetry && values[0] == 'no' && values[5] == 'gpu-next') {
        _enhancementStatus = 'P7 已回退 gpu-next 软件解码';
      }
      _decoderDrops = int.tryParse(values[1] ?? '');
      _outputDrops = int.tryParse(values[2] ?? '');
      final pixel = values[3] ?? '';
      _bitDepth = int.tryParse(
        RegExp(r'(?:p0?|yuv)(10|12|16)(?:le|be)?$')
                .firstMatch(pixel)
                ?.group(1) ??
            '',
      );
      _decoder = values[4];
      final speed = double.tryParse(values[7] ?? '');
      _inputBitrate = speed != null && speed.isFinite && speed >= 0
          ? (speed * 8).round()
          : null;
      if (!_reportedFirstFrame &&
          values[5] != null &&
          (values[6] == 'yes' || values[6] == 'no')) {
        _reportedFirstFrame = true;
        _streamRecovery.cancelWatchdog();
        widget.onFirstFrame();
      }
      await _renderStats(values,read);
      if (!_disposed) _emitSnapshot();
    } finally {
      _readingDecodeStats = false;
    }
  }

  Future<void> _recordWindowsRenderState({
    required String event,
    required RuntimeDiagnosticLevel level,
  }) async {
    final nativePlayer = _player.platform;
    if (nativePlayer is! NativePlayer) return;
    Future<String?> property(String name, {bool osd = false}) async {
      try {
        final value = await nativePlayer.getProperty(name, osd: osd);
        return value.trim().isEmpty ? null : value;
      } catch (_) {
        return null;
      }
    }

    final values = await Future.wait([
      property('current-vo'),
      property('hwdec-current'),
      property('video-format'),
      property('video-params/gamma'),
      property('video-out-params/gamma'),
      property('video-params/pixelformat'),
      property('container-fps'),
    ]);
    if (_disposed) return;
    final fps = double.tryParse(values.last ?? '');
    if (fps != null && fps.isFinite && fps > 0) _containerFps = fps;
    final path = <String>[];
    const names = ['vo', 'hwdec', 'format', 'gamma', 'out-gamma', 'pix'];
    for (var i = 0; i < names.length; i++) {
      final value = values[i];
      if (value == 'null') continue;
      if (value != null && RegExp(r'^[a-zA-Z0-9_.+-]{1,32}$').hasMatch(value)) {
        if (names[i] == 'format') _videoFormat = value;
        path.add('${names[i]}=$value');
      }
    }
    final profile = int.tryParse(
      await property('current-tracks/video/dolby-vision-profile') ?? '',
    );
    if (_disposed) return;
    if (profile != null && profile > 0 && profile <= 15) _dvProfile = profile;
    if (defaultTargetPlatform == TargetPlatform.android &&
        _dvProfile != null && _enhancementStatus != null &&
        event == 'mpv_first_frame_rendered') {
      final passes = await property('vo-passes', osd: true);
      if (_disposed) return;
      final reshape = passes?.toLowerCase().contains('reshaping') == true;
      final pathStatus = switch ((values[0], values[1])) {
        ('gpu-next', 'no') => 'gpu-next 软件解码',
        ('gpu-next', 'mediacodec-copy') => 'gpu-next 硬件拷贝解码',
        _ => '未确认预期渲染路径',
      };
      _enhancementStatus = '$pathStatus · ${reshape ? '观察到重映射阶段' : 'RPU 生效未确认'}';
    }
    if (defaultTargetPlatform == TargetPlatform.windows) {
      // P7 也可能是 MEL。只报告实际渲染阶段或内核明确返回的失败。
      if (values[0] == 'gpu-next' &&
          (_dvProfile == 7 || widget.dolbyVisionFixEnabled)) {
        final passes = await property('vo-passes', osd: true);
        if (_disposed) return;
        if (passes?.toLowerCase().contains('enhancement layer') == true) {
          _enhancementStatus ??= '已观察到增强层渲染阶段';
        }
      } else if (_dvProfile == 7 &&
          values[0] != null &&
          values[0] != 'gpu-next') {
        _enhancementStatus ??= '当前输出未使用 gpu-next';
      }
    }
    _renderPath = path.isEmpty ? null : path.join(' ');
    _emitSnapshot();
    RuntimeDiagnosticLog.instance.record(
      level: level,
      category: RuntimeDiagnosticCategory.playback,
      event: event,
      fields: {
        'current_vo': values[0],
        'hwdec': values[1],
        'video_format': values[2],
        'has_video_track': _player.state.track.video.id != 'no',
      },
    );
  }

  void _emitSnapshot() {
    _markPrimaryMediaReadyIfAvailable();
    final state = _player.state;
    final video = state.track.video;
    final audio = state.track.audio;
    final videoParams = state.videoParams;
    final audioParams = state.audioParams;
    widget.onSnapshot(
      PlaybackVideoSnapshot(
        position: state.position,
        duration: state.duration,
        bufferedPosition: state.buffer,
        playing: state.playing,
        buffering: state.buffering,
        volume: state.volume,
        mediaReady: _primaryMediaReady.isCompleted,
        videoCodec: video.codec ?? _videoFormat,
        audioCodec: audio.codec,
        videoWidth: videoParams.w ?? video.w,
        videoHeight: videoParams.h ?? video.h,
        videoFrameRate: video.fps ?? _containerFps,
        renderPath: _renderPath,
        dvProfile: _dvProfile,
        enhancementStatus: _telemetry == null ? _enhancementStatus : [_enhancementStatus, _telemetry!.summary].nonNulls.join('\n'),
        inputBitrate: _inputBitrate,
        videoHardware: _hardware,
        decoderDrops: _decoderDrops,
        droppedFrames: _outputDrops,
        videoBitDepth: _bitDepth,
        videoDecoder: video.decoder ?? _decoder,
        audioDecoder: audio.decoder,
        audioSampleRate: audioParams.sampleRate ?? audio.samplerate,
        audioChannels: audioParams.channelCount ?? audio.channelscount,
      ),
    );
  }
}
