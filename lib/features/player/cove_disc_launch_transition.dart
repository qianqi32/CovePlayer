import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/cove_motion.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/domain/media_source.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/cove_poster_image.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../servers/server.dart';
import 'offline_download_manifest.dart';

class CoveDiscLaunchConfig {
  const CoveDiscLaunchConfig({
    this.artworkUrl,
    this.artworkHeaders,
    this.cacheKey,
    this.offlineId,
    this.onBlackoutReady,
    this.onExitStarted,
  });
  final String? artworkUrl;
  final Map<String, String>? artworkHeaders;
  final String? cacheKey;
  final String? offlineId;
  final VoidCallback? onBlackoutReady;
  final VoidCallback? onExitStarted;

  static CoveDiscLaunchConfig? forResource(
    AppPreferences preferences,
    MediaResource resource,
  ) => forVideo(preferences, audio: resource.kind == MediaResourceKind.audio);

  static CoveDiscLaunchConfig? forVideo(
    AppPreferences preferences, {
    required bool audio,
    Server? server,
    MediaItem? item,
    Uri? artwork,
    String? offlineId,
  }) {
    if (audio ||
        item?.isAudio == true ||
        !preferences.playerUiPreferences.discLaunchTransition ||
        preferences.motionPreference == AppMotionPreference.reduced ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations) {
      return null;
    }
    if (offlineId != null) return CoveDiscLaunchConfig(offlineId: offlineId);
    MediaImageRequest? request;
    if (server != null && item != null) {
      request = item.type == 'Episode'
          ? MediaImageRequest.episodeCandidates(
              server,
              item,
              quality: preferences.imageQuality,
            ).firstOrNull
          : MediaImageRequest.bestAvailable(
              server,
              item,
              landscape: item.primaryImageTag?.isNotEmpty != true,
              role: MediaImageRole.poster,
              quality: preferences.imageQuality,
            );
    }
    return CoveDiscLaunchConfig(
      artworkUrl: (request?.uri ?? artwork)?.toString(),
      artworkHeaders: request?.headers,
      cacheKey: request?.cacheKey,
    );
  }
}

class CoveDiscLaunchTransition extends StatefulWidget {
  const CoveDiscLaunchTransition({
    super.key,
    required this.animation,
    required this.config,
    required this.child,
  });
  final Animation<double> animation;
  final CoveDiscLaunchConfig config;
  final Widget child;

  // 协商页和真正的播放器可能在同一帧请求不同的方向策略，共用同一个黑场。
  static const blackout = .80;

  static void whenOrientationReady(
    BuildContext context,
    VoidCallback action, {
    AsyncCallback? onExit,
  }) {
    final launch = context.findAncestorStateOfType<_DiscLaunchState>();
    // 播放协商可能在返回动画期间才完成，此时不能再进入横屏。
    if (launch?._exitFrom != null) return;
    if (launch != null && onExit != null) launch._restoreOrientation = onExit;
    if (launch == null ||
        launch._ready.isCompleted ||
        defaultTargetPlatform != TargetPlatform.android ||
        context.getInheritedWidgetOfExactType<MediaQuery>()?.data.orientation !=
            Orientation.portrait) {
      action();
      return;
    }
    unawaited(
      launch._ready.future.then((_) {
        if (context.mounted &&
            launch._exitFrom == null &&
            ModalRoute.of(context)?.isCurrent == true) {
          action();
        }
      }),
    );
  }

  @override
  State<CoveDiscLaunchTransition> createState() => _DiscLaunchState();
}

class _DiscLaunchState extends State<CoveDiscLaunchTransition> {
  final _ready = Completer<void>();
  Timer? _fallback;
  AsyncCallback? _restoreOrientation;
  double? _exitFrom;
  bool _ejected = false;
  bool _restoring = false;
  late final _cover = widget.config.offlineId == null
      ? null
      : OfflineDownloadManifestStore.shared.artwork(
          widget.config.offlineId!,
          coverOnly: true,
        );
  bool _seated = false;
  bool _black = false;
  late final _art = _Disc(config: widget.config, cover: _cover);

