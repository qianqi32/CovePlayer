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
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 64, 16, 108),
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
                            mediaPath: mediaPath,
                            currentSnapshot:
                                currentInspectorSnapshot ??
                                () => inspectorSnapshot,
                            currentSpeed: () => speed,
                            clock: clock,
                            statisticsVisible:
                                currentPlaybackStatisticsVisible ??
                                () => playbackStatisticsVisible,
                            onToggleStatisticsOverlay:
                                onTogglePlaybackStatistics,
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PlayerOverlayIconButton(
          tooltip: volume == 0 ? '取消静音' : '静音',
          icon: volume == 0 ? Icons.volume_off : Icons.volume_up,
          onPressed: mute,
        ),
        SizedBox(
          width: 98,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
            ),
            child: Slider(
              value: volume.clamp(0.0, 100.0),
              max: 100,
              activeColor: Colors.white,
              inactiveColor: Colors.white30,
              onChanged: onSet,
              semanticFormatterCallback: (v) => '音量 ${v.round()}%',
            ),
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            '${volume.round()}%',
            style: const TextStyle(color: Colors.white, fontSize: 12),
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
