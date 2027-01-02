part of 'player_page.dart';

class _AudioVideoDrawerTab extends StatelessWidget {
  const _AudioVideoDrawerTab({
    required this.supportsEngineSwitch,
    required this.decoderChoices,
    required this.currentEngine,
    required this.onSelectEngine,
    required this.speed,
    required this.onSetSpeed,
    required this.resizeMode,
    required this.mirror,
    required this.onToggleMirror,
    required this.onSetResizeMode,
    required this.supportsDynamicBlackBarCrop,
    required this.dynamicBlackBarCropEnabled,
    required this.onToggleDynamicBlackBarCrop,
    required this.supportsAnime4k,
    required this.anime4kPlan,
    required this.onApplyAnime4kMode,
    required this.audioTracks,
    required this.onSelectAudio,
  });

  final bool supportsEngineSwitch;
  final Widget? decoderChoices;
  final PlayerEnginePreference currentEngine;
  final ValueChanged<PlayerEnginePreference> onSelectEngine;
  final double speed;
  final ValueChanged<double> onSetSpeed;
  final bool mirror;
  final VoidCallback onToggleMirror;
  final String resizeMode;
  final ValueChanged<String> onSetResizeMode;
  final bool supportsDynamicBlackBarCrop;
  final bool dynamicBlackBarCropEnabled;
  final VoidCallback onToggleDynamicBlackBarCrop;
  final bool supportsAnime4k;
  final Anime4kPlan? anime4kPlan;
  final ValueChanged<Anime4kMode> onApplyAnime4kMode;
  final List<_Track> audioTracks;
  final ValueChanged<_Track?> onSelectAudio;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    const resizeModes = [
      ('fit', '适应'),
      ('fill', '填充'),
      ('stretch', '拉伸'),
      ('original', '原始比例'),
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      children: [
        if (supportsEngineSwitch) ...[
          _DrawerSectionHeader(l10n.text('播放内核')),
          Align(
            alignment: Alignment.centerLeft,
            child: CoveDesktopSegments(
              options: const {
                PlayerEnginePreference.mdk: 'MDK',
                PlayerEnginePreference.mpv: 'MPV',
              },
              selected: currentEngine,
              onChanged: onSelectEngine,
            ),
          ),
          const SizedBox(height: 9),
        ],
        if (decoderChoices != null) ...[
          _DrawerSectionHeader(l10n.text('解码模式')),
          decoderChoices!,
          const SizedBox(height: 9),
        ],
        _WindowsPlaybackSpeedPanel(speed: speed, onChanged: onSetSpeed),
        const SizedBox(height: 9),
        _DrawerSectionHeader(l10n.text('画面比例')),
        _DrawerOptions(
          children: [
            for (final entry in resizeModes)
              _DrawerChoicePill(
                label: l10n.text(entry.$2),
                selected: resizeMode == entry.$1,
                onTap: () => onSetResizeMode(entry.$1),
              ),
          ],
        ),
        _DrawerToggleRow(label: '画面水平镜像', value: mirror, onTap: onToggleMirror),
        if (supportsDynamicBlackBarCrop) ...[
          const SizedBox(height: 14),
          _DrawerToggleRow(
            label: l10n.text('动态去黑边'),
            value: dynamicBlackBarCropEnabled,
            onTap: onToggleDynamicBlackBarCrop,
          ),
        ],
        if (supportsAnime4k) ...[
          const SizedBox(height: 9),
          for (final group in const [
            (
              '超分预设',
              [
                Anime4kMode.off,
                Anime4kMode.adaptiveSharpen,
                Anime4kMode.artCnn,
              ],
              [Anime4kMode.fsr1, Anime4kMode.nvScaler],
            ),
            (
              'Anime4K',
              [Anime4kMode.fast, Anime4kMode.balanced, Anime4kMode.highQuality],
              [Anime4kMode.modeA, Anime4kMode.modeB],
            ),
          ]) ...[
            _DrawerSectionHeader(l10n.text(group.$1)),
            for (final modes in [group.$2, group.$3])
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _DrawerOptions(
                  children: [
                    for (final mode in modes)
                      _DrawerChoicePill(
                        label: switch (mode) {
                          Anime4kMode.off => l10n.text('关闭'),
                          Anime4kMode.adaptiveSharpen => l10n.text('锐化'),
                          Anime4kMode.artCnn => 'ArtCNN',
                          Anime4kMode.fsr1 => 'FSR1',
                          Anime4kMode.nvScaler => 'NVScaler',
                          Anime4kMode.fast => l10n.text('快速'),
                          Anime4kMode.balanced => l10n.text('均衡'),
                          Anime4kMode.highQuality => l10n.text('高画质'),
                          Anime4kMode.modeA => 'Mode A',
                          Anime4kMode.modeB => 'Mode B',
                          _ => mode.name,
                        },
                        selected: anime4kPlan?.effectiveMode == mode,
                        onTap: () => onApplyAnime4kMode(mode),
                      ),
                  ],
                ),
              ),
          ],
        ],
        if (audioTracks.isNotEmpty) ...[
          const SizedBox(height: 9),
          _DrawerSectionHeader(l10n.text('音轨')),
          for (final track in audioTracks)
            _DrawerTrackRow(
              label: track.label,
              subtitle: track.language,
              selected: track.selected,
              onTap: () => onSelectAudio(track),
            ),
        ],
      ],
    );
  }
}

