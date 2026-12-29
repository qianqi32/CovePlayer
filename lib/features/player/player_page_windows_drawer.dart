part of 'player_page.dart';

class _WindowsPlayerSideDrawer extends StatelessWidget {
  const _WindowsPlayerSideDrawer({
    required this.activeTab,
    required this.translate,
    required this.translateAll,
    required this.translating,
    required this.onSelectTab,
    required this.onClose,
    required this.supportsEngineSwitch,
    required this.decoderChoices,
    required this.currentEngine,
    required this.onSelectEngine,
    required this.speed,
    required this.onSetSpeed,
    required this.resizeMode,
    required this.onSetResizeMode,
    required this.supportsDynamicBlackBarCrop,
    required this.dynamicBlackBarCropEnabled,
    required this.onToggleDynamicBlackBarCrop,
    required this.supportsAnime4k,
    required this.anime4kPlan,
    required this.onApplyAnime4kMode,
    required this.audioTracks,
    required this.onSelectAudio,
    required this.subtitleTracks,
    required this.onSelectSubtitle,
    required this.supportsSecondarySubtitle,
    required this.onSelectSecondarySubtitle,
    required this.subtitleScale,
    required this.onSetSubtitleScale,
    required this.supportsSubtitleDelay,
    required this.subtitleDelayMs,
    required this.onSetSubtitleDelay,
    required this.hasDanmakuControls,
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
    required this.queue,
    required this.queueIndex,
    required this.onSelectQueueIndex,
  });

  final int activeTab;
  final VoidCallback translate, translateAll;
  final bool translating;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onClose;
  final bool supportsEngineSwitch;
  final Widget? decoderChoices;
  final PlayerEnginePreference currentEngine;
  final ValueChanged<PlayerEnginePreference> onSelectEngine;
  final double speed;
  final ValueChanged<double> onSetSpeed;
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
  final List<_Track> subtitleTracks;
  final ValueChanged<_Track?> onSelectSubtitle;
  final bool supportsSecondarySubtitle;
  final ValueChanged<_Track?> onSelectSecondarySubtitle;
  final double subtitleScale;
  final ValueChanged<double> onSetSubtitleScale;
  final bool supportsSubtitleDelay;
  final int subtitleDelayMs;
  final ValueChanged<int> onSetSubtitleDelay;
  final bool hasDanmakuControls;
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
  final List<MediaItem> queue;
  final int queueIndex;
  final ValueChanged<int> onSelectQueueIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasQueue = queue.isNotEmpty;
    final resolvedTab = !hasQueue && activeTab >= 3 ? 0 : activeTab.clamp(0, 3);

