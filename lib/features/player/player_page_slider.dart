part of 'player_page.dart';

class _PlayerTouchSlider extends StatefulWidget {
  const _PlayerTouchSlider({
    required this.position,
    required this.maximum,
    required this.bufferedPosition,
    required this.speed,
    required this.animate,
    required this.duration,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  final double position;
  final double maximum;
  final double bufferedPosition;
  final double speed;
  final bool animate;
  final Duration duration;
  final VoidCallback? onSeekStart;
  final ValueChanged<double>? onSeekChanged;
  final ValueChanged<double>? onSeekEnd;

  @override
  State<_PlayerTouchSlider> createState() => _PlayerTouchSliderState();
}

class _PlayerTouchSliderState extends State<_PlayerTouchSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Tween<double> _positionTween;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _positionTween = Tween(begin: widget.position, end: widget.position);
  }

  @override
  void didUpdateWidget(covariant _PlayerTouchSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    final delta = widget.position - oldWidget.position;
    final smooth =
        widget.animate &&
        oldWidget.animate &&
        widget.maximum == oldWidget.maximum &&
        widget.speed > 0 &&
        delta > 0 &&
        delta <= 1500 * math.max(1, widget.speed);
    if (delta == 0 && widget.animate && widget.maximum == oldWidget.maximum) {
      return;
    }
    final current = _positionTween.evaluate(_controller);
    _controller.stop();
    _positionTween = Tween(
      begin: smooth ? current : widget.position,
      end: widget.position,
    );
    if (smooth) {
      // 播放器上报频率不同，按位置变化和倍速估算此次推进的时间。
      _controller.duration = Duration(
        milliseconds: (delta / widget.speed).round().clamp(
          16,
          widget.duration.inMilliseconds,
        ),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Slider(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        value: _positionTween
            .evaluate(_controller)
            .clamp(0.0, widget.maximum)
            .toDouble(),
        max: widget.maximum,
        secondaryTrackValue: widget.bufferedPosition,
        onChangeStart: widget.onSeekStart == null
            ? null
            : (_) => widget.onSeekStart!(),
        onChanged: widget.onSeekChanged,
        onChangeEnd: widget.onSeekEnd,
      ),
    );
  }
}

class _PlayerTouchTimelineTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  const _PlayerTouchTimelineTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (track.isEmpty) return;

    final canvas = context.canvas;
    final isLtr = textDirection == TextDirection.ltr;
    final paint = Paint();
    void drawTrack(Rect rect, Color color) {
      if (rect.isEmpty) return;
      canvas.drawRSuperellipse(
        CoveRadius.full.toRSuperellipse(rect),
        paint..color = color,
      );
    }

    Rect progressRect(double end) => Rect.fromLTRB(
      isLtr ? track.left : end,
      track.top,
      isLtr ? end : track.right,
      track.bottom,
    );

    drawTrack(
      track,
      Color.lerp(
        sliderTheme.disabledInactiveTrackColor,
        sliderTheme.inactiveTrackColor,
        enableAnimation.value,
      )!,
    );
    if (secondaryOffset != null &&
        (isLtr
            ? secondaryOffset.dx > thumbCenter.dx
            : secondaryOffset.dx < thumbCenter.dx)) {
      drawTrack(
        progressRect(secondaryOffset.dx),
        Color.lerp(
          sliderTheme.disabledSecondaryActiveTrackColor,
          sliderTheme.secondaryActiveTrackColor,
          enableAnimation.value,
        )!,
      );
    }
    drawTrack(
      progressRect(thumbCenter.dx),
      Color.lerp(
        sliderTheme.disabledActiveTrackColor,
        sliderTheme.activeTrackColor,
        enableAnimation.value,
      )!,
    );
  }
}

class _DanmakuHeatmapPainter extends CustomPainter {
  const _DanmakuHeatmapPainter({
    required this.values,
    required this.style,
    required this.trackHeight,
  });

  final List<double> values;
  final DanmakuHeatmapStyle style;
  final double trackHeight;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    final baseline = (size.height - trackHeight) / 2;
    final chartHeight = math.min(12.0, baseline);
    if (style == DanmakuHeatmapStyle.bars) {
      final width = size.width / values.length;
      final paint = Paint()..color = Colors.white.withValues(alpha: .22);
      for (var index = 0; index < values.length; index++) {
        final height = values[index].clamp(0, 1) * chartHeight;
        canvas.drawRect(
          Rect.fromLTWH(index * width, baseline - height, width * .85, height),
          paint,
        );
      }
      return;
    }
    final firstY = baseline - values.first.clamp(0, 1) * chartHeight;
    final path = Path()
      ..moveTo(0, style == DanmakuHeatmapStyle.area ? baseline : firstY);
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final y = baseline - values[index].clamp(0, 1) * chartHeight;
      if (style == DanmakuHeatmapStyle.line && index > 0) {
        final previousX = size.width * (index - 1) / (values.length - 1);
        final previousY =
            baseline - values[index - 1].clamp(0, 1) * chartHeight;
        final controlOffset = (x - previousX) / 3;
        path.cubicTo(
          previousX + controlOffset,
          previousY,
          x - controlOffset,
          y,
          x,
          y,
        );
      } else {
        path.lineTo(x, y);
      }
    }
    if (style == DanmakuHeatmapStyle.area) {
      path
        ..lineTo(size.width, baseline)
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(
          alpha: style == DanmakuHeatmapStyle.area ? .16 : .5,
        )
        ..style = style == DanmakuHeatmapStyle.area
            ? PaintingStyle.fill
            : PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _DanmakuHeatmapPainter oldDelegate) =>
      !identical(values, oldDelegate.values) ||
      style != oldDelegate.style ||
      trackHeight != oldDelegate.trackHeight;
}
