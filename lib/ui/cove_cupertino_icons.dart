import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Icons;

/// 四个主导航入口共用轮廓，玻璃和海报可直接透过路径中的空洞。
class CoveDockIcon extends StatelessWidget {
  const CoveDockIcon(
    int this.index, {
    super.key,
    required this.color,
    this.size = 22,
  });

  const CoveDockIcon.search({super.key, required this.color, this.size = 24})
    : index = null;

  final int? index;
  final Color color;
  final double size;

  static Color ink({required bool dark}) =>
      dark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _DockIconPainter(index, color),
  );
}

class _DockIconPainter extends CustomPainter {
  const _DockIconPainter(this.index, this.color);
  final int? index;
  final Color color;

  // 只在首次使用时做路径布尔运算，避免拖动导航胶囊时反复计算。
  static final _shapes = [_clapper(), _calendar(), _server(), _nut()];

  static Path _box(
    double left,
    double top,
    double right,
    double bottom,
    double radius,
  ) => Path()
    ..addRRect(
      RRect.fromLTRBR(left, top, right, bottom, Radius.circular(radius)),
    );

  static Path _clapper() {
    final body = _box(3, 4, 21, 20, 3.4);
    final cuts = Path()..addRect(const Rect.fromLTRB(3, 8.95, 21, 10.65));
    const slope = Offset(-2, 5.6);
    final normal = Offset(slope.dy, -slope.dx) * (.9 / slope.distance);
    for (final x in [8.8, 14.6]) {
      final start = Offset(x, 4);
      final end = start + slope;
      cuts
        ..addPolygon([
          start + normal,
          end + normal,
          end - normal,
          start - normal,
        ], true)
        ..addOval(Rect.fromCircle(center: start, radius: .9))
        ..addOval(Rect.fromCircle(center: end, radius: .9));
    }
    return Path.combine(PathOperation.difference, body, cuts);
  }

  static Path _calendar() {
    final body = _box(3.3, 5, 20.7, 20.6, 3.5)
      ..addPath(_box(7, 2, 9, 7, 1), Offset.zero)
      ..addPath(_box(15, 2, 17, 7, 1), Offset.zero);
    final cuts = Path()
      ..addRect(const Rect.fromLTRB(3.3, 8.6, 20.7, 10.2))
      ..moveTo(10.2, 12)
      ..lineTo(14.8, 14.7)
      ..lineTo(10.2, 17.4)
      ..close();
    return Path.combine(PathOperation.difference, body, cuts);
  }

  static Path _server() {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final y in [7.5, 16.5]) {
      path
        ..addPath(_box(3.2, y - 3.5, 20.8, y + 3.5, 3.5), Offset.zero)
        ..addPath(_box(6.5, y - .9, 12.3, y + .9, .9), Offset.zero)
        ..addOval(Rect.fromCircle(center: Offset(16.4, y), radius: 1.25));
    }
    return path;
  }

  static Path _nut() => Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(10.3, 3.4)
    ..cubicTo(11.3, 2.8, 12.7, 2.8, 13.7, 3.4)
    ..lineTo(18.9, 6.4)
    ..cubicTo(19.9, 7, 20.6, 8.1, 20.6, 9.3)
    ..lineTo(20.6, 14.7)
    ..cubicTo(20.6, 15.9, 19.9, 17, 18.9, 17.6)
    ..lineTo(13.7, 20.6)
    ..cubicTo(12.7, 21.2, 11.3, 21.2, 10.3, 20.6)
    ..lineTo(5.1, 17.6)
    ..cubicTo(4.1, 17, 3.4, 15.9, 3.4, 14.7)
    ..lineTo(3.4, 9.3)
    ..cubicTo(3.4, 8.1, 4.1, 7, 5.1, 6.4)
    ..close()
    ..addOval(Rect.fromCircle(center: const Offset(12, 12), radius: 3.3));

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas.save();
    canvas.translate(
      (size.width - size.shortestSide) / 2,
      (size.height - size.shortestSide) / 2,
    );
    canvas.scale(scale);
    final paint = Paint()..color = color;
    final destination = index;
    if (destination == null) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.45
        ..strokeCap = StrokeCap.round;
      canvas.drawCircle(const Offset(10.8, 10.8), 6.6, paint);
      paint.strokeWidth = 2.7;
      canvas.drawLine(
        const Offset(15.8, 15.8),
        const Offset(20.2, 20.2),
        paint,
      );
    } else {
      canvas.drawPath(_shapes[destination], paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DockIconPainter oldDelegate) =>
      index != oldDelegate.index || color != oldDelegate.color;
}

