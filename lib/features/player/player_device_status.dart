import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_motion.dart';
import '../../player/platform_channel_contract.dart';

class PlayerDeviceStatus {
  const PlayerDeviceStatus({
    this.batteryPercent,
    this.isCharging = false,
    this.receiveBytesPerSecond,
    this.availableMemoryBytes,
    this.networkType = PlayerNetworkType.other,
  });

  final int? batteryPercent;
  final bool isCharging;
  final int? receiveBytesPerSecond;
  final int? availableMemoryBytes;
  final PlayerNetworkType networkType;

  static String speedLabel(int value) {
    if (value >= 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (value >= 1024) return '${(value / 1024).toStringAsFixed(0)} KB/s';
    return '$value B/s';
  }

  factory PlayerDeviceStatus.fromMap(Map<Object?, Object?> value) =>
      PlayerDeviceStatus(
        batteryPercent: (value['batteryPercent'] as num?)?.toInt(),
        isCharging: value['isCharging'] as bool? ?? false,
        receiveBytesPerSecond: (value['receiveBytesPerSecond'] as num?)
            ?.toInt(),
        availableMemoryBytes: (value['availableMemoryBytes'] as num?)?.toInt(),
        networkType: PlayerNetworkType.fromWireValue(
          value['networkType'] as String?,
        ),
      );
}

enum PlayerNetworkType {
  wifi,
  cellular,
  other;

  static PlayerNetworkType fromWireValue(String? value) => switch (value) {
    'wifi' => wifi,
    'cellular' => cellular,
    _ => other,
  };
}

class PlayerDeviceStatusReader {
  PlayerDeviceStatusReader._();

  static const _channel = MethodChannel(
    CovePlatformChannels.playerDeviceStatus,
  );

  static Future<PlayerDeviceStatus> read() async {
    try {
      final value = await _channel.invokeMethod<Map<Object?, Object?>>('read');
      return value == null
          ? const PlayerDeviceStatus()
          : PlayerDeviceStatus.fromMap(value);
    } on MissingPluginException {
      return const PlayerDeviceStatus();
    } on PlatformException {
      return const PlayerDeviceStatus();
    }
  }
}

class PlayerBufferingIndicator extends StatefulWidget {
  const PlayerBufferingIndicator({
    super.key,
    required this.status,
    this.isStartup = false,
  });
  final PlayerDeviceStatus status;
  final bool isStartup;

  @override
  State<PlayerBufferingIndicator> createState() => _BufferingState();
}

class _BufferingState extends State<PlayerBufferingIndicator>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this);

  void _sync() {
    _clock.stop();
    if (!CoveMotion.spatial(context)) {
      _clock.value = .24;
      return;
    }
    // 按帧时钟对齐相位，协商页交接给解码页时光束不重新起跳。
    final ms = widget.isStartup ? 3200 : 1250;
    _clock.value =
        (WidgetsBinding.instance.currentFrameTimeStamp.inMilliseconds % ms) /
        ms;
    _clock.repeat(period: Duration(milliseconds: ms));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PlayerBufferingIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isStartup != widget.isStartup) _sync();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              size: widget.isStartup
                  ? const Size(120, 72)
                  : const Size.square(34),
              painter: _Projection(_clock, widget.isStartup),
            ),
          ),
          if (widget.status.receiveBytesPerSecond case final speed?)
            Positioned(
              top: widget.isStartup ? 78 : 44,
              child: Text(
                PlayerDeviceStatus.speedLabel(speed),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                  shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Projection extends CustomPainter {
  _Projection(this.clock, this.startup) : super(repaint: clock);
  final Animation<double> clock;
  final bool startup;
  final _paint = Paint()..strokeCap = StrokeCap.round;
  static const _lens = Offset(14, 36);
  static const _bounds = Rect.fromLTWH(48, 23, 38, 24);
  static final _halo = const RadialGradient(
    colors: [Color(0x4d679dd7), Color(0x00679dd7)],
  ).createShader(const Rect.fromLTWH(0, 0, 120, 72));
  static final _glow = const RadialGradient(
    colors: [Color(0xffffffff), Color(0x708ddaff), Color(0x008ddaff)],
  ).createShader(Rect.fromCircle(center: _lens, radius: 6));
  static final _beam =
      const LinearGradient(
        colors: [Color(0xe6ffffff), Color(0x66bce6ff), Color(0x1a9ed6ff)],
      ).createShader(
        Rect.fromLTRB(_lens.dx, _bounds.top, _bounds.left, _bounds.bottom),
      );
  static final _ring = const SweepGradient(
    colors: [Color(0x16acd4ff), Color(0xfff5fbff)],
  ).createShader(const Rect.fromLTWH(0, 0, 34, 34));
  static final _screen = RRect.fromRectAndRadius(
    _bounds,
    const Radius.circular(4),
  );
  static final _cone = Path()
    ..moveTo(_lens.dx, _lens.dy)
    ..lineTo(_bounds.left, _bounds.top)
    ..lineTo(_bounds.left, _bounds.bottom)
    ..close();

  @override
  void paint(Canvas c, Size s) {
    final t = clock.value;
    final center = _bounds.center;
    if (!startup) {
      c.save();
      c.translate(17, 17);
      c.rotate(2 * math.pi * t);
      c.translate(-17, -17);
      c.drawArc(
        const Rect.fromLTWH(2, 2, 30, 30),
        0,
        math.pi * 1.98,
        false,
        _paint
          ..shader = _ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      c.restore();
      return;
    }
    final light = .78 - .21 * math.cos(2 * math.pi * t);
    c.drawRect(
      Offset.zero & s,
      _paint
        ..style = PaintingStyle.fill
        ..color = Colors.white.withValues(alpha: light)
        ..shader = _halo,
    );
    c.drawPath(_cone, _paint..shader = _beam);
    c.drawCircle(_lens, 6, _paint..shader = _glow);
    _paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = .6;
    for (var i = 0; i < 3; i++) {
      final phase = (t + i / 3) % 1;
      c.drawCircle(
        center,
        20 + 15 * phase,
        _paint
          ..color = const Color(0xffbde2ff)
              .withValues(alpha: .17 * math.sin(phase * math.pi)),
      );
    }
    c.drawRRect(
      _screen,
      _paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xffbde5ff).withValues(alpha: .22 * light),
    );
    c.drawRRect(
      _screen,
      _paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..color = Colors.white.withValues(alpha: light),
    );
    c.drawLine(
      const Offset(54, 51),
      const Offset(80, 51),
      _paint..color = Colors.white38,
    );
  }

  @override
  bool shouldRepaint(_Projection old) =>
      old.startup != startup || old.clock != clock;
}
