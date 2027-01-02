part of 'home_page.dart';

extension _DesktopAppearance on _SettingsTabState {
  Widget _desktopAppearance(BuildContext context, {bool compact = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (!compact) ThemeCustomization(preferences, desktop: true),
          CoveDesktopSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                if (compact) ...[
                  _desktopChoice(
                    '主题模式',
                    {
                      ThemeMode.light: '浅色',
                      ThemeMode.dark: '深色',
                      ThemeMode.system: '跟随系统',
                    },
                    preferences.themeMode,
                    preferences.setThemeMode,
                  ),
                  _desktopChoice(
                    '三态导航',
                    {
                      DesktopNavigation.islands: '浮岛',
                      DesktopNavigation.frameless: '无框',
                      DesktopNavigation.sidebar: '侧栏',
                    },
                    preferences.desktopNavigation,
                    preferences.setDesktopNavigation,
                  ),
                ],
                if (!compact) ...[
                  _scaleTile(),
                  CoveSettingsTile(
                    icon: Icons.view_agenda_outlined,
                    title: '空栏目自动折叠',
                    trailing: CoveDesktopSwitch(
                      checked: preferences.collapseEmptyRows,
                      onChanged: preferences.setCollapseEmptyRows,
                    ),
                  ),
                  _badgeSettingsTile(context),
                  const Text('媒体规格徽章预览'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final spec in [
                        '4K',
                        'Dolby Vision',
                        'HDR10',
                        'HEVC',
                        'MKV',
                      ])
                        CoveDesktopGlassPill(
                          radius: 8,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          child: Text(spec),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      );
  Widget _desktopChoice<T extends Object>(
    String title,
    Map<T, String> labels,
    T selected,
    ValueChanged<T> onChange,
  ) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 10,
    children: [
      Text(title),
      CoveDesktopSegments(
        options: labels,
        selected: selected,
        onChanged: onChange,
      ),
    ],
  );
}
