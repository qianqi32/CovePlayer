part of 'home_page.dart';

class _EngineSection extends StatelessWidget {
  const _EngineSection(this.engine, this.android, this.onSelected);
  final PlayerEnginePreference engine;
  final bool android;
  final ValueChanged<PlayerEnginePreference> onSelected;
  @override
  Widget build(BuildContext context) {
    const labels = {
      PlayerEnginePreference.automatic: '自动',
      PlayerEnginePreference.mpv: 'MPV',
      PlayerEnginePreference.mdk: 'MDK',
      PlayerEnginePreference.exoPlayer: 'EXO',
    };
    final details = switch (engine) {
      PlayerEnginePreference.automatic => [
        '按设备选择播放内核',
        '平台适配',
        '自动协商',
        '按来源选择',
      ],
      PlayerEnginePreference.mpv => [
        '适合高规格片源与高级画面调整',
        '多格式解码',
        'HDR 映射',
        'ASS 字幕',
      ],
      PlayerEnginePreference.mdk => ['适合原生视频渲染与跨平台播放', '硬件解码', '精确定位', '字幕样式'],
      PlayerEnginePreference.exoPlayer => [
        'Android 系统播放链路',
        '系统解码',
        '预读下一集',
        '流媒体缓存',
      ],
    };
    return CoveSettingsSection(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isWindowsDesktop)
                Row(
                  children: [
                    for (final entry in labels.entries)
                      if (entry.key != PlayerEnginePreference.exoPlayer)
                        Expanded(
                          child: fluent.ToggleButton(
                            checked: engine == entry.key,
                            onChanged: (_) => onSelected(entry.key),
                            child: Text(entry.value),
                          ),
                        ),
                  ],
                )
              else
                CupertinoSlidingSegmentedControl<PlayerEnginePreference>(
                  groupValue: engine,
                  children: {
                    for (final e in labels.entries)
                      if (android || e.key != PlayerEnginePreference.exoPlayer)
                        e.key: Text(e.value),
                  },
                  onValueChanged: (v) {
                    if (v != null) onSelected(v);
                  },
                ),
              const SizedBox(height: 14),
              Text(
                '${labels[engine]!} 播放引擎',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(details.first),
              const SizedBox(height: 6),
              Text(
                details.skip(1).join('  ·  '),
                style: TextStyle(
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

const _qualityLabels = [
  '无偏好（服务器顺序）',
  '优先 4K',
  '优先 1080P',
  '高码率',
  '高帧率',
  '大文件',
  '低码率',
  '低帧率',
  '小文件',
];
Future<void> _chooseQuality(
  BuildContext context,
  AppPreferences preferences,
) async {
  var pending = preferences.preferredVideoQuality;
  final value = await showCupertinoModalPopup<PreferredVideoQuality>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: CupertinoPopupSurface(
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消'),
                    ),
                    const Text('优先视频质量'),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(ctx, pending),
                      child: const Text('完成'),
                    ),
                  ],
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final q in PreferredVideoQuality.values)
                        CupertinoListTile(
                          title: Text(_qualityLabels[q.index]),
                          trailing: Icon(
                            q == pending
                                ? CupertinoIcons.largecircle_fill_circle
                                : CupertinoIcons.circle,
                            color: q == pending
                                ? Theme.of(ctx).colorScheme.primary
                                : CupertinoColors.secondaryLabel.resolveFrom(
                                    ctx,
                                  ),
                          ),
                          onTap: () => update(() => pending = q),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  if (value != null) await preferences.setPreferredVideoQuality(value);
}
