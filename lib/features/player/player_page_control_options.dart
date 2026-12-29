part of 'player_page.dart';

const _referenceSpeedPresets = <double>[
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  2.5,
  3.0,
  4.0,
  6.0,
  8.0,
];

extension _PlayerControlLayerOptions on _PlayerControlLayer {
  Future<void> _showTouchPlaybackMenu(
    BuildContext anchorContext, {
    bool includeMediaActions = false,
  }) => _withControlPanel(() async {
    final position = _playerMenuPosition(anchorContext);
    if (position == null) return;
    final appleTouch = _isCupertinoAndroidPlayer(anchorContext);
    final selected = await _showPlayerTouchMenu<String>(
      context: anchorContext,
      position: position,
      constraints: appleTouch
          ? BoxConstraints(
              minWidth: 170,
              maxWidth: 220,
              maxHeight: MediaQuery.sizeOf(anchorContext).height * .76,
            )
          : const BoxConstraints(minWidth: 140, maxWidth: 190),
      builder: (menuContext) {
        final contents = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (includeMediaActions)
              for (final action in [
                if (!isLocalPlayback &&
                    (preferences.playerUiPreferences.showQualityVersionButton &&
                        mediaSources.length > 1))
                  ('versions', CupertinoIcons.square_stack_3d_up, '播放版本'),
                if (!isLocalPlayback &&
                    (preferences
                            .playerUiPreferences
                            .showCrossServerSourceButton &&
                        supportsOtherSources))
                  ('sources', CupertinoIcons.globe, '其他服务器版本'),
                ('skip', CupertinoIcons.forward_end, '跳过片头/片尾'),
              ])
                CoveCupertinoGlassMenuRow(
                  onPressed: () => Navigator.of(menuContext).pop(action.$1),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(action.$2, color: Colors.white, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            anchorContext.l10n.text(action.$3),
                            style: _playerTouchMenuLabel(menuContext),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            if (supportsEngineSwitch) ...[
              CoveCupertinoGlassMenuRow(
                onPressed: () => Navigator.of(menuContext).pop('engine'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.settings_outlined,
                        color: Colors.white,
                        size: appleTouch ? 20 : 16,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              anchorContext.l10n.text('播放内核'),
                              style: appleTouch
                                  ? _playerTouchMenuLabel(menuContext)
                                  : const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '当前：${_playerEngineDisplayName(inspectorSnapshot.engine)}',
                              style: appleTouch
                                  ? CoveTextStyle.footnote
                                        .of(menuContext)
                                        .copyWith(color: Colors.white70)
                                  : const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 10,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const CoveCupertinoMenuDivider(),
            ],
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('osd'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 16,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        anchorContext.l10n.text('OSD 信息'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('settings'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 16,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        anchorContext.l10n.text('播放设置'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('advanced'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      color: Colors.white,
                      size: appleTouch ? 20 : 16,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        anchorContext.l10n.text('更多播放选项'),
                        style: appleTouch
                            ? _playerTouchMenuLabel(menuContext)
                            : const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
        return appleTouch ? SingleChildScrollView(child: contents) : contents;
      },
    );
    if (!anchorContext.mounted) return;
    switch (selected) {
      case 'versions':
        await _showTouchMediaSources(anchorContext);
      case 'sources':
        onShowOtherSources();
      case 'skip':
        await _showTouchSkipMenu(anchorContext);
      case 'engine':
        await onTogglePlaybackEngine(anchorContext);
      case 'osd':
        await onShowPlaybackInformation(anchorContext);
      case 'settings':
        await _showTouchPlaybackSettings(anchorContext);
      case 'advanced':
        await _showTouchAdvancedMenu(anchorContext);
    }
  });

  Future<void> _updateTouchPlaybackSettings(
    BuildContext context,
    PlayerUiPreferences Function(PlayerUiPreferences) update,
  ) async {
    try {
      await preferences.setPlayerUiPreferences(
        update(preferences.playerUiPreferences),
      );
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('播放设置保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _showTouchPlaybackSettings(BuildContext context) {
    var currentBehavior = completionBehavior;
    return _withControlPanel(
      () => _showPlayerPanel<void>(
        context,
        builder: (panelContext) => StatefulBuilder(
          builder: (panelContext, updatePanel) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) {
              final ui = preferences.playerUiPreferences;
              Widget toggle(
                String label,
                IconData icon,
                bool value,
                PlayerUiPreferences Function(PlayerUiPreferences) update,
              ) {
                void change() => unawaited(
                  _updateTouchPlaybackSettings(panelContext, update),
                );
                return _PlayerOverlayPanelAction(
                  icon: icon,
                  label: panelContext.l10n.text(label),
                  onTap: change,
                  trailing: _isCupertinoAndroidPlayer(panelContext)
                      ? CoveCupertinoSwitch(
                          value: value,
                          label: panelContext.l10n.text(label),
                          onChanged: (_) => change(),
                        )
                      : Switch(value: value, onChanged: (_) => change()),
                );
              }

              final chapterLabel = switch (ui.chapterDisplayMode) {
                PlayerChapterDisplayMode.full => '完整章节',
                PlayerChapterDisplayMode.markersOnly => '仅时间轴标记',
                PlayerChapterDisplayMode.hidden => '隐藏',
              };
              return _PlayerOverlayPanel(
                title: panelContext.l10n.text('播放设置'),
                children: [
                  _PlayerOverlayPanelAction(
                    icon: Icons.repeat_rounded,
                    label: panelContext.l10n.text('播放完成后'),
                    detail: _completionLabel(
                      panelContext.l10n,
                      currentBehavior,
                    ),
                    onTap: () => unawaited(
                      _showCompletionPicker(
                        panelContext,
                        currentBehavior: currentBehavior,
                        onSelected: (value) =>
                            updatePanel(() => currentBehavior = value),
                      ),
                    ),
                  ),
                  toggle(
                    '显示中央播放按钮',
                    Icons.play_circle_outline_rounded,
                    ui.showCenterPlayButton,
                    (value) => value.copyWith(
                      showCenterPlayButton: !value.showCenterPlayButton,
                    ),
                  ),
                  toggle(
                    '显示快退和快进按钮',
                    Icons.replay_rounded,
                    ui.showSeekButtons,
                    (value) =>
                        value.copyWith(showSeekButtons: !value.showSeekButtons),
                  ),
                  if (ui.showSeekButtons) ...[
                    _PlayerOverlayPanelAction(
                      icon: Icons.replay_rounded,
                      label: panelContext.l10n.text('快退秒数'),
                      detail:
                          '${ui.rewindSeconds} ${panelContext.l10n.text('秒')}',
                      onTap: () => unawaited(
                        _showTouchSeekStepPicker(panelContext, backward: true),
                      ),
                    ),
                    _PlayerOverlayPanelAction(
                      icon: Icons.forward_rounded,
                      label: panelContext.l10n.text('快进秒数'),
                      detail:
                          '${ui.forwardSeconds} ${panelContext.l10n.text('秒')}',
                      onTap: () => unawaited(
                        _showTouchSeekStepPicker(panelContext, backward: false),
                      ),
                    ),
                  ],
                  toggle(
                    '显示时间',
                    Icons.schedule_outlined,
                    ui.showClock,
                    (value) => value.copyWith(showClock: !value.showClock),
                  ),
                  toggle(
                    '显示缓冲速度',
                    Icons.network_check_outlined,
                    ui.showNetworkSpeed,
                    (value) => value.copyWith(
                      showNetworkSpeed: !value.showNetworkSpeed,
                    ),
                  ),
                  toggle(
                    '显示电量',
                    Icons.battery_std_outlined,
                    ui.showBattery,
                    (value) => value.copyWith(showBattery: !value.showBattery),
                  ),
                  toggle(
                    '忽略安全区域',
                    Icons.fullscreen_outlined,
                    ui.ignoreSafeArea,
                    (value) =>
                        value.copyWith(ignoreSafeArea: !value.ignoreSafeArea),
                  ),
                  toggle(
                    '进度缩略图',
                    Icons.image_search_outlined,
                    ui.showSeekThumbnail,
                    (value) => value.copyWith(
                      showSeekThumbnail: !value.showSeekThumbnail,
                    ),
                  ),
                  _PlayerOverlayPanelAction(
                    icon: Icons.bookmarks_outlined,
                    label: panelContext.l10n.text('章节显示'),
                    detail: panelContext.l10n.text(chapterLabel),
                    onTap: () =>
                        unawaited(_showTouchChapterDisplayPicker(panelContext)),
                  ),
                  _PlayerOverlayPanelAction(
                    icon: Icons.restart_alt_rounded,
                    label: panelContext.l10n.text('重置播放界面显示'),
                    detail: panelContext.l10n.text('仅恢复本页的显示开关与章节显示'),
                    onTap: () => unawaited(
                      _updateTouchPlaybackSettings(panelContext, (value) {
                        const defaults = PlayerUiPreferences();
                        return value.copyWith(
                          showCenterPlayButton: defaults.showCenterPlayButton,
                          showSeekButtons: defaults.showSeekButtons,
                          showClock: defaults.showClock,
                          showNetworkSpeed: defaults.showNetworkSpeed,
                          showBattery: defaults.showBattery,
                          ignoreSafeArea: defaults.ignoreSafeArea,
                          showSeekThumbnail: defaults.showSeekThumbnail,
                          chapterDisplayMode: defaults.chapterDisplayMode,
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _showTouchChapterDisplayPicker(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) => _PlayerOverlayPanel(
              title: panelContext.l10n.text('章节显示'),
              children: [
                for (final mode in PlayerChapterDisplayMode.values)
                  _PlayerOverlayPanelAction(
                    label: panelContext.l10n.text(switch (mode) {
                      PlayerChapterDisplayMode.full => '完整章节',
                      PlayerChapterDisplayMode.markersOnly => '仅时间轴标记',
                      PlayerChapterDisplayMode.hidden => '隐藏',
                    }),
                    selected:
                        preferences.playerUiPreferences.chapterDisplayMode ==
                        mode,
                    onTap: () => unawaited(
                      _updateTouchPlaybackSettings(
                        panelContext,
                        (value) => value.copyWith(chapterDisplayMode: mode),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

  Future<void> _showTouchSeekStepPicker(
    BuildContext context, {
    required bool backward,
  }) async {
    final seconds = await showSeekStepPicker(
      context,
      title: context.l10n.text(backward ? '快退秒数' : '快进秒数'),
      value: backward
          ? preferences.playerUiPreferences.rewindSeconds
          : preferences.playerUiPreferences.forwardSeconds,
    );
    if (seconds == null || !context.mounted) return;
    await _updateTouchPlaybackSettings(
      context,
      (value) => backward
          ? value.copyWith(rewindSeconds: seconds)
          : value.copyWith(forwardSeconds: seconds),
    );
  }

  Future<void> _showTouchAdvancedMenu(BuildContext context) async {
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final actions = _moreActions(
      context,
      supportsAnime4k: supportsAnime4k,
      anime4kPlan: anime4kPlan,
      onApplyAnime4kPlan: onApplyAnime4kPlan,
      onRuntimeAnime4kFailure: onRuntimeAnime4kFailure,
      includeEpisodeNavigation: true,
      includeAudio: false,
      includeSpeed: false,
      includeResizeMode: false,
      includeControlsLock: false,
      includeFrameExport:
          (preferences.playerUiPreferences.showScreenshotButton &&
          supportsFrameExport),
      includeOrientationLock: true,
      supportsCast: supportsCast,
      onCast: onCast,
    );
    final selected = await _showPlayerTouchMenu<CoveMenuAction>(
      context: context,
      position:
          _playerMenuPosition(context) ??
          RelativeRect.fromLTRB(
            MediaQuery.sizeOf(context).width - 200,
            64,
            12,
            0,
          ),
      constraints: BoxConstraints(
        minWidth: 180,
        maxWidth: 260,
        maxHeight: MediaQuery.sizeOf(context).height * .75,
      ),
      builder: (menuContext) {
        final contents = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in actions)
              CoveCupertinoGlassMenuRow(
                enabled: action.onPressed != null,
                onPressed: action.onPressed == null
                    ? null
                    : () => Navigator.of(menuContext).pop(action),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      if (action.icon != null) ...[
                        if (appleTouch &&
                            action.icon == Icons.photo_camera_outlined)
                          const CovePlayerIcon(
                            CovePlayerGlyph.camera,
                            color: Colors.white,
                            size: 20,
                          )
                        else
                          Icon(
                            action.icon,
                            color: appleTouch ? Colors.white : Colors.white70,
                            size: appleTouch ? 20 : 18,
                          ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          action.label,
                          style: appleTouch
                              ? _playerTouchMenuLabel(menuContext)
                              : const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
        return appleTouch ? SingleChildScrollView(child: contents) : contents;
      },
    );
    if (context.mounted) selected?.onPressed?.call();
  }

  List<CoveMenuAction> _moreActions(
    BuildContext context, {
    bool supportsAnime4k = false,
    Anime4kPlan? anime4kPlan,
    Future<void> Function(Anime4kPlan)? onApplyAnime4kPlan,
    VoidCallback? onRuntimeAnime4kFailure,
    required bool includeEpisodeNavigation,
    required bool includeAudio,
    required bool includeSpeed,
    required bool includeResizeMode,
    required bool includeControlsLock,
    required bool includeFrameExport,
    required bool includeOrientationLock,
    required bool supportsCast,
    required Future<void> Function() onCast,
  }) {
    final text = context.l10n;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final selectedSource = mediaSources
        .where((source) => source.id == selectedMediaSourceId)
        .map((source) => source.label)
        .firstOrNull;
    final subtitleModeLabel = switch (subtitleMode) {
      PlaybackSubtitleMode.automatic => text.text('自动'),
      PlaybackSubtitleMode.external => text.text('外挂字幕'),
      PlaybackSubtitleMode.burn => text.text('烧录到视频'),
    };
    final resizeModeLabel = switch (resizeMode) {
      'fill' => text.text('填充'),
      'stretch' => text.text('拉伸'),
      'original' => text.text('原始比例'),
      _ => text.text('适应'),
    };
    return [
      if (!supportsAnime4k)
        const CoveMenuAction(
          label: '画质增强 · 仅 MPV 支持',
          icon: Icons.auto_fix_high_outlined,
          onPressed: null,
        ),
      if (supportsAnime4k)
        CoveMenuAction(
          label:
              '${text.text('画质增强')}: ${_anime4kModeLabel(context, anime4kPlan?.effectiveMode ?? Anime4kMode.off)}',
          icon: Icons.auto_fix_high_outlined,
          selected: anime4kPlan?.isEnabled == true,
          separatorBefore: true,
          onPressed: onApplyAnime4kPlan == null
              ? null
              : () => unawaited(_showRuntimeAnime4kPicker(context)),
        ),
      if (includeEpisodeNavigation && hasPrevious)
        CoveMenuAction(
          label: text.text('上一集'),
          icon: Icons.skip_previous_rounded,
          onPressed: () => unawaited(onPrevious()),
        ),
      if (includeEpisodeNavigation && hasNext)
        CoveMenuAction(
          label: text.text('下一集'),
          icon: Icons.skip_next_rounded,
          onPressed: () => unawaited(onNext()),
        ),
      if (isWindowsDesktop)
        CoveMenuAction(
          label: text.text('更多字幕与双语设置'),
          icon: Icons.subtitles_outlined,
          onPressed: () => unawaited(_showSubtitlePanel(context)),
        ),
      if (includeAudio && audioTracks.isNotEmpty)
        CoveMenuAction(
          label: text.text('音轨'),
          icon: Icons.audiotrack_rounded,
          onPressed: () => _showTrackPicker(
            context,
            icon: Icons.audiotrack_rounded,
            title: text.text('音轨'),
            currentTracks: currentAudioTracks,
            allowNone: false,
            onSelect: onSelectAudio,
          ),
        ),
      if (!isLocalPlayback &&
          (preferences.playerUiPreferences.showQualityVersionButton &&
              mediaSources.length > 1))
        CoveMenuAction(
          label: selectedSource == null
              ? text.text('播放版本')
              : '${text.text('播放版本')}: $selectedSource',
          icon: Icons.video_library_outlined,
          onPressed: () => unawaited(
            isWindowsDesktop
                ? _showMediaSourcePicker(context)
                : _showTouchMediaSources(context),
          ),
        ),
      if ((preferences.playerUiPreferences.showCrossServerSourceButton &&
          supportsOtherSources))
        CoveMenuAction(
          label: text.text('其他服务器版本'),
          icon: Icons.video_library_outlined,
          onPressed: onShowOtherSources,
        ),
      if (onShowPlaybackRoutes != null)
        CoveMenuAction(
          label: text.text('播放线路'),
          icon: Icons.alt_route_rounded,
          onPressed: onShowPlaybackRoutes,
        ),
      if (!isLocalPlayback)
        CoveMenuAction(
          label:
              '${text.text('码率上限')}: ${sessionMaxStreamingBitrateMbps == null ? text.text('自动') : '$sessionMaxStreamingBitrateMbps Mbps'}',
          icon: Icons.speed_outlined,
          onPressed: () => unawaited(_showBitratePicker(context)),
        ),
      if (supportsSubtitleBurn)
        CoveMenuAction(
          label: '${text.text('字幕烧录')}: $subtitleModeLabel',
          icon: Icons.local_fire_department_outlined,
          onPressed: () => unawaited(_showSubtitleModePicker(context)),
        ),
      if (includeSpeed)
        CoveMenuAction(
          label: '${text.text('播放速度')}: ${_speedLabel(speed)}',
          icon: Icons.speed_rounded,
          onPressed: () => unawaited(_showSpeedPicker(context)),
        ),
      if (includeResizeMode)
        CoveMenuAction(
          label: '${text.text('画面比例')}: $resizeModeLabel',
          icon: Icons.aspect_ratio_rounded,
          onPressed: () => unawaited(_showResizeModePicker(context)),
        ),
      if (supportsDynamicBlackBarCrop && onToggleDynamicBlackBarCrop != null)
        CoveMenuAction(
          label: text.text('动态去黑边'),
          icon: Icons.crop_rounded,
          selected: dynamicBlackBarCropEnabled,
          onPressed: () => unawaited(onToggleDynamicBlackBarCrop!()),
        ),
      if (supportsFrameStep) ...[
        CoveMenuAction(
          label: text.text('后退一帧'),
          icon: Icons.keyboard_double_arrow_left_rounded,
          onPressed: () => unawaited(onFrameStepBackward()),
        ),
        CoveMenuAction(
          label: text.text('前进一帧'),
          icon: Icons.keyboard_double_arrow_right_rounded,
          onPressed: () => unawaited(onFrameStepForward()),
        ),
      ],
      if (chapters.isNotEmpty)
        CoveMenuAction(
          label: text.format('{count} 个章节', {'count': chapters.length}),
          icon: Icons.format_list_numbered_rounded,
          onPressed: () => unawaited(onShowChapters()),
        ),
      if (hasTimeline)
        CoveMenuAction(
          label: text.text('时间轴'),
          icon: Icons.manage_search_outlined,
          onPressed: () => unawaited(onShowTimeline()),
        ),
      CoveMenuAction(
        label: '${text.text('播放完成后')}: ${_completionLabel(text)}',
        icon: switch (completionBehavior) {
          _CompletionBehavior.stop => Icons.stop_circle_outlined,
          _CompletionBehavior.next => Icons.skip_next_rounded,
          _CompletionBehavior.repeatOne => Icons.repeat_one_rounded,
          _CompletionBehavior.repeatAll => Icons.repeat_rounded,
        },
        onPressed: () => unawaited(_showCompletionPicker(context)),
      ),
      if (includeControlsLock && preferences.playerUiPreferences.showLockButton)
        CoveMenuAction(
          label: text.text('锁定触控'),
          icon: controlsLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
          selected: controlsLocked,
          separatorBefore: true,
          onPressed: onToggleControlsLock,
        ),
      if (supportsCast)
        CoveMenuAction(
          label: text.text('投屏'),
          icon: Icons.cast_rounded,
          separatorBefore: true,
          onPressed: () => unawaited(onCast()),
        ),
      if ((preferences.playerUiPreferences.showPipButton && supportsPip))
        CoveMenuAction(
          label: text.text('画中画'),
          icon: Icons.picture_in_picture_alt_outlined,
          selected: desktopPictureInPicture,
          onPressed: onPip,
        ),
      if (supportsDetachedWindow)
        CoveMenuAction(
          label: text.text(detachedWindow ? '返回主窗口' : '独立播放窗口'),
          icon: detachedWindow
              ? Icons.call_merge_rounded
              : Icons.open_in_new_rounded,
          selected: detachedWindow,
          onPressed: onToggleDetachedWindow,
        ),
      if (isWindowsDesktop && onToggleDimSecondaryDisplays != null)
        CoveMenuAction(
          label: text.text('全屏时遮黑副屏'),
          icon: Icons.contrast_rounded,
          selected: dimSecondaryDisplays,
          onPressed: () => unawaited(onToggleDimSecondaryDisplays!()),
        ),
      if ((preferences.playerUiPreferences.showRotationButton &&
          supportsOrientationLock))
        CoveMenuAction(
          label: text.text(isLandscape ? '切换竖屏' : '切换横屏'),
          icon: isLandscape
              ? Icons.stay_current_portrait_outlined
              : Icons.stay_current_landscape_outlined,
          onPressed: () => onOrientationAction(
            isLandscape
                ? PlayerScreenOrientation.portrait
                : PlayerScreenOrientation.landscape,
          ),
        ),
      if (includeOrientationLock &&
          (preferences.playerUiPreferences.showRotationButton &&
              supportsOrientationLock))
        CoveMenuAction(
          label: text.text('锁定横屏'),
          icon: orientationLocked
              ? Icons.screen_lock_rotation
              : Icons.screen_rotation_outlined,
          selected: orientationLocked,
          onPressed: () => onOrientationAction(null),
        ),
      if (supportsEngineSwitch)
        CoveMenuAction(
          label: engineLabel.isEmpty
              ? text.text('播放内核')
              : '${text.text('播放内核')}: $engineLabel',
          icon: Icons.swap_horiz_rounded,
          separatorBefore: true,
          onPressed: () => unawaited(
            _withControlPanel(() => onTogglePlaybackEngine(context)),
          ),
        ),
      CoveMenuAction(
        label: text.text('播放信息'),
        icon: Icons.memory_outlined,
        separatorBefore: !supportsEngineSwitch,
        selected: playbackStatisticsVisible,
        onPressed: onTogglePlaybackStatistics,
      ),
      if (includeFrameExport &&
          (preferences.playerUiPreferences.showScreenshotButton &&
              supportsFrameExport))
        CoveMenuAction(
          label: text.text('导出当前帧'),
          icon: Icons.photo_camera_outlined,
          onPressed: () => unawaited(onExportFrame()),
        ),
      if (supportsExternalMpv)
        CoveMenuAction(
          label: text.text('在 mpv 中继续播放'),
          icon: Icons.open_in_new_rounded,
          onPressed: () => unawaited(onContinueInExternalMpv()),
        ),
      if (onWatchTogether case final open?)
        CoveMenuAction(
          label: '一起看',
          icon: Icons.groups_outlined,
          onPressed: () => unawaited(open()),
        ),
      CoveMenuAction(
        label: text.text('睡眠定时'),
        icon: Icons.timer_outlined,
        onPressed: () => unawaited(onShowSleepTimer()),
      ),
      CoveMenuAction(
        label: text.text('快捷键'),
        icon: Icons.keyboard_outlined,
        onPressed: () => unawaited(onShowShortcuts()),
      ),
    ];
  }
}

class _PlayerAspectSliderThumb extends SliderComponentShape {
  const _PlayerAspectSliderThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(4, 32);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final bar = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 4, height: 32),
      const Radius.circular(2),
    );
    context.canvas.drawRRect(
      bar,
      Paint()..color = sliderTheme.thumbColor ?? const Color(0xFF2995F5),
    );
  }
}