class _SubtitleDrawerTab extends StatelessWidget {
  final VoidCallback translate, translateAll;
  final bool translating;
  final AppPreferences preferences;
  const _SubtitleDrawerTab({
    required this.preferences,
    required this.translate,
    required this.translateAll,
    required this.translating,
    required this.subtitleTracks,
    required this.onSelectSubtitle,
    required this.supportsSecondarySubtitle,
    required this.onSelectSecondarySubtitle,
    required this.subtitleScale,
    required this.onSetSubtitleScale,
    required this.supportsSubtitleDelay,
    required this.audioDelayMs,
    required this.onSetAudioDelay,
    required this.subtitleDelayMs,
    required this.onSetSubtitleDelay,
    required this.hasDanmakuControls,
    required this.danmakuVisible,
    required this.onToggleDanmaku,
  });

  final List<_Track> subtitleTracks;
  final ValueChanged<_Track?> onSelectSubtitle;
  final bool supportsSecondarySubtitle;
  final ValueChanged<_Track?> onSelectSecondarySubtitle;
  final double subtitleScale;
  final ValueChanged<double> onSetSubtitleScale;
  final bool supportsSubtitleDelay;
  final int? audioDelayMs;
  final ValueChanged<int> onSetAudioDelay;
  final int subtitleDelayMs;
  final ValueChanged<int> onSetSubtitleDelay;
  final bool hasDanmakuControls;
  final bool danmakuVisible;
  final VoidCallback onToggleDanmaku;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final anySubtitleSelected = subtitleTracks.any((track) => track.selected);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SubtitleStylePreviewCard(
          preferences: preferences,
          onScale: onSetSubtitleScale,
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: translate,
              child: Text(translating ? '关闭 AI 翻译' : 'AI 翻译字幕'),
            ),
            TextButton(onPressed: translateAll, child: const Text('翻译整部字幕')),
          ],
        ),
        _DrawerSectionHeader(l10n.text('字幕字号')),
        _DrawerStepperRow(
          valueLabel: '${(subtitleScale * 100).round()}%',
          onDecrease: () =>
              onSetSubtitleScale((subtitleScale - 0.1).clamp(0.5, 2.5)),
          onIncrease: () =>
              onSetSubtitleScale((subtitleScale + 0.1).clamp(0.5, 2.5)),
          onReset: () => onSetSubtitleScale(1.0),
        ),
        if (audioDelayMs case final delay?) ...[
          _DrawerSectionHeader(l10n.text('音频延迟')),
          _DrawerStepperRow(
            valueLabel: '${delay}ms',
            onDecrease: () => onSetAudioDelay(delay - 50),
            onIncrease: () => onSetAudioDelay(delay + 50),
            onReset: () => onSetAudioDelay(0),
          ),
          BeatCalibration(delay, onSetAudioDelay),
        ],
        if (supportsSubtitleDelay) ...[
          const SizedBox(height: 14),
          _DrawerSectionHeader(l10n.text('字幕延迟')),
          _DrawerStepperRow(
            valueLabel: '${subtitleDelayMs}ms',
            onDecrease: () => onSetSubtitleDelay(subtitleDelayMs - 500),
            onIncrease: () => onSetSubtitleDelay(subtitleDelayMs + 500),
            onReset: () => onSetSubtitleDelay(0),
          ),
          BeatCalibration(subtitleDelayMs, onSetSubtitleDelay, subtitle: true),
        ],
        if (hasDanmakuControls) ...[
          const SizedBox(height: 14),
          _DrawerToggleRow(
            label: l10n.text('弹幕'),
            value: danmakuVisible,
            onTap: onToggleDanmaku,
          ),
        ],
        const SizedBox(height: 9),
        _DrawerSectionHeader(l10n.text('主字幕')),
        _DrawerTrackRow(
          label: l10n.text('关闭'),
          selected: !anySubtitleSelected,
          onTap: () => onSelectSubtitle(null),
        ),
        for (final track in subtitleTracks)
          _DrawerTrackRow(
            label: track.label,
            subtitle: track.language,
            selected: track.selected,
            onTap: () => onSelectSubtitle(track),
          ),
        if (supportsSecondarySubtitle && subtitleTracks.isNotEmpty) ...[
          const SizedBox(height: 9),
          _DrawerSectionHeader(l10n.text('副字幕')),
          _DrawerTrackRow(
            label: l10n.text('关闭'),
            selected: !subtitleTracks.any((t) => t.secondarySelected),
            onTap: () => onSelectSecondarySubtitle(null),
          ),
          for (final track in subtitleTracks)
            _DrawerTrackRow(
              label: track.label,
              subtitle: track.language,
              selected: track.secondarySelected,
              onTap: () => onSelectSecondarySubtitle(track),
            ),
        ],
      ],
    );
  }
}

