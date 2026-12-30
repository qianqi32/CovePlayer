import 'package:flutter/material.dart';

import '../../app/cove_localizations.dart';
import '../../core/storage/app_preferences.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_fluent.dart';
import '../../ui/color.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../../ui/surface.dart';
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
        final wide = widget.desktop && box.maxWidth >= 630;
        final preview = group([
          if (widget.desktop)
            segments(
              {0: '首页', 1: '详情', 2: '播放器'},
              scene,
              (v) => setState(() => scene = v),
            ),
          ThemePreview(prefs, desktop: widget.desktop, scene: scene),
        ]);
        final appearance = group([
          title('主题模式'),
          segments(
            {
              ThemeMode.system: '跟随系统',
              ThemeMode.light: '浅色',
              ThemeMode.dark: '深色',
            },
            prefs.themeMode,
            prefs.setThemeMode,
            icons: const [
              Icons.brightness_auto_outlined,
              Icons.light_mode_outlined,
              Icons.dark_mode_outlined,
            ],
          ),
          toggle(
            '深色模式使用 OLED 纯黑',
            '纯黑背景，提升 OLED 屏幕对比度并省电',
            prefs.amoledDarkMode,
            prefs.setAmoledDarkMode,
          ),
        ]);
        final navigation = group([
          if (widget.desktop) ...[
            title('三态导航'),
            segments(
              {
                DesktopNavigation.islands: '浮岛',
                DesktopNavigation.frameless: '无框',
                DesktopNavigation.sidebar: '侧栏',
              },
              prefs.desktopNavigation,
              prefs.setDesktopNavigation,
            ),
          ] else ...[
            title('底栏样式'),
            segments(
              {
                AppBottomNavigationStyle.floating: '悬浮玻璃',
                AppBottomNavigationStyle.standard: '固定底栏',
              },
              prefs.bottomNavigationStyle,
              prefs.setBottomNavigationStyle,
            ),
          ],
          title('界面字号'),
          segments(sizes, prefs.fontScale, prefs.setFontScale),
        ]);
        final colors = group([
          Opacity(
            opacity: prefs.themeColorStyle == CoveColorStyle.monochrome
                ? 0.62
                : 1,
            child: ThemePalette(prefs, systemColor: widget.material),
          ),
          title('配色风格'),
          segments(styles, prefs.themeColorStyle, prefs.setThemeColorStyle),
          description(switch (prefs.themeColorStyle) {
            CoveColorStyle.vivid => '中性背景，突出主题色与主要操作',
            CoveColorStyle.soft => '降低主题色饱和度，色彩更加柔和',
            CoveColorStyle.tinted => '背景和卡片轻染主题色',
            CoveColorStyle.monochrome => '单色模式将忽略彩色强调色',
          }),
          toggle(
            '播放器控件跟随主题色',
            '开启后播放器进度条与焦点控件跟随主题色，关闭保持经典白色',
            prefs.playerFollowAccent,
            prefs.setPlayerFollowAccent,
          ),
        ]);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Expanded(child: stack([preview, navigation])),
              Expanded(flex: 1, child: stack([appearance, colors])),
            ],
          );
        }
        return stack([preview, appearance, colors, navigation]);
      },
    ),
  );

  Widget stack(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: children,
  );
  Widget group(List<Widget> children) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: children,
    );
    if (widget.desktop) return CoveDesktopSurface(child: content);
    return Material(
      color: CoveSurfaceLevel.card.colorOf(Theme.of(context).colorScheme),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: content,
      ),
    );
  }

  Widget title(String label) => Text(
    context.l10n.text(label),
    style: Theme.of(context).textTheme.titleSmall,
  );
  Widget description(String label) => Text(
    context.l10n.text(label),
    style: Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
  Widget toggle(
    String label,
    String hint,
    bool value,
    ValueChanged<bool> change,
  ) => Column(
    spacing: 10,
    children: [
      Divider(
        height: .5,
        thickness: .5,
        color: Theme.of(context).colorScheme.coveHairline,
      ),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [title(label), description(hint)],
            ),
          ),
          if (widget.desktop)
            CoveDesktopSwitch(
              checked: value,
              onChanged: change,
              semanticLabel: label,
            )
          else
            CoveCupertinoSwitch(value: value, onChanged: change, label: label),
        ],
      ),
    ],
  );
  Widget segments<T extends Object>(
    Map<T, String> labels,
    T value,
    ValueChanged<T> change, {
    List<IconData>? icons,
  }) {
    if (!widget.desktop) {
      return CoveSegmentedControl<T>(
        expanded: true,
        value: value,
        onChanged: change,
        items: [
          for (final (i, entry) in labels.entries.indexed)
            CoveSegmentedItem(
              value: entry.key,
              label: context.l10n.text(entry.value),
              icon: icons == null ? null : Icon(icons[i], size: 16),
            ),
        ],
      );
    }
    return Material(
      color: desktopSoftFill(context),
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          children: [
            for (final (i, entry) in labels.entries.indexed)
              Expanded(
                child: CoveDesktopPill(
                  grouped: true,
                  selected: entry.key == value,
                  onPressed: () => change(entry.key),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        if (icons != null) Icon(icons[i], size: 16),
                        Text(context.l10n.text(entry.value)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