  @override
  void initState() {
    super.initState();
    _fallback = Timer(const Duration(milliseconds: 950), _release);
    widget.animation.addListener(_tick);
    widget.animation.addStatusListener(_direction);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Hero 预布局时路由代理动画临时为 1，此时尚未真正进场。
    if (ModalRoute.of(context)?.offstage != true) _tick();
  }

  void _release() {
    if (!_ready.isCompleted) _ready.complete();
  }

  void _direction(AnimationStatus status) {
    if (status != AnimationStatus.reverse || _exitFrom != null) return;
    _exitFrom = widget.animation.value;
    _fallback?.cancel();
    if (_black) widget.config.onExitStarted?.call();
  }

  void _tick() {
    final animation = widget.animation;
    final from = _exitFrom;
    if (from != null) {
      if (!_black || from == 0) return;
      final e = 1 - animation.value / from;
      if (!_ejected && e >= .12) {
        _ejected = true;
        CoveHaptics.light();
      }
      if (!_restoring && e >= .16) {
        _restoring = true;
        // 把压黑帧送到屏幕后再恢复浏览方向，避免系统截到横屏视频。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_restoreOrientation?.call());
        });
      }
      return;
    }
    if (animation.status == AnimationStatus.reverse) return;
    if (!_seated && animation.value >= .68) {
      _seated = true;
      CoveHaptics.light();
    }
    if (!_black && animation.value >= CoveDiscLaunchTransition.blackout) {
      _black = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _exitFrom != null) return;
        _fallback?.cancel();
        _release();
        widget.config.onBlackoutReady?.call();
      });
    }
  }

  @override
  void dispose() {
    widget.animation.removeListener(_tick);
    widget.animation.removeStatusListener(_direction);
    _fallback?.cancel();
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.animation,
    child: widget.child,
    builder: (context, player) {
      final from = _exitFrom;
      final exiting = from != null && from > 0 && _black;
      // 中途取消时冻结当前光圈和碟面，整体淡出，不回放进仓动作。
      final cancel = from != null && !_black;
      final value = widget.animation.value;
      final t = exiting ? 1 - value / from : from ?? value;
      final reveal = exiting
          ? (t < .16 ? 1.0 : 0.0)
          : _phase(t, .80, .86, Curves.linear);
      final scene = Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: reveal, child: player),
          if (exiting || t < 1)
            IgnorePointer(
              child: RepaintBoundary(
                child: LayoutBuilder(
                  builder: (_, constraints) =>
                      _scene(constraints.biggest, t, exiting),
                ),
              ),
            ),
        ],
      );
      if (!cancel) return scene;
      return CoveRouteTransitions.quietPlayer(
        context: context,
        animation: widget.animation.drive(CurveTween(curve: Interval(0, from))),
        child: scene,
      );
    },
  );

  Widget _scene(Size size, double t, bool eject) {
    if (!eject && t >= .84) {
      return ColoredBox(
        color: Colors.black.withValues(
          alpha: 1 - _phase(t, .86, 1, Curves.easeOutCubic),
        ),
      );
    }
    final diameter = math.min(size.shortestSide * .52, 280.0);
    final lip = math.min(size.height * .165, diameter * .48);
    final open = eject
        ? _phase(t, 0, .24, Curves.easeOutCubic)
        : _phase(t, .20, .48, Curves.easeOutCubic);
    final shut = eject
        ? _phase(t, .42, .62, Curves.easeInCubic)
        : _phase(t, .71, .84, Curves.easeInCubic);
    final slotY = (lip + 30) * open * (1 - shut) - 30;
    final pull = eject
        ? 1 - _phase(t, .12, .44, Curves.easeOutCubic)
        : _phase(t, .42, .68, Curves.easeInCubic);
    final flash = math.sin(
      math.pi *
          (eject
              ? _phase(t, .08, .21, Curves.linear)
              : _phase(t, .67, .74, Curves.linear)),
    );
    final bloom = eject ? _phase(t, .56, 1, Curves.easeInOutCubic) : 0.0;
    final opacity = eject
        ? 1 - _phase(t, .56, .78, Curves.easeInOutCubic)
        : _phase(t, .20, .35, Curves.easeInOutCubic);
    final centerY =
        size.height / 2 * (1 - pull) + (slotY - diameter * .48) * pull;
    final edge = math.max(0.0, slotY);
    final scale = 1 - .06 * pull + bloom * (size.longestSide / diameter - 1);
    final angle = eject ? -(1 - pull) * math.pi / 18 : t * .36;

    Widget drive(bool front) => Positioned(
      top: slotY - lip,
      left: (size.width - diameter * 1.16) / 2,
      width: diameter * 1.16,
      height: lip + 24,
      child: CustomPaint(painter: _Drive(flash, front)),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        if (eject)
          if (t < .56)
            ColoredBox(
              color: Colors.black.withValues(
                alpha: math.max(
                  1 - _phase(_exitFrom!, .86, 1, Curves.easeOutCubic),
                  _phase(t, 0, .16, Curves.easeOutCubic),
                ),
              ),
            )
          else
            CustomPaint(painter: _Bloom(bloom, diameter))
        else
          CustomPaint(painter: _Iris(t, diameter / 2)),
        if (slotY > -30) drive(false),
        if (pull < 1 && opacity > 0)
          Positioned(
            left: 0,
            right: 0,
            top: edge,
            bottom: 0,
            child: ClipRect(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (size.width - diameter) / 2,
                    top: centerY - diameter / 2 - edge,
                    child: Opacity(
                      opacity: opacity,
                      child: Transform.scale(
                        scale: scale,
                        child: Transform.rotate(
                          angle: angle,
                          child: SizedBox.square(
                            dimension: diameter,
                            child: _art,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (slotY > -30) drive(true),
        // 面板仍在回收时先熄灭光照，确保转屏信号对应的帧已完全黑屏。
        if (!eject && t > .75)
          ColoredBox(
            color: Colors.black.withValues(
              alpha: _phase(t, .75, .80, Curves.easeInCubic),
            ),
          ),
      ],
    );
  }
}

class _Bloom extends CustomPainter {
  _Bloom(this.progress, this.diameter);
  final double progress, diameter;
  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    final start = Rect.fromCenter(
      center: screen.center,
      width: diameter,
      height: diameter,
    );
    final opening = RRect.fromRectAndRadius(
      Rect.lerp(start, screen, progress)!,
      Radius.circular(diameter * .5 * (1 - progress)),
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(screen)
        ..addRRect(opening),
      Paint()..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_Bloom old) =>
      progress != old.progress || diameter != old.diameter;
}

double _phase(double t, double start, double end, Curve curve) =>
    curve.transform(((t - start) / (end - start)).clamp(0.0, 1.0));

class _Iris extends CustomPainter {
  _Iris(this.t, this.radius);
  final double t, radius;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black;
    final rect = Offset.zero & size;
    if (t >= .34) {
      canvas.drawRect(rect, paint);
      return;
    }
    final r =
        radius +
        (size.center(Offset.zero).distance - radius) *
            (1 - _phase(t, 0, .34, Curves.easeInOutCubic));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect)
        ..addOval(Rect.fromCircle(center: rect.center, radius: r)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Iris old) => old.t != t || old.radius != radius;
}

class _Drive extends CustomPainter {
  _Drive(this.flash, this.front);
  final bool front;
  final double flash;
  static const _metal = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xff23262c), Color(0xff16181d)],
  );
  @override
  void paint(Canvas c, Size s) {
    final panel = Rect.fromLTRB(.5, -30, s.width - .5, s.height - .5);
    final body = RRect.fromRectAndCorners(
      panel,
      bottomLeft: const Radius.circular(24),
      bottomRight: const Radius.circular(24),
    );
    final center = Offset(s.width / 2, s.height - 24);
    final slit = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: s.width * .9, height: 6),
      const Radius.circular(3),
    );
    final paint = Paint();
    if (!front) {
      c.drawShadow(Path()..addRRect(body), Colors.black, 10, false);
      c.drawRRect(body, paint..color = const Color(0xff050608));
      return;
    }
    // 槽腔在光盘背后；前盖挖出狭缝，下唇和圆角始终盖在碟面之上。
    c.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRRect(body)
        ..addRRect(slit),
      paint..shader = _metal.createShader(panel),
    );
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = const Color(0x1fffffff);
    c.drawRRect(body, paint);
    c.drawRRect(slit, paint);
    final lamp = center - const Offset(0, 11);
    paint
      ..color = const Color(0xffbde7ff).withValues(alpha: .28 + .72 * flash)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4;
    c.drawLine(lamp - const Offset(9, 0), lamp + const Offset(9, 0), paint);
    if (flash > 0) {
      c.drawLine(
        lamp - const Offset(9, 0),
        lamp + const Offset(9, 0),
        paint..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
  }

  @override
  bool shouldRepaint(_Drive old) => old.flash != flash || old.front != front;
}

