import 'package:flutter/material.dart';

import '../../core/storage/app_preferences.dart';
import '../../ui/color.dart';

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
    final sidebar =
        desktop && preferences.desktopNavigation == DesktopNavigation.sidebar;
    final floating = desktop
        ? preferences.desktopNavigation == DesktopNavigation.islands
        : preferences.bottomNavigationStyle ==
              AppBottomNavigationStyle.floating;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: desktop ? 480 : 134),
        child: AspectRatio(
          aspectRatio: desktop ? 1.48 : .68,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Row(
                children: [
                  if (sidebar && !player)
                    Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: navigation(scheme, true, false),
                    ),
                  Expanded(
                    child: Column(
                      spacing: 6,
                      children: [
                        Expanded(flex: scene == 0 ? 5 : 8, child: hero(scheme)),
                        if (player) ...[
                          LinearProgressIndicator(
                            value: .62,
                            color: scheme.primary,
                            backgroundColor: Colors.white24,
                          ),
                          Row(
                            children: [
                              Icon(
                                Icons.pause_rounded,
                                size: 17,
                                color: scheme.primary,
                              ),
                              const Spacer(),
                              for (final icon in [
                                Icons.tune,
                                Icons.subtitles_outlined,
                                Icons.fullscreen,
                              ])
                                Icon(icon, size: 14, color: scheme.onSurface),
                            ],
                          ),
                        ] else ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              scene == 0 ? '继续观看' : '剧集',
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Row(
                              spacing: 4,
                              children: [
                                for (int i = 0; i < (desktop ? 5 : 3); i++)
                                  Expanded(child: poster(scheme, i)),
                              ],
                            ),
                          ),
                          if (!sidebar) navigation(scheme, false, floating),
                        ],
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

  Widget navigation(ColorScheme scheme, bool vertical, bool floating) =>
      Container(
        margin: EdgeInsets.symmetric(horizontal: floating ? 6 : 0),
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(floating ? 24 : 5),
        ),
        child: Flex(
          direction: vertical ? Axis.vertical : Axis.horizontal,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final icon in [
              Icons.home_rounded,
              Icons.movie_outlined,
              Icons.folder_outlined,
              Icons.settings_outlined,
            ])
              Icon(
                icon,
                size: 13,
                color: icon == Icons.home_rounded
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
          ],
        ),
      );

  Widget hero(ColorScheme scheme) => Container(
    alignment: scene == 2 ? Alignment.center : Alignment.bottomLeft,
    padding: const EdgeInsets.all(7),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(12),
      gradient: const RadialGradient(
        center: Alignment(.5, -.5),
        radius: 1.25,
        colors: [
          Color(0xffffda9c),
          Color(0xffac695c),
          Color(0xff3e465f),
          Color(0xff121725),
        ],
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: scene == 2 ? 16 : 10,
          backgroundColor: scheme.primary,
          child: Icon(
            Icons.play_arrow_rounded,
            size: scene == 2 ? 22 : 15,
            color: scheme.onPrimary,
          ),
        ),
        if (scene == 1) ...[
          const SizedBox(width: 8),
          Icon(Icons.favorite_rounded, color: scheme.primary, size: 15),
        ],
      ],
    ),
  );

  Widget poster(ColorScheme scheme, int index) {
    const covers = [
      Color(0xff5e98ae),
      Color(0xffb97a6a),
      Color(0xff8b84b7),
      Color(0xff548775),
      Color(0xffd3aa66),
    ];
    return Container(
      alignment: Alignment.bottomLeft,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [covers[index], const Color(0xff222532)],
        ),
      ),
      child: scene == 0
          ? LinearProgressIndicator(
              value: .25 + .12 * index,
              minHeight: 3,
              color: scheme.primary,
              backgroundColor: Colors.white24,
            )
          : Center(
              child: CircleAvatar(
                radius: 10,
                backgroundColor: index == 0 ? scheme.primary : Colors.black38,
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    fontSize: 10,
                    color: index == 0 ? scheme.onPrimary : Colors.white,
                  ),
                ),
              ),
            ),
    );
  }
}
