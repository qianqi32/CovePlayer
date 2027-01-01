part of 'player_page.dart';

extension _GestureFeedback on _PlayerPageState {
  Widget _gestureFeedback(BuildContext context) {
    final gesture = _verticalGesture;
    final level = _systemLevel;
    final seek = _seekGestureLabel;
    final seconds = _seekBurstSeconds;
    final thumbnail =
        _showControls &&
        _seekSliderStart != null &&
        _seekThumbnail != null &&
        widget.preferences.playerUiPreferences.showSeekThumbnail;
    Widget? hint;
    if (gesture != null && level != null) {
      final brightness = gesture == _VerticalGesture.brightness;
      final percent = (level * 100).round();
      final icon = brightness
          ? switch (percent) {
              < 34 => Icons.brightness_low_rounded,
              < 67 => Icons.brightness_medium_rounded,
              _ => Icons.brightness_high_rounded,
            }
          : switch (percent) {
              0 => Icons.volume_off_rounded,
              < 50 => Icons.volume_down_rounded,
              _ => Icons.volume_up_rounded,
            };
      hint = Align(
        key: ValueKey(gesture),
        child: _GesturePill(
          icon: icon,
          text: '$percent%',
          semanticLabel:
              '${context.l10n.text(brightness ? "亮度" : "音量")} $percent%',
        ),
      );
    } else if (_showLongPressSpeedHint ||
        (_seekPreview != null &&
            seek != null &&
            (_cancelHorizontalSeek || !thumbnail))) {
      final speed = _showLongPressSpeedHint;
      final cancel = !speed && _cancelHorizontalSeek;
      final total = _duration > Duration.zero ? ' / ${_clock(_duration)}' : '';
      hint = Align(
        key: ValueKey(speed ? 'speed' : 'seek'),
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(
            top:
                (_showControls ? 78.0 : 32.0) +
                (_isWindows && !_windowsFullscreen ? 28 : 0),
          ),
          child: _GesturePill(
            icon: speed
                ? (_longPressSpeedValue < 1
                      ? Icons.slow_motion_video_rounded
                      : Icons.fast_forward_rounded)
                : null,
            text: speed
                ? _speedLabel(_longPressSpeedValue).replaceAll('x', '×')
                : cancel
                ? context.l10n.text('松手取消跳转')
                : '$seek$total',
            warning: cancel,
          ),
        ),
      );
    } else if (seconds != 0) {
      final forward = seconds > 0;
      hint = Align(
        key: ValueKey(forward),
        alignment: Alignment(forward ? .82 : -.82, -.22),
        child: _GesturePill(
          icon: forward
              ? Icons.fast_forward_rounded
              : Icons.fast_rewind_rounded,
          text: '${forward ? "+" : ""}${seconds}s',
        ),
      );
    }
    return Positioned.fill(
      child: IgnorePointer(
        child: SafeArea(
          minimum: const EdgeInsets.symmetric(horizontal: 12),
          child: AnimatedSwitcher(
            duration: CoveMotion.spatial(context)
                ? const Duration(milliseconds: 150)
                : Duration.zero,
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeInOut,
            child: hint,
          ),
        ),
      ),
    );
  }
}

class _GesturePill extends StatelessWidget {
  const _GesturePill({
    required this.text,
    this.icon,
    this.semanticLabel,
    this.warning = false,
  });
  final String text;
  final IconData? icon;
  final String? semanticLabel;
  final bool warning;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: Color(0x99000000),
      shape: StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                semanticsLabel: semanticLabel,
                maxLines: 1,
                style: TextStyle(
                  color: warning ? Colors.amber : Colors.white,
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
