import 'package:flutter/material.dart';

import '../../core/storage/app_preferences.dart';
import '../../ui/color.dart';
import '../../ui/cove_cupertino_icons.dart';

class ThemePreview extends StatelessWidget {
  const ThemePreview(
    this.preferences, {
    super.key,
    this.scene = 0,
    this.desktop = false,
  });
  final AppPreferences preferences;
  final int scene;
  final bool desktop;
  @override
  Widget build(BuildContext context) {
    final player = scene == 2;
    final scheme = player
        ? playerColorScheme(preferences)
        : Theme.of(context).colorScheme;
    final side =
        desktop && preferences.desktopNavigation == DesktopNavigation.sidebar;
    final floating = desktop
        ? preferences.desktopNavigation == DesktopNavigation.islands
        : preferences.bottomNavigationStyle ==
              AppBottomNavigationStyle.floating;
    return ExcludeSemantics(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: AspectRatio(
            aspectRatio: desktop ? 1.65 : 2.08,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.coveHairline, width: .5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                spacing: 6,
                children: [
                  if (side && !player) navigation(scheme, true, false),
                  Expanded(
                    child: Column(
                      spacing: 6,
                      children: [
                        Expanded(child: _hero(scheme, player)),
                        LinearProgressIndicator(
                          value: .43,
                          color: scheme.primary,
                          backgroundColor: scheme.surfaceContainerHighest,
                          minHeight: 3,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        if (player)
                          Row(
                            children: [
                              Icon(
                                Icons.pause_rounded,
                                size: 16,
                                color: scheme.primary,
                              ),
                              const Spacer(),
                              for (final icon in [
                                Icons.tune,
                                Icons.subtitles_outlined,
                                Icons.fullscreen,
                              ])
                                Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    icon,
                                    size: 15,
                                    color: scheme.onSurface,
                                  ),
                                ),
                            ],
                          )
                        else if (scene == 1)
                          Row(
                            spacing: 4,
                            children: [
                              for (var i = 1; i <= 5; i++)
                                Expanded(
                                  child: Container(
                                    alignment: Alignment.center,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(7),
                                      color: i == 1
                                          ? scheme.primaryContainer
                                          : scheme.surfaceContainer,
                                    ),
                                    child: Text(
                                      '$i',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: i == 1
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          )
                        else if (!side)
                          navigation(scheme, false, floating),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hero(ColorScheme scheme, bool player) => ClipRRect(
    borderRadius: BorderRadius.circular(9),
    child: CustomPaint(
      painter: const _MovieBackdrop(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!player)
            Positioned(
              left: 12,
              top: 10,
              child: Text(
                scene == 0 ? '远岸' : '远岸  ·  第 1 集',
                textScaler: TextScaler.noScaling,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  letterSpacing: 2,
                ),
              ),
            ),
          Align(
            alignment: player ? Alignment.center : Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: scheme.primary,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: player ? 6 : 9,
                    vertical: 5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_arrow_rounded,
                        color: scheme.onPrimary,
                        size: player ? 20 : 16,
                      ),
                      if (!player)
                        Text(
                          scene == 0 ? '播放' : '继续观看',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: scheme.onPrimary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget navigation(ColorScheme scheme, bool side, bool floating) {
    final fill = scheme.surfaceContainerHigh.withValues(
      alpha: floating ? 0.72 : 1,
    );
    final dock = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(floating ? 24 : 6),
      ),
      child: Flex(
        direction: side ? Axis.vertical : Axis.horizontal,
        children: [
          for (int i = 0; i < 4; i++)
            Expanded(
              child: Center(
                child: Container(
                  alignment: Alignment.center,
                  width: side ? 24 : 36,
                  height: 22,
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: i == 0 && (desktop || !floating)
                        ? scheme.primaryContainer
                        : Colors.transparent,
                  ),
                  child: CoveDockIcon(
                    i,
                    size: 14,
                    color: i == 0 ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final search = CircleAvatar(
      radius: 14,
      backgroundColor: fill,
      child: CoveDockIcon.search(size: 14, color: scheme.onSurface),
    );
    if (side) {
      return SizedBox(
        width: 30,
        child: Column(
          spacing: 5,
          children: [
            search,
            Expanded(child: dock),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: floating ? 16 : 0),
      child: SizedBox(
        height: 28,
        child: Row(
          spacing: 6,
          children: [
            Expanded(child: dock),
            search,
          ],
        ),
      ),
    );
  }
}

// 固定的海岸剪影作为影片画面，切换配色时只改变界面控件。
class _MovieBackdrop extends CustomPainter {
  const _MovieBackdrop();
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff425269),
            Color(0xffeca77d),
            Color(0xffefc499),
            Color(0xff63869a),
            Color(0xff244657),
          ],
          stops: [0, .45, .54, .55, 1],
        ).createShader(bounds),
    );
    canvas.drawCircle(
      Offset(size.width * .7, size.height * .39),
      size.height * .12,
      Paint()..color = const Color(0xffffecc1),
    );
    canvas.scale(size.width, size.height);
    final coast = Path()
      ..moveTo(0, .45)
      ..lineTo(.24, .28)
      ..lineTo(.34, .43)
      ..lineTo(.42, .41)
      ..lineTo(.58, .57)
      ..lineTo(0, .65)
      ..close();
    canvas.drawPath(coast, Paint()..color = const Color(0xff344457));
    final cliffs = Path()
      ..moveTo(1, .18)
      ..lineTo(.9, .32)
      ..lineTo(.86, .55)
      ..lineTo(.76, .67)
      ..lineTo(.65, .74)
      ..lineTo(1, .81)
      ..close();
    canvas.drawPath(cliffs, Paint()..color = const Color(0xff1b3544));
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xcc101b27), Colors.transparent],
        ).createShader(const Rect.fromLTWH(0, 0, .65, 1)),
    );
  }

  @override
  bool shouldRepaint(_MovieBackdrop oldDelegate) => false;
}