    return CoveWindowsGlassSurface(
      key: const ValueKey('windows-player-side-drawer'),
      color: const Color(0xD9111216),
      borderColor: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      blur: 22,
      shadows: const [
        BoxShadow(
          color: Color(0x99000000),
          blurRadius: 32,
          offset: Offset(0, 12),
        ),
      ],
      child: SizedBox(
        width: (MediaQuery.widthOf(context) * .30).clamp(340.0, 440.0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _DrawerTabPill(
                            key: const ValueKey(
                              'windows-drawer-tab-audio-video',
                            ),
                            label: '音画与内核',
                            selected: resolvedTab == 0,
                            onTap: () => onSelectTab(0),
                          ),
                          const SizedBox(width: 6),
                          _DrawerTabPill(
                            key: const ValueKey('windows-drawer-tab-subtitle'),
                            label: '字幕与 AI',
                            selected: resolvedTab == 1,
                            onTap: () => onSelectTab(1),
                          ),
                          const SizedBox(width: 6),
                          _DrawerTabPill(
                            key: const ValueKey('windows-drawer-tab-danmaku'),
                            label: l10n.text('弹幕'),
                            selected: resolvedTab == 2,
                            onTap: () => onSelectTab(2),
                          ),
                          if (hasQueue) ...[
                            const SizedBox(width: 6),
                            _DrawerTabPill(
                              key: const ValueKey('windows-drawer-tab-queue'),
                              label: '${l10n.text('选集')} · ${queue.length}',
                              selected: resolvedTab == 3,
                              onTap: () => onSelectTab(3),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('windows-drawer-close'),
                    tooltip: l10n.text('关闭'),
                    onPressed: onClose,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: Colors.white.withValues(alpha: 0.08),
            ),
            Expanded(
              child: switch (resolvedTab) {
                0 => _AudioVideoDrawerTab(
                  supportsEngineSwitch: supportsEngineSwitch,
                  decoderChoices: decoderChoices,
                  currentEngine: currentEngine,
                  onSelectEngine: onSelectEngine,
                  speed: speed,
                  onSetSpeed: onSetSpeed,
                  resizeMode: resizeMode,
                  onSetResizeMode: onSetResizeMode,
                  supportsDynamicBlackBarCrop: supportsDynamicBlackBarCrop,
                  dynamicBlackBarCropEnabled: dynamicBlackBarCropEnabled,
                  onToggleDynamicBlackBarCrop: onToggleDynamicBlackBarCrop,
                  supportsAnime4k: supportsAnime4k,
                  anime4kPlan: anime4kPlan,
                  onApplyAnime4kMode: onApplyAnime4kMode,
                  audioTracks: audioTracks,
                  onSelectAudio: onSelectAudio,
                ),
                1 => _SubtitleDrawerTab(
                  translate: translate,
                  translateAll: translateAll,
                  translating: translating,
                  subtitleTracks: subtitleTracks,
                  onSelectSubtitle: onSelectSubtitle,
                  supportsSecondarySubtitle: supportsSecondarySubtitle,
                  onSelectSecondarySubtitle: onSelectSecondarySubtitle,
                  subtitleScale: subtitleScale,
                  onSetSubtitleScale: onSetSubtitleScale,
                  supportsSubtitleDelay: supportsSubtitleDelay,
                  subtitleDelayMs: subtitleDelayMs,
                  onSetSubtitleDelay: onSetSubtitleDelay,
                  hasDanmakuControls: hasDanmakuControls,
                  danmakuVisible: danmakuVisible,
                  onToggleDanmaku: onToggleDanmaku,
                ),
                2 => _DanmakuDrawerTab(
                  danmakuVisible: danmakuVisible,
                  danmakuStatus: danmakuStatus,
                  danmakuTracks: danmakuTracks,
                  hasDanmuApiEndpoints: hasDanmuApiEndpoints,
                  canRematchDanmaku: canRematchDanmaku,
                  canLoadEmbyDanmaku: canLoadEmbyDanmaku,
                  onToggleDanmaku: onToggleDanmaku,
                  onManualSearchDanmaku: onManualSearchDanmaku,
                  onRematchDanmaku: onRematchDanmaku,
                  onLoadEmbyDanmaku: onLoadEmbyDanmaku,
                  onImportDanmaku: onImportDanmaku,
                  onToggleDanmakuTrack: onToggleDanmakuTrack,
                  onSetDanmakuTrackOffset: onSetDanmakuTrackOffset,
                  onRemoveDanmakuTrack: onRemoveDanmakuTrack,
                  onEditDanmakuFilterRules: onEditDanmakuFilterRules,
                  onOpenDanmakuApiSettings: onOpenDanmakuApiSettings,
                ),
                _ => _QueueDrawerTab(
                  queue: queue,
                  queueIndex: queueIndex,
                  onSelectQueueIndex: onSelectQueueIndex,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerTabPill extends StatelessWidget {
  const _DrawerTabPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.92)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? const Color(0xFF141414) : Colors.white70,
          ),
        ),
      ),
    ),
  );
}

class _DrawerSectionHeader extends StatelessWidget {
  const _DrawerSectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        color: Colors.white.withValues(alpha: 0.62),
      ),
    ),
  );
}

class _DrawerChoicePill extends StatelessWidget {
  const _DrawerChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.90)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: selected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.10),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected
                ? const Color(0xFF141414)
                : Colors.white.withValues(alpha: 0.88),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ),
  );
}

class _DrawerToggleRow extends StatelessWidget {
  const _DrawerToggleRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final bool value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.06),
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            fluent.ToggleSwitch(checked: value, onChanged: (_) => onTap()),
          ],
        ),
      ),
    ),
  );
}

class _DrawerStepperRow extends StatelessWidget {
  const _DrawerStepperRow({
    required this.valueLabel,
    required this.onDecrease,
    required this.onIncrease,
    required this.onReset,
  });

  final String valueLabel;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _DrawerChoicePill(label: '-', selected: false, onTap: onDecrease),
      Expanded(
        child: Center(
          child: Text(
            valueLabel,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
      _DrawerChoicePill(label: '+', selected: false, onTap: onIncrease),
      const SizedBox(width: 6),
      _DrawerChoicePill(
        label: context.l10n.text('重置'),
        selected: false,
        onTap: onReset,
      ),
    ],
  );
}

class _DrawerTrackRow extends StatelessWidget {
  const _DrawerTrackRow({
    required this.label,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? Colors.white.withValues(alpha: 0.12) : Colors.transparent,
    borderRadius: BorderRadius.circular(7),
    child: InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: selected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? Colors.white : Colors.white70,
                ),
              ),
            ),
            if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                subtitle!,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.50),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
