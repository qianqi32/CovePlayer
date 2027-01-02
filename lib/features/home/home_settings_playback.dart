part of 'home_page.dart';

extension _HomeSettingsPlayback on _SettingsTabState {
  List<Widget> _playbackBehaviorTiles(BuildContext context) => [
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
      CoveSettingsTile(
        icon: Icons.speed,
        title: '设备播放能力体检',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DeviceCapabilityPage(preferences)),
        ),
      ),
    ...externalSearchTiles(context, preferences, sessionController),
    CoveSettingsSwitchTile(
      icon: Icons.album_outlined,
      title: context.l10n.text('光盘进出仓动效'),
      subtitle: context.l10n.text('进入与退出视频播放时以蓝光光盘进出仓转场呈现（与起播并行，不增加等待时间）'),
      value: preferences.playerUiPreferences.discLaunchTransition,
      onChanged: (enabled) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(discLaunchTransition: enabled),
      ),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.timer_outlined,
      title: context.l10n.text('进度时间滚动数字'),
      subtitle: context.l10n.text('播放时间变化时以翻页滚动方式过渡数字'),
      value: preferences.playerUiPreferences.rollingDurationDigits,
      onChanged: (enabled) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(
          rollingDurationDigits: enabled,
        ),
      ),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.video_file_outlined,
      title: context.l10n.text('记住视频源'),
      value: preferences.rememberVideoSource,
      onChanged: preferences.setRememberVideoSource,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.high_quality_outlined,
      title: context.l10n.text('记住视频画质'),
      subtitle: context.l10n.text('记住手动选择的码率上限；自动跟随网络上限'),
      value: preferences.rememberVideoQuality,
      onChanged: preferences.setRememberVideoQuality,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.skip_next_outlined,
      title: context.l10n.text('自动连播'),
      subtitle: context.l10n.text('当前集播放完成后自动播放下一集'),
      value: preferences.autoPlayNext,
      onChanged: preferences.setAutoPlayNext,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.skip_next_outlined,
      title: '第三方片头片尾库（TheIntroDB / IntroDB）',
      value: preferences.crowdSegments,
      onChanged: preferences.setCrowdSegments,
    ),
    CoveSettingsChoiceTile<SegmentSkipPolicy>(
      icon: Icons.skip_next_outlined,
      title: context.l10n.text('片头策略'),
      description: context.l10n.text('对服务器片段或匹配章节名称的片头生效'),
      value: preferences.introSkipPolicy,
      choices: _segmentSkipPolicyChoices(context),
      onSelected: preferences.setIntroSkipPolicy,
    ),
    CoveSettingsChoiceTile<SegmentSkipPolicy>(
      icon: Icons.skip_previous_outlined,
      title: context.l10n.text('片尾策略'),
      description: context.l10n.text('对服务器片段或匹配章节名称的片尾生效'),
      value: preferences.outroSkipPolicy,
      choices: _segmentSkipPolicyChoices(context),
      onSelected: preferences.setOutroSkipPolicy,
    ),
    CoveSettingsChoiceTile<double>(
      icon: Icons.speed_outlined,
      title: context.l10n.text('默认倍速'),
      value: preferences.defaultSpeed,
      choices: _speedChoices(),
      onSelected: preferences.setDefaultSpeed,
    ),
    CoveSettingsChoiceTile<SpeedCarryMode>(
      icon: Icons.repeat_outlined,
      title: context.l10n.text('倍速传递'),
      value: preferences.playerUiPreferences.speedCarryMode,
      choices: [
        CoveSettingsChoice(
          value: SpeedCarryMode.currentItem,
          label: context.l10n.text('每集重置'),
        ),
        CoveSettingsChoice(
          value: SpeedCarryMode.queue,
          label: context.l10n.text('本次播放队列'),
        ),
        CoveSettingsChoice(
          value: SpeedCarryMode.always,
          label: context.l10n.text('始终记住'),
        ),
      ],
      onSelected: (value) => preferences.setPlayerUiPreferences(
        preferences.playerUiPreferences.copyWith(speedCarryMode: value),
      ),
    ),
    if (isWindowsDesktop)
      CoveSettingsChoiceTile<PreferredVideoQuality>(
        icon: Icons.video_settings_outlined,
        title: '优先视频质量',
        value: preferences.preferredVideoQuality,
        choices: [
          for (final quality in PreferredVideoQuality.values)
            CoveSettingsChoice(
              value: quality,
              label: _qualityLabels[quality.index],
            ),
        ],
        onSelected: preferences.setPreferredVideoQuality,
      )
    else
      CoveSettingsTile(
        icon: Icons.video_settings_outlined,
        title: '优先视频质量',
        value: _qualityLabels[preferences.preferredVideoQuality.index],
        onTap: () => _chooseQuality(context, preferences),
      ),
    CoveSettingsChoiceTile<LivePlaybackPreference>(
      icon: Icons.live_tv_outlined,
      title: context.l10n.text('直播播放策略'),
      value: preferences.livePlaybackPreference,
      choices: [
        CoveSettingsChoice(
          value: LivePlaybackPreference.automatic,
          label: context.l10n.text('自动协商'),
        ),
        CoveSettingsChoice(
          value: LivePlaybackPreference.preferDirect,
          label: context.l10n.text('优先直链'),
        ),
        CoveSettingsChoice(
          value: LivePlaybackPreference.preferTranscode,
          label: context.l10n.text('优先转码'),
        ),
      ],
      onSelected: preferences.setLivePlaybackPreference,
    ),
  ];

  List<Widget> _pictureTiles(BuildContext context) => [
    CoveSettingsChoiceTile<String>(
      icon: Icons.aspect_ratio_outlined,
      title: context.l10n.text('默认画面缩放'),
      value: preferences.defaultResizeMode,
      choices: _resizeModeChoices(context),
      onSelected: preferences.setDefaultResizeMode,
    ),
    if (!isWindowsDesktop)
      CoveSettingsTile(
        icon: Icons.screen_rotation_outlined,
        title: context.l10n.text('默认方向'),
        subtitle: context.l10n.text(
          _defaultOrientationLabel(preferences.defaultOrientation),
        ),
        onTap: () => _showDefaultOrientationPicker(context, preferences),
      ),
    CoveSettingsTile(
      icon: Icons.restart_alt_outlined,
      title: context.l10n.text('重置媒体显示记忆'),
      subtitle: context.l10n.text('清除所有媒体的画面缩放、画面比例和亮度记忆；保留字幕、音频和弹幕设置。'),
      onTap: preferences.resetAllMediaDisplayPreferences,
    ),
  ];

  List<Widget> _refreshRateTiles(BuildContext context) {
    final ui = preferences.playerUiPreferences;
    return [
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        CoveSettingsSwitchTile(
          icon: Icons.movie_filter_outlined,
          title: '匹配片源刷新率',
          subtitle: '播放时优先使用同分辨率的整数倍刷新率，退出后恢复',
          value: ui.matchFrameRate,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(matchFrameRate: value),
          ),
        ),
      if (!isWindowsDesktop)
        CoveSettingsSwitchTile(
          icon: Icons.refresh_rounded,
          title: context.l10n.text('强制最高刷新率'),
          value: ui.forceHighestRefreshRate,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(forceHighestRefreshRate: value),
          ),
        ),
    ];
  }

  List<Widget> _movieAudioTiles() {
    final ui = preferences.playerUiPreferences;
    return [
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
        CoveSettingsSwitchTile(
          icon: Icons.graphic_eq,
          title: '电影响度均衡',
          subtitle: 'ExoPlayer · 压低突发音效，提升轻声对白',
          value: ui.normalizeMovies,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(normalizeMovies: value),
          ),
        ),
        CoveSettingsSwitchTile(
          icon: Icons.record_voice_over_outlined,
          title: '中置人声增强',
          subtitle: 'ExoPlayer · 多声道 PCM 下混为立体声，中置提升 6 dB',
          value: ui.boostDialogue,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(boostDialogue: value),
          ),
        ),
      ],
    ];
  }

  List<Widget> _interactionTiles(
    BuildContext context, {
    bool includeMediaOptions = true,
  }) {
    final ui = preferences.playerUiPreferences;
    return [
      if (!isWindowsDesktop)
        CoveSettingsSwitchTile(
          icon: Icons.picture_in_picture_alt_outlined,
          title: context.l10n.text('离开应用时自动进入画中画'),
          value: preferences.autoPictureInPicture,
          onChanged: preferences.setAutoPictureInPicture,
        ),
      if (defaultTargetPlatform == TargetPlatform.android)
        CoveSettingsSwitchTile(
          icon: Icons.fast_forward,
          title: '画中画显示快进/快退按钮',
          value: preferences.pipSeek,
          onChanged: preferences.setPipSeek,
        ),
      CoveSettingsSwitchTile(
        icon: Icons.image_outlined,
        title: '无缩略图时实时抓帧（仅 Wi-Fi）',
        value: preferences.remoteThumbnails,
        onChanged: preferences.setRemoteThumbnails,
      ),
      CoveSettingsChoiceTile<BackgroundPlaybackBehavior>(
        icon: Icons.home_outlined,
        title: context.l10n.text('返回桌面时'),
        value: preferences.backgroundPlaybackBehavior,
        choices: [
          CoveSettingsChoice(
            value: BackgroundPlaybackBehavior.pause,
            label: context.l10n.text('暂停播放'),
          ),
          CoveSettingsChoice(
            value: BackgroundPlaybackBehavior.continuePlayback,
            label: context.l10n.text('继续播放'),
          ),
        ],
        onSelected: preferences.setBackgroundPlaybackBehavior,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.touch_app_outlined,
        title: context.l10n.text('中心双击播放/暂停'),
        subtitle: context.l10n.text('双击画面中心切换播放状态'),
        value: preferences.centerDoubleTapEnabled,
        onChanged: preferences.setCenterDoubleTapEnabled,
      ),
      if (isWindowsDesktop && includeMediaOptions)
        CoveSettingsTile(
          icon: Icons.touch_app_outlined,
          title: '触屏手势与操作',
          subtitle: '触屏分区、双指弹幕和长按倍速。鼠标左键双击切换全屏',
          onTap: () => _openGestureSettings(context),
        ),
      CoveSettingsSwitchTile(
        icon: Icons.fast_forward_outlined,
        title: context.l10n.text('两侧双击定位'),
        subtitle: context.l10n.text('双击画面左右两侧快进或快退'),
        value: preferences.sideDoubleTapSeekEnabled,
        onChanged: preferences.setSideDoubleTapSeekEnabled,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.swipe_outlined,
        title: context.l10n.text('横向进度手势'),
        subtitle: context.l10n.text('横向拖动预览并定位进度'),
        value: preferences.horizontalSeekGestureEnabled,
        onChanged: preferences.setHorizontalSeekGestureEnabled,
      ),
      for (final seek in [true, false])
        CoveSettingsChoiceTile<PlayerGestureSensitivity>(
          icon: seek ? Icons.swipe : Icons.swipe_vertical,
          title: seek ? '快进灵敏度' : '亮度/音量灵敏度',
          value: seek
              ? ui.seekGestureSensitivity
              : ui.brightnessVolumeSensitivity,
          choices: const [
            CoveSettingsChoice(value: PlayerGestureSensitivity.low, label: '低'),
            CoveSettingsChoice(
              value: PlayerGestureSensitivity.medium,
              label: '中',
            ),
            CoveSettingsChoice(
              value: PlayerGestureSensitivity.high,
              label: '高',
            ),
          ],
          onSelected: (value) => preferences.setPlayerUiPreferences(
            preferences.playerUiPreferences.copyWith(
              seekGestureSensitivity: seek ? value : null,
              brightnessVolumeSensitivity: seek ? null : value,
            ),
          ),
        ),
      if (!isWindowsDesktop) ...[
        CoveSettingsSwitchTile(
          icon: Icons.brightness_6_outlined,
          title: context.l10n.text('亮度手势'),
          subtitle: context.l10n.text('画面左侧上下滑动调整亮度'),
          value: preferences.brightnessGestureEnabled,
          onChanged: preferences.setBrightnessGestureEnabled,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.volume_up_outlined,
          title: context.l10n.text('音量手势'),
          subtitle: context.l10n.text('画面右侧上下滑动调整音量'),
          value: preferences.volumeGestureEnabled,
          onChanged: preferences.setVolumeGestureEnabled,
        ),
      ],
      CoveSettingsTile(
        icon: Icons.touch_app_outlined,
        title: context.l10n.text('双击快进/快退'),
        value: context.l10n.format('{seconds} 秒', {
          'seconds': preferences.seekStepSeconds,
        }),
        onTap: () async {
          final seconds = await showSeekStepPicker(
            context,
            title: context.l10n.text('双击快进/快退'),
            value: preferences.seekStepSeconds,
          );
          if (seconds != null) await preferences.setSeekStepSeconds(seconds);
        },
      ),
      CoveSettingsChoiceTile<SeekMode>(
        icon: Icons.ads_click_outlined,
        title: context.l10n.text('拖动定位'),
        value: preferences.seekMode,
        choices: _seekModeChoices(context),
        onSelected: preferences.setSeekMode,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.touch_app_outlined,
        title: context.l10n.text('长按临时倍速'),
        subtitle: context.l10n.text('按住视频区域时临时加速'),
        value: preferences.longPressSpeedEnabled,
        onChanged: preferences.setLongPressSpeedEnabled,
      ),
      if (preferences.longPressSpeedEnabled)
        CoveSettingsChoiceTile<double>(
          icon: Icons.fast_forward_outlined,
          title: context.l10n.text('长按倍速'),
          value: preferences.playerUiPreferences.longPressAutoSpeed
              ? 0
              : preferences.longPressSpeed,
          choices: _longPressSpeedChoices(),
          onSelected: preferences.setLongPressSpeed,
        ),
      if (preferences.longPressSpeedEnabled) ...[
        CoveSettingsSwitchTile(
          icon: Icons.slow_motion_video_outlined,
          title: context.l10n.text('左侧长按慢放'),
          value: ui.leftLongPressSlowEnabled,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(leftLongPressSlowEnabled: value),
          ),
        ),
        if (ui.leftLongPressSlowEnabled)
          CoveSettingsChoiceTile<double>(
            icon: Icons.speed_outlined,
            title: context.l10n.text('左侧长按倍率'),
            value: ui.leftLongPressSlowSpeed,
            choices: const [
              CoveSettingsChoice(value: .5, label: '0.5x'),
              CoveSettingsChoice(value: .75, label: '0.75x'),
            ],
            onSelected: (value) => preferences.setPlayerUiPreferences(
              ui.copyWith(leftLongPressSlowSpeed: value),
            ),
          ),
      ],
      CoveSettingsChoiceTile<int>(
        icon: Icons.timer_outlined,
        title: context.l10n.text('控制栏停留时间'),
        value: preferences.controlOverlayDurationSeconds,
        choices: _controlOverlayDurationChoices(context),
        onSelected: preferences.setControlOverlayDurationSeconds,
      ),
      CoveSettingsSwitchTile(
        icon: Icons.play_circle_outline_rounded,
        title: context.l10n.text('显示中央播放按钮'),
        value: ui.showCenterPlayButton,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showCenterPlayButton: value),
        ),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.replay_rounded,
        title: context.l10n.text('显示快退和快进按钮'),
        value: ui.showSeekButtons,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showSeekButtons: value),
        ),
      ),
      CoveSettingsTile(
        icon: Icons.replay_10_rounded,
        title: context.l10n.text('快退秒数'),
        value: context.l10n.format('{seconds} 秒', {
          'seconds': ui.rewindSeconds,
        }),
        onTap: () async {
          final seconds = await showSeekStepPicker(
            context,
            title: context.l10n.text('快退秒数'),
            value: preferences.playerUiPreferences.rewindSeconds,
          );
          if (seconds != null) {
            await preferences.setPlayerUiPreferences(
              preferences.playerUiPreferences.copyWith(rewindSeconds: seconds),
            );
          }
        },
      ),
      CoveSettingsTile(
        icon: Icons.forward_10_rounded,
        title: context.l10n.text('快进秒数'),
        value: context.l10n.format('{seconds} 秒', {
          'seconds': ui.forwardSeconds,
        }),
        onTap: () async {
          final seconds = await showSeekStepPicker(
            context,
            title: context.l10n.text('快进秒数'),
            value: preferences.playerUiPreferences.forwardSeconds,
          );
          if (seconds != null) {
            await preferences.setPlayerUiPreferences(
              preferences.playerUiPreferences.copyWith(forwardSeconds: seconds),
            );
          }
        },
      ),
      if (preferences.longPressSpeedEnabled)
        CoveSettingsSwitchTile(
          icon: Icons.swap_horiz_rounded,
          title: context.l10n.text('长按滑动调整倍速'),
          value: ui.longPressSwipeSpeedEnabled,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(longPressSwipeSpeedEnabled: value),
          ),
        ),
      CoveSettingsSwitchTile(
        icon: Icons.schedule_outlined,
        title: context.l10n.text('显示时间'),
        value: ui.showClock,
        onChanged: (value) =>
            preferences.setPlayerUiPreferences(ui.copyWith(showClock: value)),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.network_check_outlined,
        title: context.l10n.text('显示缓冲速度'),
        value: ui.showNetworkSpeed,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showNetworkSpeed: value),
        ),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.battery_std_outlined,
        title: context.l10n.text('显示电量'),
        value: ui.showBattery,
        onChanged: (value) =>
            preferences.setPlayerUiPreferences(ui.copyWith(showBattery: value)),
      ),
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        CoveSettingsSwitchTile(
          icon: Icons.phone_android_outlined,
          title: context.l10n.text('常显系统状态栏'),
          value: ui.alwaysShowStatusBar,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(alwaysShowStatusBar: value),
          ),
        ),
      CoveSettingsSwitchTile(
        icon: Icons.fullscreen_outlined,
        title: context.l10n.text('忽略安全区域'),
        value: ui.ignoreSafeArea,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(ignoreSafeArea: value),
        ),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.image_search_outlined,
        title: context.l10n.text('进度条缩略图'),
        value: ui.showSeekThumbnail,
        onChanged: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(showSeekThumbnail: value),
        ),
      ),
      CoveSettingsChoiceTile<PlayerChapterDisplayMode>(
        icon: Icons.bookmarks_outlined,
        title: context.l10n.text('章节显示'),
        value: ui.chapterDisplayMode,
        choices: [
          CoveSettingsChoice(
            value: PlayerChapterDisplayMode.full,
            label: context.l10n.text('完整章节'),
          ),
          CoveSettingsChoice(
            value: PlayerChapterDisplayMode.markersOnly,
            label: context.l10n.text('仅时间轴标记'),
          ),
          CoveSettingsChoice(
            value: PlayerChapterDisplayMode.hidden,
            label: context.l10n.text('隐藏'),
          ),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(chapterDisplayMode: value),
        ),
      ),
      if (includeMediaOptions) ...[
        ..._refreshRateTiles(context),
        ..._movieAudioTiles(),
      ],
      if (isWindowsDesktop) ...[
        CoveSettingsSwitchTile(
          icon: Icons.brightness_high_outlined,
          title: context.l10n.text('HDR 视频字幕提亮'),
          subtitle: context.l10n.text('仅 Windows MPV 的 gpu-next 渲染器生效'),
          value: ui.hdrSubtitleBrightnessEnabled,
          onChanged: (value) => preferences.setPlayerUiPreferences(
            ui.copyWith(hdrSubtitleBrightnessEnabled: value),
          ),
        ),
        if (ui.hdrSubtitleBrightnessEnabled)
          CoveSettingsChoiceTile<int>(
            icon: Icons.light_mode_outlined,
            title: context.l10n.text('HDR 字幕亮度'),
            value: ui.hdrSubtitlePeakNits,
            choices: const [
              CoveSettingsChoice(value: 203, label: '203 尼特'),
              CoveSettingsChoice(value: 300, label: '300 尼特'),
              CoveSettingsChoice(value: 400, label: '400 尼特'),
              CoveSettingsChoice(value: 600, label: '600 尼特'),
              CoveSettingsChoice(value: 1000, label: '1000 尼特'),
            ],
            onSelected: (value) => preferences.setPlayerUiPreferences(
              ui.copyWith(hdrSubtitlePeakNits: value),
            ),
          ),
      ],
    ];
  }
}
