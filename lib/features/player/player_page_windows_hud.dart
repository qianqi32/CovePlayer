part of 'player_page.dart';

class _DrawerEntrance extends StatelessWidget {
  const _DrawerEntrance({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 1, end: 0),
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOutCubic,
    builder: (_, value, child) =>
        FractionalTranslation(translation: Offset(value, 0), child: child),
    child: child,
  );
}

extension _WindowsHud on _PlayerControlLayer {
  Future<void> _showMediaDrawer(BuildContext context) async {
    onPanelVisibilityChanged(true);
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: '关闭媒体信息',
        barrierColor: Colors.black26,
        transitionDuration: const Duration(milliseconds: 240),
        transitionBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween(begin: const Offset(-1, 0), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
          ),
          child: child,
        ),
        pageBuilder: (ctx, _, _) => Theme(
          data: ThemeData.dark(),
          child: CoveWindowsFluentTheme(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: CoveDesktopGlassPill(
                  key: const ValueKey('windows-player-info-drawer'),
                  onMedia: true,
                  strong: true,
                  radius: 22,
                  child: SizedBox(
                    width: 360,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: CinemaButton(
                              Icons.close,
                              '关闭',
                              () => Navigator.pop(ctx),
                            ),
                          ),
                          _WindowsMediaInfoFlyoutBody(
                            currentSnapshot:
                                currentInspectorSnapshot ??
                                () => inspectorSnapshot,
                            currentSpeed: () => speed,
                            clock: clock,
                            statisticsVisible: () => playbackStatisticsVisible,
                            onToggleStatisticsOverlay:
                                onTogglePlaybackStatistics,
                          ),
                          if (mediaPath case final path?)
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: SelectableText(
                                '封装 · ${path.split('.').last.toUpperCase()}\n文件路径 · $path',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    } finally {
      onPanelVisibilityChanged(false);
    }
  }
}

class _VolumePill extends StatelessWidget {
  const _VolumePill({
    required this.volume,
    required this.onSet,
    required this.mute,
  });
  final double volume;
  final ValueChanged<double> onSet;
  final VoidCallback mute;
  @override
  Widget build(BuildContext context) {
    void update(Offset offset) => onSet((offset.dx / 108 * 100).clamp(0, 100));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CinemaButton(
          volume == 0 ? Icons.volume_off : Icons.volume_up,
          volume == 0 ? '取消静音' : '静音',
          mute,
        ),
        Semantics(
          label: '音量',
          value: '${volume.round()}%',
          increasedValue: '${(volume + 5).clamp(0, 100).round()}%',
          decreasedValue: '${(volume - 5).clamp(0, 100).round()}%',
          onIncrease: () => onSet((volume + 5).clamp(0, 100)),
          onDecrease: () => onSet((volume - 5).clamp(0, 100)),
          child: GestureDetector(
            onTapDown: (d) => update(d.localPosition),
            onHorizontalDragUpdate: (d) => update(d.localPosition),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                width: 108,
                height: 28,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    LinearProgressIndicator(
                      value: (volume / 100).clamp(0, 1),
                      color: Colors.white54,
                      backgroundColor: Colors.white12,
                    ),
                    Center(
                      child: Text(
                        '${volume.round()}%',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                          shadows: [Shadow(color: Colors.black, blurRadius: 5)],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RemainingTime extends StatefulWidget {
  const _RemainingTime({
    required this.total,
    required this.remaining,
    required this.style,
  });
  final String total, remaining;
  final TextStyle style;
  @override
  State<_RemainingTime> createState() => _RemainingTimeState();
}

class _RemainingTimeState extends State<_RemainingTime> {
  bool total = false;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => setState(() => total = !total),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        total ? widget.total : '−${widget.remaining}',
        textAlign: TextAlign.end,
        style: widget.style,
      ),
    ),
  );
}