/// 共享入口传入的 Material 图标只在 Cupertino 渲染层转换。
abstract final class CoveCupertinoIcons {
  static const destinations = ['媒体', '观看', '资源', '设置'];

  static IconData resolve(IconData icon) => switch (icon) {
    Icons.arrow_back_rounded || Icons.arrow_back => CupertinoIcons.back,
    Icons.chevron_right_rounded => CupertinoIcons.chevron_forward,
    Icons.close_rounded || Icons.close => CupertinoIcons.xmark,
    Icons.check_rounded || Icons.check => CupertinoIcons.check_mark,
    Icons.search_rounded ||
    Icons.manage_search_outlined => CupertinoIcons.search,
    Icons.refresh_rounded ||
    Icons.sync_alt_outlined => CupertinoIcons.arrow_2_circlepath,
    Icons.more_vert_rounded ||
    Icons.more_horiz_rounded => CupertinoIcons.ellipsis,
    Icons.add_rounded || Icons.add => CupertinoIcons.add,
    Icons.delete_outline_rounded ||
    Icons.delete_outline => CupertinoIcons.delete,
    Icons.tune_rounded ||
    Icons.video_settings_outlined => CupertinoIcons.slider_horizontal_3,
    Icons.settings_outlined || Icons.settings_rounded => CupertinoIcons.gear,
    Icons.palette_outlined => CupertinoIcons.paintbrush,
    Icons.format_size_outlined => CupertinoIcons.textformat_size,
    Icons.language_outlined => CupertinoIcons.globe,
    Icons.photo_library_outlined ||
    Icons.wallpaper_outlined => CupertinoIcons.photo_on_rectangle,
    Icons.photo_size_select_large_outlined => CupertinoIcons.photo,
    Icons.backup_outlined => CupertinoIcons.cloud_upload,
    Icons.download_rounded ||
    Icons.download_outlined => CupertinoIcons.arrow_down_circle,
    Icons.density_medium_outlined ||
    Icons.format_list_bulleted_rounded => CupertinoIcons.list_bullet,
    Icons.grid_view_rounded => CupertinoIcons.square_grid_2x2,
    Icons.view_carousel_outlined ||
    Icons.view_stream_outlined => CupertinoIcons.rectangle_stack,
    Icons.auto_awesome_motion_outlined ||
    Icons.animation_outlined => CupertinoIcons.square_stack_3d_up,
    Icons.star_outline_rounded => CupertinoIcons.star,
    Icons.favorite_border_rounded ||
    Icons.favorite_border => CupertinoIcons.heart,
    Icons.favorite_rounded || Icons.favorite => CupertinoIcons.heart_fill,
    Icons.live_tv_outlined => CupertinoIcons.tv,
    Icons.history_rounded => CupertinoIcons.clock,
    Icons.filter_alt_outlined => CupertinoIcons.line_horizontal_3_decrease,
    Icons.dns_outlined || Icons.storage_outlined => CupertinoIcons.archivebox,
    Icons.event_repeat_outlined => CupertinoIcons.calendar,
    Icons.comment_outlined => CupertinoIcons.text_bubble,
    Icons.info_outline => CupertinoIcons.info_circle,
    Icons.play_circle_outline => CupertinoIcons.play_circle,
    Icons.play_arrow_rounded || Icons.play_arrow => CupertinoIcons.play_fill,
    Icons.pause_rounded || Icons.pause => CupertinoIcons.pause_fill,
    Icons.skip_next_outlined ||
    Icons.skip_next_rounded => CupertinoIcons.forward_end_fill,
    Icons.skip_previous_outlined ||
    Icons.skip_previous_rounded => CupertinoIcons.backward_end_fill,
    Icons.speed_outlined || Icons.speed_rounded => CupertinoIcons.speedometer,
    Icons.repeat_outlined => CupertinoIcons.repeat,
    Icons.lock_open_rounded => CupertinoIcons.lock_open,
    Icons.lock_rounded => CupertinoIcons.lock,
    Icons.aspect_ratio_outlined ||
    Icons.open_in_full_rounded => CupertinoIcons.arrow_up_left_arrow_down_right,
    Icons.picture_in_picture_alt_outlined =>
      CupertinoIcons.rectangle_on_rectangle,
    Icons.photo_camera_outlined => CupertinoIcons.camera,
    Icons.bolt_outlined => CupertinoIcons.bolt,
    Icons.push_pin_outlined => CupertinoIcons.pin,
    Icons.push_pin_rounded => CupertinoIcons.pin_fill,
    Icons.video_file_outlined || Icons.movie_outlined => CupertinoIcons.film,
    _ => icon,
  };
}
