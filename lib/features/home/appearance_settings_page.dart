import 'package:flutter/material.dart';

import 'theme_customization.dart';
export 'theme_customization.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_localizations.dart';
import '../../app/platform_interactions.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import 'cupertino_general_settings_page.dart'
    show cupertinoSettingsSectionDensity;

/// Reusable appearance sections for a route or a wide settings detail pane.
class AppearanceSettingsContent extends StatelessWidget {
  const AppearanceSettingsContent({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      final l10n = context.l10n;
      final isWindows = isWindowsDesktop;
      final isCupertino =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      final useCupertinoDensity = isCupertino && !isWindows;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children:
            <Widget>[
                  if (!isWindows)
                    ThemeCustomization(preferences, material: !isCupertino),
                  if (!isWindows && !isCupertino)
                    CoveSettingsSection(
                      title: l10n.text('颜色'),
                      children: [
                        CoveSettingsSwitchTile(
                          icon: Icons.wallpaper_outlined,
                          title: l10n.text('系统动态色（Monet）'),
                          value: preferences.materialDynamicColorEnabled,
                          onChanged: preferences.setMaterialDynamicColorEnabled,
                        ),
                      ],
                    ),
                  CoveSettingsSection(
                    title: l10n.text('界面'),
                    children: [
                      CoveSettingsChoiceTile<AppLocalePreference>(
                        icon: Icons.language_outlined,
                        title: l10n.text('界面语言'),
                        value: preferences.appLocalePreference,
                        choices: [
                          for (final value in AppLocalePreference.values)
                            CoveSettingsChoice(
                              value: value,
                              label: l10n.localeLabel(value),
                            ),
                        ],
                        onSelected: preferences.setAppLocalePreference,
                      ),
                    ],
                  ),
                  if (!isWindows && !isCupertino)
                    CoveSettingsSection(
                      title: l10n.text('配色'),
                      children: [
                        _PaletteStyleTile(preferences: preferences),
                        _ColorSpecTile(preferences: preferences),
                      ],
                    ),
                ]
                .map(
                  (section) => useCupertinoDensity
                      ? cupertinoSettingsSectionDensity(section)
                      : section,
                )
                .toList(),
      );
    },
  );
}

class _PaletteStyleTile extends StatelessWidget {
  const _PaletteStyleTile({required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsChoiceTile<AppPaletteStyle>(
    icon: Icons.palette_outlined,
    title: context.l10n.text('色彩风格'),
    value: preferences.paletteStyle,
    choices: [
      for (final value in AppPaletteStyle.values)
        CoveSettingsChoice(
          value: value,
          label: context.l10n.text(_paletteStyleLabel(value)),
        ),
    ],
    onSelected: preferences.setPaletteStyle,
  );
}

class _ColorSpecTile extends StatelessWidget {
  const _ColorSpecTile({required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsChoiceTile<AppColorSpec>(
    icon: Icons.construction_outlined,
    title: context.l10n.text('色彩标准'),
    value: preferences.colorSpec,
    choices: [
      CoveSettingsChoice(
        value: AppColorSpec.spec2021,
        label: context.l10n.text('Material 2021'),
      ),
      CoveSettingsChoice(
        value: AppColorSpec.spec2025,
        label: context.l10n.text('Material 2025（兼容）'),
      ),
    ],
    onSelected: preferences.setColorSpec,
  );
}

class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: context.l10n.text('主题'),
    children: [AppearanceSettingsContent(preferences: preferences)],
  );
}

class CupertinoAppearanceSheet extends StatelessWidget {
  const CupertinoAppearanceSheet({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: ThemeCustomization(preferences),
  );
}

String _paletteStyleLabel(AppPaletteStyle value) => switch (value) {
  AppPaletteStyle.tonalSpot => '色调聚焦',
  AppPaletteStyle.fidelity => '保真',
  AppPaletteStyle.monochrome => '单色',
  AppPaletteStyle.neutral => '中性',
  AppPaletteStyle.vibrant => '鲜艳',
  AppPaletteStyle.expressive => '表现力',
  AppPaletteStyle.content => '内容',
  AppPaletteStyle.rainbow => '彩虹',
  AppPaletteStyle.fruitSalad => '水果沙拉',
};
