import 'package:flutter/material.dart';

enum CovePlayerGlyph {
  back,
  play,
  pause,
  previous,
  next,
  pip,
  danmaku,
  rotate,
  audio,
  subtitles,
  queue,
  locked,
  unlocked,
  aspect,
  camera,
  more,
  rewind,
  forward,
  sources,
  engine,
  info,
  timer,
}

class CovePlayerIcon extends StatelessWidget {
  const CovePlayerIcon(
    this.glyph, {
    super.key,
    this.size,
    this.color,
    this.enabled = true,
  });
  final CovePlayerGlyph glyph;
  final double? size;
  final Color? color;
  final bool enabled;
  static const shadows = [Shadow(color: Colors.black87, blurRadius: 6)];

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final icon = CustomPaint(
      size: Size.square(size ?? theme.size ?? 24),
      painter: _PlayerIconPainter(
        glyph,
        color ?? theme.color ?? Colors.white,
        enabled,
      ),
    );
    return enabled ? icon : Opacity(opacity: .55, child: icon);
  }
}

class CovePlayerSpeed extends StatelessWidget {
  const CovePlayerSpeed(this.speed, {super.key, this.color});
  final double speed;
  final Color? color;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      '${speed == speed.roundToDouble() ? speed.toStringAsFixed(1) : speed}x',
      style: TextStyle(
        color: color ?? IconTheme.of(context).color,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
        shadows: CovePlayerIcon.shadows,
      ),
    ),
  );
}

class _PlayerIconPainter extends CustomPainter {
  const _PlayerIconPainter(this.glyph, this.color, this.enabled);
  final CovePlayerGlyph glyph;
  final Color color;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final stroke = Path();
    final fill = Path();
    var width = 2.0;
    String? label;
    final arcs = Path();
    RRect box(
      double left,
      double top,
      double right,
      double bottom,
      double radius,
    ) => RRect.fromLTRBR(left, top, right, bottom, Radius.circular(radius));
    void line(double x, double y, double endX, double endY) {
      stroke
        ..moveTo(x, y)
        ..lineTo(endX, endY);
    }

