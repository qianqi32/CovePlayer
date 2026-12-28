part of 'home_page.dart';

extension _CustomButtons on _SettingsTabState {
  Widget _customButtonsTile(BuildContext context) => CoveSettingsTile(
    icon: CupertinoIcons.rectangle_grid_1x2,
    title: '自定义按钮',
    onTap: () => _openCupertinoSettingsPage(
      context,
      title: '自定义按钮',
      sections: (_) {
        final ui = preferences.playerUiPreferences;
        const defaults = PlayerUiPreferences();
        return [
          CoveSettingsSection(
            title: '功能按钮',
            children: [
              _playerToggle(
                '弹幕',
                ui.showDanmakuButton,
                (v) => ui.copyWith(showDanmakuButton: v),
              ),
              _playerToggle(
                '画中画',
                ui.showPipButton,
                (v) => ui.copyWith(showPipButton: v),
              ),
              _playerToggle(
                '截图',
                ui.showScreenshotButton,
                (v) => ui.copyWith(showScreenshotButton: v),
              ),
            ],
          ),
          CoveSettingsSection(
            title: '控制按钮',
            children: [
              _playerToggle(
                '快退',
                ui.showSeekBackwardButton,
                (v) => ui.copyWith(showSeekBackwardButton: v),
              ),
              _playerToggle(
                '上一集',
                ui.showPreviousEpisodeButton,
                (v) => ui.copyWith(showPreviousEpisodeButton: v),
              ),
              _playerToggle(
                '下一集',
                ui.showNextEpisodeButton,
                (v) => ui.copyWith(showNextEpisodeButton: v),
              ),
              _playerToggle(
                '快进',
                ui.showSeekForwardButton,
                (v) => ui.copyWith(showSeekForwardButton: v),
              ),
              _playerToggle(
                '跨服务器选源',
                ui.showCrossServerSourceButton,
                (v) => ui.copyWith(showCrossServerSourceButton: v),
              ),
              _playerToggle(
                '画质与版本',
                ui.showQualityVersionButton,
                (v) => ui.copyWith(showQualityVersionButton: v),
              ),
              _playerToggle(
                '旋转',
                ui.showRotationButton,
                (v) => ui.copyWith(showRotationButton: v),
              ),
              _playerToggle(
                '锁定',
                ui.showLockButton,
                (v) => ui.copyWith(showLockButton: v),
              ),
            ],
          ),
          CoveSettingsSection(
            children: [
              CoveSettingsTile(
                icon: CupertinoIcons.refresh,
                title: '恢复默认布局',
                onTap: () => preferences.setPlayerUiPreferences(
                  ui.copyWith(
                    topTools: defaults.topTools,
                    bottomTools: defaults.bottomTools,
                    showSeekButtons: false,
                    showDanmakuButton: defaults.showDanmakuButton,
                    showPipButton: defaults.showPipButton,
                    showScreenshotButton: defaults.showScreenshotButton,
                    showSeekBackwardButton: defaults.showSeekBackwardButton,
                    showPreviousEpisodeButton:
                        defaults.showPreviousEpisodeButton,
                    showNextEpisodeButton: defaults.showNextEpisodeButton,
                    showSeekForwardButton: defaults.showSeekForwardButton,
                    showCrossServerSourceButton:
                        defaults.showCrossServerSourceButton,
                    showQualityVersionButton: defaults.showQualityVersionButton,
                    showRotationButton: defaults.showRotationButton,
                    showLockButton: defaults.showLockButton,
                  ),
                ),
              ),
            ],
          ),
        ];
      },
    ),
  );
}
