import 'dart:convert';

import '../../app/device_capabilities.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/cove_secure_storage.dart';
import '../../player/mpv_dv_render_policy.dart';

class DeviceCapabilityReport {
  const DeviceCapabilityReport(this.data);
  final Map<String, dynamic> data;
  bool stale(String key) => data['environment'] != key || key.isEmpty;
  bool get reduced => data['reduced'] == true;
  bool get hasModel => data['model'] == true;
  bool get realtime =>
      hasModel && !reduced && data['ok'] == true && (data['p95'] ?? 0) > 0;
  bool supports(String key) => (data['formats'] as List).contains(key);
  bool blocked(int p) => (data['blocked'] as List).contains(p);
  bool dv(int p) => (data['dv'] as List).contains('dv$p') && !blocked(p);
  String profile(int p) => blocked(p)
      ? '历史异常已规避'
      : dv(p)
      ? '系统支持'
      : p == 7 && dv(8)
      ? '建议转 P8.1'
      : '建议软解';
  String get motion => !hasModel
      ? '未导入模型'
      : data['p95'] == 0
      ? '尚无播放样本'
      : '${data['size']} · P95 ${(data['p95'] / 1000).toStringAsFixed(1)} ms · ${realtime ? "可尝试" : "建议关闭"}';
  Map<String, Map<String, String>> get sections => {
    '视频解码能力': {
      for (final entry in const {
        'avc4k': 'H.264 4K',
        'main10': 'HEVC Main10',
        'av1': 'AV1',
      }.entries)
        entry.value: supports(entry.key) ? '硬件支持' : '未确认硬解',
      for (final p in [5, 7, 8]) 'Dolby Vision P$p': profile(p),
    },
    '渲染与显示': {
      'Vulkan': switch (data['vulkan']) {
        true => 'MPV 参数回读成功',
        false => 'MPV 已回退 OpenGL',
        _ => data['vk'] == true ? '系统支持 · MPV 未验证' : '系统未报告',
      },
      'OpenGL ES': data['gl'],
      '屏幕 HDR': (data['screen'] as List).isEmpty
          ? '未报告 HDR'
          : (data['screen'] as List).join(' / '),
    },
    '画质增强': {'Anime4K': reduced ? '建议关闭' : '建议快速档', 'Exo RIFE': motion},
  };
  static const _key = 'local.playback.report.v1';
  static Future<DeviceCapabilityReport> inspect() async {
    final data = await DeviceCapabilities.inspectPlayback();
    final cache = MpvDvCache.local;
    if (DeviceCapabilities.environment.isEmpty) throw StateError('缺少系统能力信息');
    if (cache.environment != DeviceCapabilities.environment) {
      await cache.load(DeviceCapabilities.environment);
    }
    final report = DeviceCapabilityReport({
      ...data,
      'environment': DeviceCapabilities.environment,
      'dv': DeviceCapabilities.dvProfiles.toList(),
      'screen': DeviceCapabilities.displayHdr,
      'blocked': [
        for (final p in [5, 7, 8])
          if (cache.state(p) == DvHardwareState.blocked) p,
      ],
      'vulkan': cache.vulkan,
      'reduced': DeviceCapabilities.prefersReducedEffects,
    });
    await coveSecureStorage.write(key: _key, value: jsonEncode(report.data));
    return report;
  }

  static Future<bool> environmentChanged() async {
    final saved = await coveSecureStorage.read(key: _key);
    return saved != null &&
        DeviceCapabilityReport(jsonDecode(saved))
            .stale(DeviceCapabilities.environment);
  }
}

typedef PlaybackRecommendation = ({
  MpvDolbyVisionMode dv,
  Anime4kMode anime,
  bool rife,
  PlayerEnginePreference engine,
  ExoHdrMode hdr,
});
PlaybackRecommendation recommendPlaybackConfig(DeviceCapabilityReport report) =>
    (
      dv: [5, 7, 8].any(report.dv)
          ? MpvDolbyVisionMode.hardware
          : MpvDolbyVisionMode.software,
      anime: report.reduced ? Anime4kMode.off : Anime4kMode.fast,
      rife: report.realtime,
      engine: report.realtime
          ? PlayerEnginePreference.exoPlayer
          : PlayerEnginePreference.automatic,
      hdr: ExoHdrMode.original,
    );