    void dot(double x, double y, double radius) =>
        fill.addOval(Rect.fromCircle(center: Offset(x, y), radius: radius));
    if (glyph == CovePlayerGlyph.previous || glyph == CovePlayerGlyph.rewind) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    switch (glyph) {
      case CovePlayerGlyph.back:
        width = 2.1;
        line(19, 12, 6, 12);
        stroke
          ..moveTo(11, 7)
          ..lineTo(6, 12)
          ..lineTo(11, 17);
      case CovePlayerGlyph.play:
        fill
          ..moveTo(8.2, 5.7)
          ..cubicTo(7, 5, 5.6, 5.8, 5.6, 7.2)
          ..lineTo(5.6, 16.8)
          ..cubicTo(5.6, 18.2, 7, 19, 8.2, 18.3)
          ..lineTo(17.5, 13.5)
          ..cubicTo(18.7, 12.9, 18.7, 11.1, 17.5, 10.5)
          ..close();
      case CovePlayerGlyph.pause:
        fill
          ..addRRect(box(6.2, 5, 10.6, 19, 2))
          ..addRRect(box(13.4, 5, 17.8, 19, 2));
      case CovePlayerGlyph.previous:
      case CovePlayerGlyph.next:
        fill
          ..addRRect(box(16.4, 5.5, 19, 18.5, 1.3))
          ..moveTo(7.5, 5.9)
          ..cubicTo(6.3, 5.1, 5, 5.8, 5, 7.2)
          ..lineTo(5, 16.8)
          ..cubicTo(5, 18.2, 6.3, 18.9, 7.5, 18.1)
          ..lineTo(15, 13.4)
          ..cubicTo(16.1, 12.7, 16.1, 11.3, 15, 10.6)
          ..close();
      case CovePlayerGlyph.pip:
        stroke.addRRect(box(3.5, 5, 20.5, 19, 2.8));
        fill.addRRect(box(11.2, 11, 17.4, 15.8, 1.4));
      case CovePlayerGlyph.danmaku:
        width = 1.9;
        stroke.addRRect(box(3.5, 4.8, 20.5, 19.2, 3.6));
        label = '弹';
        if (!enabled) line(5, 19, 19, 5);
      case CovePlayerGlyph.rotate:
        stroke.addRRect(box(5, 7.5, 19, 16.5, 2.4));
        arcs
          ..moveTo(16.5, 4.2)
          ..quadraticBezierTo(20.5, 4.5, 20.5, 8.8)
          ..moveTo(7.5, 19.8)
          ..quadraticBezierTo(3.5, 19.5, 3.5, 15.2);
      case CovePlayerGlyph.audio:
        line(4.5, 10, 4.5, 14);
        line(8.2, 6.8, 8.2, 17.2);
        line(12, 4.5, 12, 19.5);
        line(15.8, 7.6, 15.8, 16.4);
        line(19.5, 10.2, 19.5, 13.8);
      case CovePlayerGlyph.subtitles:
        width = 1.9;
        stroke.addRRect(box(3, 5, 21, 19, 3.2));
        label = 'CC';
      case CovePlayerGlyph.queue:
        width = 2.1;
        line(4.5, 7, 19.5, 7);
        line(4.5, 12, 19.5, 12);
        line(4.5, 17, 13.5, 17);
        fill
          ..moveTo(16.2, 15)
          ..lineTo(19.6, 17)
          ..lineTo(16.2, 19)
          ..close();
      case CovePlayerGlyph.locked:
      case CovePlayerGlyph.unlocked:
        stroke
          ..addRRect(box(5, 10.5, 19, 20.5, 2.8))
          ..moveTo(8, 10.5)
          ..lineTo(8, 7.5)
          ..cubicTo(8, 2, 16, 2, 16, 7.5);
        if (glyph == CovePlayerGlyph.locked) stroke.lineTo(16, 10.5);
        dot(12, 15.4, 1.4);
      case CovePlayerGlyph.aspect:
        width = 2.1;
        stroke
          ..moveTo(4, 10)
          ..lineTo(4, 5.5)
          ..lineTo(9, 5.5)
          ..moveTo(15, 5.5)
          ..lineTo(20, 5.5)
          ..lineTo(20, 10)
          ..moveTo(20, 14)
          ..lineTo(20, 18.5)
          ..lineTo(15, 18.5)
          ..moveTo(9, 18.5)
          ..lineTo(4, 18.5)
          ..lineTo(4, 14);
      case CovePlayerGlyph.camera:
        stroke
          ..moveTo(7, 7)
          ..lineTo(9, 4.5)
          ..lineTo(15, 4.5)
          ..lineTo(17, 7)
          ..lineTo(18, 7)
          ..quadraticBezierTo(21, 7, 21, 10)
          ..lineTo(21, 16)
          ..quadraticBezierTo(21, 19, 18, 19)
          ..lineTo(6, 19)
          ..quadraticBezierTo(3, 19, 3, 16)
          ..lineTo(3, 10)
          ..quadraticBezierTo(3, 7, 6, 7)
          ..close()
          ..addOval(
            Rect.fromCircle(center: const Offset(12, 12.8), radius: 3.4),
          );
      case CovePlayerGlyph.more:
        for (final x in [6.0, 12.0, 18.0]) {
          dot(x, 12, 1.9);
        }
      case CovePlayerGlyph.rewind:
      case CovePlayerGlyph.forward:
        for (final x in [4.5, 12.5]) {
          stroke
            ..moveTo(x, 5.5)
            ..lineTo(x + 6.5, 12)
            ..lineTo(x, 18.5);
        }
      case CovePlayerGlyph.sources:
        stroke.addRRect(box(3, 5, 21, 17, 3));
        line(9, 20, 15, 20);
      case CovePlayerGlyph.engine:
        stroke
          ..addRRect(box(5, 5, 19, 19, 3))
          ..addRRect(box(9, 9, 15, 15, 1.5));
        for (final x in [9.0, 15.0]) {
          line(x, 3, x, 5);
          line(x, 19, x, 21);
          line(3, x, 5, x);
          line(19, x, 21, x);
        }
      case CovePlayerGlyph.info:
        stroke.addOval(
          Rect.fromCircle(center: const Offset(12, 12), radius: 8.5),
        );
        dot(12, 8, 1.25);
        line(12, 12, 12, 16);
      case CovePlayerGlyph.timer:
        stroke
          ..moveTo(20, 15)
          ..cubicTo(16, 24, 3, 21, 3.5, 12)
          ..quadraticBezierTo(4, 6, 10, 4)
          ..cubicTo(7, 11, 13, 17, 20, 15)
          ..close();
    }
    for (final shadow in [true, false]) {
      final paint = Paint()
        ..color = shadow ? Colors.black87 : color
        ..maskFilter = shadow
            ? const MaskFilter.blur(BlurStyle.normal, 3.5)
            : null;
      canvas.drawPath(fill, paint);
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(stroke, paint);
      if (glyph == CovePlayerGlyph.rotate) {
        canvas.drawPath(arcs, paint..strokeWidth = 1.9);
      }
    }
    if (label != null) {
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: color,
            fontSize: label == '弹' ? 11.5 : 9.5,
            height: 1,
            fontWeight: FontWeight.w900,
            shadows: CovePlayerIcon.shadows,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(12 - text.width / 2, 12 - text.height / 2));
      text.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlayerIconPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.color != color ||
      oldDelegate.enabled != enabled;
}
