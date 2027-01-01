part of 'home_page.dart';

extension _GestureSections on _SettingsTabState {
  List<Widget> _gestureSections(BuildContext context) {
    final ui = preferences.playerUiPreferences;
    Widget choice<T>(
      String label,
      T current,
      Map<T, String> options,
      PlayerUiPreferences Function(T) change,
    ) => CoveSettingsChoiceTile<T>(
      icon: CupertinoIcons.hand_draw,
      title: label,
      value: current,
      choices: [
        for (final e in options.entries)
          CoveSettingsChoice(value: e.key, label: e.value),
      ],
      onSelected: (v) => preferences.setPlayerUiPreferences(change(v)),
    );
    Widget wheel<T extends num>(
      String label,
      T current,
      List<T> values,
      String unit,
      PlayerUiPreferences Function(T) change,
    ) => CoveSettingsTile(
      icon: CupertinoIcons.timer,
      title: label,
      value: '$current$unit',
      onTap: () async {
        final selected = await showCoveWheelPickerSheet<T>(
          context,
          title: label,
          value: current,
          options: {for (final v in values) v: '$v$unit'},
        );
        if (selected != null) {
          await preferences.setPlayerUiPreferences(change(selected));
        }
      },
    );
    const time = [5, 10, 15, 30, 60];
    const press = {
      LongPressAction.off: '关闭',
      LongPressAction.slow: '慢速播放',
      LongPressAction.fast: '倍速播放',
    };
    return [
      CoveSettingsSection(
        title: '手势操作',
        children: [
          CoveSettingsSwitchTile(
            icon: CupertinoIcons.hand_draw,
            title: '两侧双击快进/快退',
            subtitle: '关闭后，画面任意位置双击均为暂停或播放',
            value: preferences.sideDoubleTapSeekEnabled,
            onChanged: preferences.setSideDoubleTapSeekEnabled,
          ),
          _playerToggle(
            '双指双击开关弹幕',
            ui.twoFingerDanmaku,
            (v) => ui.copyWith(twoFingerDanmaku: v),
          ),
          if (!preferences.longPressSpeedEnabled)
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.speedometer,
              title: '启用长按变速',
              value: false,
              onChanged: preferences.setLongPressSpeedEnabled,
            ),
          if (!preferences.brightnessGestureEnabled)
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.sun_max,
              title: '启用亮度手势',
              value: false,
              onChanged: preferences.setBrightnessGestureEnabled,
            ),
          if (!preferences.volumeGestureEnabled)
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.speaker_2,
              title: '启用音量手势',
              value: false,
              onChanged: preferences.setVolumeGestureEnabled,
            ),
          if (!preferences.horizontalSeekGestureEnabled)
            CoveSettingsSwitchTile(
              icon: CupertinoIcons.forward,
              title: '启用横向定位',
              value: false,
              onChanged: preferences.setHorizontalSeekGestureEnabled,
            ),
          if (preferences.sideDoubleTapSeekEnabled)
            for (final left in [true, false])
              choice(
                left ? '左侧双击' : '右侧双击',
                left ? ui.leftDoubleTapAction : ui.rightDoubleTapAction,
                {
                  DoubleTapAction.seek: left ? '快退' : '快进',
                  DoubleTapAction.toggle: '暂停或播放',
                  DoubleTapAction.off: '无操作（防误触）',
                },
                (v) => left
                    ? ui.copyWith(leftDoubleTapAction: v)
                    : ui.copyWith(rightDoubleTapAction: v),
              ),
          _playerToggle(
            '上下滑动调节亮度和音量',
            ui.verticalSwipeBrightnessVolumeEnabled,
            (v) => ui.copyWith(verticalSwipeBrightnessVolumeEnabled: v),
          ),
          _playerToggle(
            '横向滑动定位',
            ui.horizontalSwipeSeekEnabled,
            (v) => ui.copyWith(horizontalSwipeSeekEnabled: v),
          ),
        ],
      ),
      CoveSettingsSection(
        title: '长按操作',
        children: [
          choice(
            '左侧长按',
            ui.leftLongPressAction,
            press,
            (v) => ui.copyWith(leftLongPressAction: v),
          ),
          choice(
            '右侧长按',
            ui.rightLongPressAction,
            press,
            (v) => ui.copyWith(rightLongPressAction: v),
          ),
          _playerToggle(
            '长按滑动调整倍速',
            ui.longPressSwipeSpeedEnabled,
            (v) => ui.copyWith(longPressSwipeSpeedEnabled: v),
          ),
        ],
      ),
      CoveSettingsSection(
        title: '时间与倍速',
        children: [
          wheel(
            '快退秒数',
            ui.seekBackwardSeconds,
            time,
            ' 秒',
            (v) => ui.copyWith(seekBackwardSeconds: v),
          ),
          wheel(
            '快进秒数',
            ui.seekForwardSeconds,
            time,
            ' 秒',
            (v) => ui.copyWith(seekForwardSeconds: v),
          ),
          wheel(
            '慢速播放',
            ui.longPressSlowSpeed,
            const [.25, .5, .75],
            '×',
            (v) => ui.copyWith(longPressSlowSpeed: v),
          ),
          choice<double>(
            '倍速播放',
            ui.longPressAutoSpeed ? 0 : ui.longPressFastSpeed,
            {
              for (final option in _longPressSpeedChoices())
                option.value: option.label,
            },
            (v) => ui.copyWith(
              longPressAutoSpeed: v == 0,
              longPressFastSpeed: v == 0 ? null : v,
            ),
          ),
        ],
      ),
    ];
  }
}
