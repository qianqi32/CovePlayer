import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../core/storage/app_preferences.dart';
import 'theme_palette.dart';
import 'theme_preview.dart';

class ThemeCustomization extends StatefulWidget {
  const ThemeCustomization(
    this.preferences, {
    super.key,
    this.desktop = false,
    this.material = false,
  });
  final AppPreferences preferences;
  final bool desktop, material;
  @override
  State<ThemeCustomization> createState() => _ThemeCustomizationState();
}

class _ThemeCustomizationState extends State<ThemeCustomization> {
  int scene = 0;
  AppPreferences get prefs => widget.preferences;
  static const styles = {
    CoveColorStyle.vivid: '鲜明',
    CoveColorStyle.soft: '柔和',
    CoveColorStyle.tinted: '染色',
    CoveColorStyle.monochrome: '单色',
  };
  static const sizes = {
    AppFontScale.small: '小',
    AppFontScale.standard: '标准',
    AppFontScale.large: '大',
    AppFontScale.extraLarge: '特大',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: prefs,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) {
        final preview = group([
          if (widget.desktop) ...[
            choices(
              {0: '首页', 1: '详情', 2: '播放器'},
              scene,
              (index) => setState(() => scene = index),
            ),
            ThemePreview(prefs, scene: scene, desktop: true),
          ] else
            Row(
              children: [
                Expanded(child: ThemePreview(prefs)),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Text(
                        'Aa',
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        prefs.cupertinoFontName.isEmpty
                            ? '系统字体'
                            : prefs.cupertinoFontName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final label in [
                            styles[prefs.themeColorStyle]!,
                            '字号 · ${sizes[prefs.fontScale]}',
                            prefs.bottomNavigationStyle ==
                                    AppBottomNavigationStyle.floating
                                ? '悬浮'
                                : '固定',
                          ])
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: ShapeDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                label,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ]);
        final controls = Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            group([
              title('主题模式'),
              choices(
                {
                  ThemeMode.system: '跟随系统',
                  ThemeMode.light: '浅色',
                  ThemeMode.dark: '深色',
                },
                prefs.themeMode,
                prefs.setThemeMode,
                icons: [
                  Icons.brightness_auto_outlined,
                  Icons.light_mode_outlined,
                  Icons.dark_mode_outlined,
                ],
              ),
              choices(
                {false: '标准深色', true: 'OLED 纯黑'},
                prefs.amoledDarkMode,
                prefs.setAmoledDarkMode,
                icons: [Icons.nightlight_outlined, Icons.nightlight_round],
              ),
            ]),
            group([
              ThemePalette(prefs, systemColor: widget.material),
              title('配色风格'),
              choices(styles, prefs.themeColorStyle, prefs.setThemeColorStyle),
              title('播放器'),
              choices(
                {true: '跟随主题色', false: '经典白色'},
                prefs.playerFollowAccent,
                prefs.setPlayerFollowAccent,
              ),
            ]),
            group([
              if (widget.desktop) ...[
                title('三态导航'),
                choices(
                  {
                    DesktopNavigation.islands: '浮岛',
                    DesktopNavigation.frameless: '无框',
                    DesktopNavigation.sidebar: '侧栏',
                  },
                  prefs.desktopNavigation,
                  prefs.setDesktopNavigation,
                  icons: [
                    Icons.view_carousel_outlined,
                    Icons.crop_free,
                    Icons.view_sidebar_outlined,
                  ],
                ),
              ] else ...[
                title('底栏样式'),
                choices(
                  {
                    AppBottomNavigationStyle.floating: '悬浮',
                    AppBottomNavigationStyle.standard: '固定',
                  },
                  prefs.bottomNavigationStyle,
                  prefs.setBottomNavigationStyle,
                  icons: [
                    Icons.horizontal_rule_rounded,
                    Icons.vertical_align_bottom_rounded,
                  ],
                ),
              ],
              title('界面字号'),
              choices(sizes, prefs.fontScale, prefs.setFontScale),
            ]),
          ],
        );
        if (widget.desktop && box.maxWidth >= 660) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(flex: 5, child: preview),
              Expanded(flex: 6, child: controls),
            ],
          );
        }
        return Column(spacing: 12, children: [preview, controls]);
      },
    ),
  );

  Widget group(List<Widget> children) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: widget.desktop || scheme.brightness == Brightness.dark
          ? scheme.surfaceContainer
          : scheme.surface,
      borderRadius: BorderRadius.circular(23),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: children,
        ),
      ),
    );
  }

  Widget title(String text) => Text(
    context.l10n.text(text),
    style: Theme.of(context).textTheme.titleSmall,
  );
  Widget choices<T>(
    Map<T, String> values,
    T current,
    ValueChanged<T> change, {
    List<IconData>? icons,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      spacing: 6,
      children: [
        for (final (i, entry) in values.entries.indexed)
          Expanded(
            child: Builder(
              builder: (context) {
                final selected = entry.key == current;
                final ink = selected ? scheme.onPrimary : scheme.onSurface;
                return Semantics(
                  selected: selected,
                  button: true,
                  child: Material(
                    color: selected
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => change(entry.key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 10,
                        ),
                        child: Column(
                          spacing: 6,
                          children: [
                            if (icons != null)
                              Icon(icons[i], size: 20, color: ink),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                context.l10n.text(entry.value),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
