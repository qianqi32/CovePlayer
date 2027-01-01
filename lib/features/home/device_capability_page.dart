import 'package:flutter/material.dart';

import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../../player/mpv_dv_render_policy.dart';
import '../player/device_capability_benchmark.dart';

class DeviceCapabilityPage extends StatefulWidget {
  const DeviceCapabilityPage(this.preferences, {super.key});
  final AppPreferences preferences;
  @override
  State<DeviceCapabilityPage> createState() => _DeviceCapabilityPageState();
}

class _DeviceCapabilityPageState extends State<DeviceCapabilityPage> {
  DeviceCapabilityReport? report;
  bool busy = false;
  String? note;
  @override
  void initState() {
    super.initState();
    _detect(initial: true);
  }

  Future<void> _detect({bool initial = false, bool reset = false}) async {
    setState(() {
      busy = true;
      note = null;
      report = null;
    });
    try {
      if (reset) await MpvDvCache.local.reset();
      if (initial && await DeviceCapabilityReport.environmentChanged()) {
        note = '环境已变化，建议重新检测';
      } else {
        report = await DeviceCapabilityReport.inspect();
      }
    } on Object {
      note = '未能读取或保存设备能力，请重新检测';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> _apply(DeviceCapabilityReport r) async {
    final config = recommendPlaybackConfig(r);
    final p = widget.preferences;
    final ui = p.playerUiPreferences;
    final changes = <String, Future<void> Function()>{
      if (p.playerEngine != config.engine)
        '播放内核 → ${config.rife ? "ExoPlayer" : "自动"}': () =>
            p.setPlayerEngine(config.engine),
      if (p.mpvDolbyVisionMode != config.dv)
        'MPV 杜比 → ${config.dv == MpvDolbyVisionMode.hardware ? "硬件修正" : "软件修正"}':
            () => p.setMpvDolbyVisionMode(config.dv),
      if (p.anime4kMode != config.anime)
        'Anime4K → ${r.reduced ? "关闭" : "快速"}': () =>
            p.setAnime4kMode(config.anime),
      if (ui.exoHdrMode != config.hdr)
        'Exo HDR → 保留原始 HDR': () => p.setPlayerUiPreferences(
          p.playerUiPreferences.copyWith(exoHdrMode: config.hdr),
        ),
      if (ui.exoInterpolation != config.rife)
        'Exo RIFE → ${config.rife ? "开启（最高 1080p）" : "关闭"}': () =>
            p.setPlayerUiPreferences(
              p.playerUiPreferences.copyWith(exoInterpolation: config.rife),
            ),
    };
    if (changes.isEmpty) {
      setState(() {
        note = '当前设置已符合推荐';
      });
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('应用推荐设置？'),
        content: Text(changes.keys.join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('应用'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      busy = true;
    });
    try {
      for (final change in changes.values) {
        await change();
      }
      note = '推荐设置已应用';
    } on Object {
      note = '未能保存全部设置，请核对后重试';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: '设备播放能力体检',
    children: [
      if (busy) const LinearProgressIndicator(),
      if (note != null)
        Padding(padding: const EdgeInsets.all(16), child: Text(note!)),
      if (report case final r?) ...[
        for (final group in r.sections.entries)
          CoveSettingsSection(
            title: group.key,
            children: [
              for (final row in group.value.entries)
                CoveSettingsTile(
                  icon: Icons.memory_outlined,
                  title: row.key,
                  subtitle: row.value,
                ),
            ],
          ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            '依据系统声明和本机播放记录推荐。Anime4K 按内存分档，RIFE 使用上次推理耗时。屏幕能力不代表当前影片已触发 HDR。',
          ),
        ),
      ],
      CoveSettingsSection(
        children: [
          CoveSettingsTile(
            icon: Icons.refresh,
            title: '重新检测',
            onTap: busy ? null : () => _detect(),
          ),
          CoveSettingsTile(
            icon: Icons.tune,
            title: '应用推荐设置',
            onTap: busy || report == null ? null : () => _apply(report!),
          ),
          CoveSettingsTile(
            icon: Icons.restart_alt,
            title: '重置 MPV 硬解探测记录',
            onTap: busy ? null : () => _detect(reset: true),
          ),
        ],
      ),
    ],
  );
}
