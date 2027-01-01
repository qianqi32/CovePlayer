part of 'mpv_video.dart';

extension _MpvRender on _MpvVideoState {
  Future<void> _restoreDv(NativePlayer native) async {
    final previous = _beforeDv;
    if (previous == null) return;
    native.useAndroidGpuNext = false;
    for (final item in previous.entries) {
      try {
        await native.setProperty(item.key, item.value, throwOnError: true);
      } on Object {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'mpv_dv_restore_failed',
          fields: {'option': item.key},
        );
      }
    }
    _beforeDv = null;
    _dvSoftwareRetry = false;
    _dvHardwareActive = _dvHardwarePending = false;
    _dvProfile = null;
    _enhancementStatus = null;
    _telemetry = null;
  }

  Future<void> _beginDv(NativePlayer native, DvPlan plan) async {
    _beforeDv = {
      'gpu-api': 'auto',
      'hdr-compute-peak': 'auto',
      for (final key in [
        'vd-lavc-dr',
        'hwdec',
        'vd-lavc-o',
        'dither',
        'vo',
        'tone-mapping',
        'target-colorspace-hint',
        'video-sync',
        'interpolation',
      ])
        key: await native.getProperty(key),
    };
    try {
      await native.setProperty('gpu-api', plan.gpuApi, throwOnError: true);
      if (await native.getProperty('gpu-api') != plan.gpuApi) {
        throw StateError('gpu-api');
      }
      MpvDvCache.local.vulkan = true;
    } on Object {
      MpvDvCache.local.vulkan = false;
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.playback,
        event: 'mpv_dv_vulkan_fallback_opengl',
      );
      await native.setProperty('gpu-api', 'opengl', throwOnError: true);
      if (await native.getProperty('gpu-api') != 'opengl') {
        throw StateError('OpenGL unavailable');
      }
    } finally {
      unawaited(MpvDvCache.local.save());
    }
    await native.setProperty(
      'hdr-compute-peak',
      plan.hdrComputePeak,
      throwOnError: true,
    );
    await native.setProperty('vd-lavc-dr', plan.vdLavcDr, throwOnError: true);
    await native.setProperty('tone-mapping', 'spline', throwOnError: true);
    await native.setProperty(
      'target-colorspace-hint',
      'yes',
      throwOnError: true,
    );
    if (widget.smoothMotion) {
      await native.setProperty('interpolation', 'no', throwOnError: true);
      await native.setProperty('video-sync', 'audio', throwOnError: true);
    }
  }

  void _finishDv(bool success) {
    if (!_dvHardwareActive ||
        _dvProfile == null ||
        (success && !_dvHardwarePending)) {
      return;
    }
    if (!success) _dvHardwareActive = false;
    _dvHardwarePending = false;
    MpvDvCache.local.record(_dvProfile!, success);
    unawaited(MpvDvCache.local.save());
  }

  Future<void> _renderStats(
    List<String?> values,
    Future<String?> Function(String) read,
  ) async {
    if (!_reportedFirstFrame ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    if (values[0] != null) _finishDv(values[0] != 'no');
    final extra = await Future.wait(
      [
        'video-params/gamma',
        'gpu-api',
        'video-out-params/gamma',
        'current-tracks/video/dolby-vision-profile',
      ].map(read),
    );
    if (_disposed) return;
    final pixel = values[3] ?? '未知';
    final profile = extra[3] ?? _dvProfile;
    final result = MpvRenderTelemetry(
      [
        values[4] ?? '未知',
        if (profile != null) 'DV P$profile',
        extra[0] ?? '未知',
      ].join(' · '),
      [
        values[0] ?? '未知',
        pixel,
        pixel.startsWith('p010') ? 'P010 10-bit' : '未观测到 P010',
      ].join(' · '),
      [values[5], extra[1], extra[2]].map((v) => v ?? '未知').join(' · '),
      DeviceCapabilities.displayHdr.isEmpty
          ? '未报告 HDR'
          : DeviceCapabilities.displayHdr.join(' / '),
    );
    if (_telemetry?.summary == result.summary) return;
    _telemetry = result;
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'mpv_render_layers',
      fields: result.fields,
    );
  }
}
