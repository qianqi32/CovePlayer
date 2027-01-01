import 'dart:convert';

import '../core/storage/app_preferences.dart';
import '../core/storage/cove_secure_storage.dart';

enum DvHardwareState { unknown, verified, blocked }

class MpvDvCache {
  static final local = MpvDvCache();
  static const _key = 'local.mpv.probe.v1';
  String environment = '';
  final _results = <String, int>{};
  bool? vulkan;
  Future<void> _writes = Future.value();

  DvHardwareState state(int profile) => switch (_results['dv$profile']) {
    -1 => DvHardwareState.verified,
    2 => DvHardwareState.blocked,
    _ => DvHardwareState.unknown,
  };

  void record(int profile, bool success) {
    final key = 'dv$profile';
    _results[key] = success
        ? -1
        : (_results[key] == 1 || _results[key] == 2 ? 2 : 1);
  }

  void restore(String key, String? raw) {
    environment = key;
    _results.clear();
    vulkan = null;
    if (raw == null || key.isEmpty) return;
    final data = jsonDecode(raw) as Map;
    if (data['environment'] != key) return;
    vulkan = data['vulkan'] as bool?;
    _results.addAll(Map<String, int>.from(data['results'] as Map));
  }

  String encode() => jsonEncode({
    'environment': environment,
    'vulkan': vulkan,
    'results': _results,
  });
  Future<void> load(String key) async =>
      restore(key, await coveSecureStorage.read(key: _key));
  Future<void> save() {
    final data = encode();
    return _writes = _writes.then(
      (_) => coveSecureStorage.write(key: _key, value: data),
      onError: (Object _) => coveSecureStorage.write(key: _key, value: data),
    );
  }

  Future<void> reset() {
    restore(environment, null);
    return save();
  }
}

typedef DvPlan = ({
  String vo,
  String gpuApi,
  String hwdec,
  String hdrComputePeak,
  String vdLavcDr,
});
DvPlan resolveMpvDvPlan({
  required int? dvProfile,
  required MpvDolbyVisionMode mode,
  required Set<String> profiles,
  required DvHardwareState history,
  String defaultVo = 'gpu',
  String defaultHwdec = 'auto',
  bool vulkan = true,
}) {
  final dv =
      const {5, 7, 8}.contains(dvProfile) && mode != MpvDolbyVisionMode.off;
  final hw =
      mode == MpvDolbyVisionMode.hardware &&
      history != DvHardwareState.blocked &&
      (profiles.contains('dv$dvProfile') ||
          dvProfile == 7 && profiles.contains('dv8'));
  return (
    vo: dv ? 'gpu-next' : defaultVo,
    gpuApi: dv ? (vulkan ? 'vulkan' : 'opengl') : 'auto',
    hwdec: dv ? (hw ? 'mediacodec-copy' : 'no') : defaultHwdec,
    hdrComputePeak: dv ? 'no' : 'auto',
    vdLavcDr: 'yes',
  );
}

class MpvRenderTelemetry {
  const MpvRenderTelemetry(
    this.sourceFormat,
    this.decodeState,
    this.renderState,
    this.displayState,
  );
  final String sourceFormat, decodeState, renderState, displayState;
  Map<String, String> get fields => {
    'source_format': sourceFormat,
    'decode_state': decodeState,
    'render_state': renderState,
    'display_state': displayState,
  };
  String get summary =>
      '片源 $sourceFormat\n解码 $decodeState\n渲染 $renderState\n屏幕能力 $displayState';
}