class _DanmakuDrawerTab extends StatelessWidget {
  const _DanmakuDrawerTab({
    required this.danmakuVisible,
    required this.danmakuStatus,
    required this.danmakuTracks,
    required this.hasDanmuApiEndpoints,
    required this.canRematchDanmaku,
    required this.canLoadEmbyDanmaku,
    required this.onToggleDanmaku,
    required this.onManualSearchDanmaku,
    required this.onRematchDanmaku,
    required this.onLoadEmbyDanmaku,
    required this.onImportDanmaku,
    required this.onToggleDanmakuTrack,
    required this.onSetDanmakuTrackOffset,
    required this.onRemoveDanmakuTrack,
    required this.onEditDanmakuFilterRules,
    required this.onOpenDanmakuApiSettings,
  });

  final bool danmakuVisible;
  final String? danmakuStatus;
  final List<DanmakuTrack> danmakuTracks;
  final bool hasDanmuApiEndpoints;
  final bool canRematchDanmaku;
  final bool canLoadEmbyDanmaku;
  final VoidCallback onToggleDanmaku;
  final Future<void> Function() onManualSearchDanmaku;
  final Future<void> Function() onRematchDanmaku;
  final Future<void> Function() onLoadEmbyDanmaku;
  final Future<void> Function() onImportDanmaku;
  final ValueChanged<String> onToggleDanmakuTrack;
  final Future<void> Function(DanmakuTrack) onSetDanmakuTrackOffset;
  final Future<void> Function(String) onRemoveDanmakuTrack;
  final Future<void> Function() onEditDanmakuFilterRules;
  final Future<void> Function() onOpenDanmakuApiSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _DrawerToggleRow(
          label: l10n.text('启用弹幕'),
          value: danmakuVisible,
          onTap: onToggleDanmaku,
        ),
        if (danmakuStatus != null && danmakuStatus!.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            danmakuStatus!,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
        const SizedBox(height: 9),
        _DrawerSectionHeader(l10n.text('弹幕操作')),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (hasDanmuApiEndpoints)
              _DrawerChoicePill(
                key: const ValueKey('windows-danmaku-manual-search'),
                label: l10n.text('关键词搜索'),
                selected: false,
                onTap: () => unawaited(onManualSearchDanmaku()),
              ),
            if (canRematchDanmaku)
              _DrawerChoicePill(
                label: l10n.text('重新匹配'),
                selected: false,
                onTap: () => unawaited(onRematchDanmaku()),
              ),
            if (canLoadEmbyDanmaku)
              _DrawerChoicePill(
                label: l10n.text('服务器弹幕'),
                selected: false,
                onTap: () => unawaited(onLoadEmbyDanmaku()),
              ),
            _DrawerChoicePill(
              key: const ValueKey('windows-danmaku-import-xml'),
              label: l10n.text('导入本地 XML'),
              selected: false,
              onTap: () => unawaited(onImportDanmaku()),
            ),
            _DrawerChoicePill(
              label: l10n.text('屏蔽规则'),
              selected: false,
              onTap: () => unawaited(onEditDanmakuFilterRules()),
            ),
            _DrawerChoicePill(
              label: l10n.text('弹幕 API'),
              selected: false,
              onTap: () => unawaited(onOpenDanmakuApiSettings()),
            ),
          ],
        ),
        if (danmakuTracks.isNotEmpty) ...[
          const SizedBox(height: 9),
          _DrawerSectionHeader(l10n.text('已载入轨道')),
          for (final track in danmakuTracks)
            Row(
              children: [
                Expanded(
                  child: _DrawerTrackRow(
                    label: track.label,
                    subtitle: '${track.commentCount}',
                    selected: track.enabled,
                    onTap: () => onToggleDanmakuTrack(track.id),
                  ),
                ),
                IconButton(
                  tooltip: l10n.text('校准时间'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => unawaited(onSetDanmakuTrackOffset(track)),
                  icon: const Icon(
                    Icons.av_timer_outlined,
                    size: 16,
                    color: Colors.white70,
                  ),
                ),
                if (track.removable)
                  IconButton(
                    tooltip: l10n.text('移除'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(onRemoveDanmakuTrack(track.id)),
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: Colors.white70,
                    ),
                  ),
              ],
            ),
        ],
      ],
    );
  }
}

class _QueueDrawerTab extends StatelessWidget {
  const _QueueDrawerTab({
    required this.queue,
    required this.queueIndex,
    required this.onSelectQueueIndex,
  });

  final List<MediaItem> queue;
  final int queueIndex;
  final ValueChanged<int> onSelectQueueIndex;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: PageStorageKey('windows-queue-${queue.first.id}'),
      padding: const EdgeInsets.all(10),
      itemCount: queue.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final item = queue[index];
        final active = index == queueIndex;
        final scheme = Theme.of(context).colorScheme;
        return Material(
          color: active ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelectQueueIndex(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${item.indexNumber ?? index + 1}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active
                            ? scheme.onPrimaryContainer
                            : Colors.white54,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: active
                            ? scheme.onPrimaryContainer
                            : Colors.white70,
                      ),
                    ),
                  ),
                  if (active)
                    Icon(
                      Icons.equalizer_rounded,
                      size: 16,
                      color: scheme.onPrimaryContainer,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