class _Disc extends StatelessWidget {
  const _Disc({required this.config, required this.cover});
  final Future<List<Uint8List>>? cover;
  final CoveDiscLaunchConfig config;
  @override
  Widget build(BuildContext context) {
    final url = config.artworkUrl;
    return RepaintBoundary(
      child: CustomPaint(
        painter: const _DiscPaint(false),
        foregroundPainter: const _DiscPaint(true),
        child: cover != null
            ? FutureBuilder<List<Uint8List>>(
                future: cover,
                builder: (_, snapshot) {
                  final bytes = snapshot.data?.firstOrNull;
                  if (bytes == null) return const SizedBox.shrink();
                  return ClipOval(
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      cacheWidth: 640,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  );
                },
              )
            : url == null || !url.startsWith('http')
            ? null
            : ClipOval(
                child: CovePosterImage(
                  imageUrl: url,
                  httpHeaders: config.artworkHeaders,
                  cacheKey: config.cacheKey,
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const SizedBox.shrink(),
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
      ),
    );
  }
}

class _DiscPaint extends CustomPainter {
  const _DiscPaint(this.face);
  final bool face;
  static const _brushed = SweepGradient(
    colors: [
      Color(0xff10141e),
      Color(0xff526478),
      Color(0xff101522),
      Color(0xff233047),
      Color(0xff10141e),
      Color(0xff475368),
      Color(0xff10141e),
    ],
  );
  static const _sheen = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0x08ffffff),
      Color(0x03ffffff),
      Color(0x44ffffff),
      Color(0x0affffff),
      Color(0x03000000),
      Color(0x25acdfff),
    ],
    stops: [0, .23, .38, .51, .72, 1],
  );
  @override
  void paint(Canvas c, Size s) {
    final center = s.center(Offset.zero);
    final r = s.width / 2;
    final paint = Paint();
    if (!face) {
      c.drawShadow(Path()..addOval(Offset.zero & s), Colors.black87, 14, false);
      c.drawCircle(
        center,
        r,
        paint..shader = _brushed.createShader(Offset.zero & s),
      );
      return;
    }
    c.drawCircle(
      center,
      r,
      paint..shader = _sheen.createShader(Offset.zero & s),
    );
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = .45
      ..color = const Color(0x10ffffff);
    for (double x = r * .31; x < r; x += 2.2) {
      c.drawCircle(center, x, paint);
    }
    c.drawCircle(
      center,
      r - .5,
      paint
        ..strokeWidth = 1
        ..color = const Color(0x99e1efff),
    );
    c.drawCircle(center, r - 2, paint..color = const Color(0x664bbcff));
    c.drawCircle(
      center,
      r * .30,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0x99657283),
    );
    c.drawCircle(
      center,
      r * .30,
      paint
        ..style = PaintingStyle.stroke
        ..color = const Color(0xccffffff),
    );
    c.drawCircle(center, r * .24, paint..color = const Color(0x558dcaef));
    c.drawCircle(
      center,
      r * .18,
      paint
        ..style = PaintingStyle.fill
        ..shader = _brushed.createShader(Offset.zero & s),
    );
    c.drawCircle(
      center,
      r * .17,
      paint
        ..shader = null
        ..color = const Color(0xff020306),
    );
    c.drawArc(
      Rect.fromCircle(center: center, radius: r * .18),
      .2,
      2.5,
      false,
      paint
        ..style = PaintingStyle.stroke
        ..color = Colors.white60,
    );
  }

  @override
  bool shouldRepaint(_DiscPaint old) => old.face != face;
}
