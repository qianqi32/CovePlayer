part of 'player_page.dart';

extension _PlayerPageControlLayout on _PlayerControlLayer {
  Widget _controls(BuildContext context) {
    final text = context.l10n;
    final playerUi = preferences.playerUiPreferences;
    final systemPadding = MediaQuery.paddingOf(context);
    final topInset = playerUi.ignoreSafeArea ? 0.0 : systemPadding.top;
    final bottomInset = playerUi.ignoreSafeArea
        ? 12.0
        : systemPadding.bottom > 4
        ? systemPadding.bottom + 8
        : 12.0;
    return ExcludeFocus(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: CoveMotion.duration(
            context,
            standard: CoveMotion.release,
            reduced: Duration.zero,
          ),
          curve: CoveMotion.feedbackCurve,
          // Keep Tab traversal inside visible player actions in a stable order;
          // hidden controls are already excluded by the outer Focus boundary.
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: onFocusChange,
            child: FocusTraversalGroup(
              policy: WidgetOrderTraversalPolicy(),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final touchLayout =
                      defaultTargetPlatform == TargetPlatform.android;
                  final tabletTouch =
                      touchLayout && CoveCupertinoLayout.isTablet(context);
                  final wide = !touchLayout && constraints.maxWidth >= 1120;
                  final compact = touchLayout || constraints.maxWidth < 720;
                  final showTouchSideRails =
                      touchLayout && constraints.maxWidth >= 640;
                  final referenceTouch =
                      tabletTouch ||
                      (touchLayout &&
                          constraints.maxWidth >= 520 &&
                          constraints.maxWidth > constraints.maxHeight);
                  final cupertinoTouch = _isCupertinoAndroidPlayer(context);
                  final cupertinoReferenceTouch = touchLayout && cupertinoTouch;
                  final item = currentItem;
                  final technicalSummary = _technicalSummaryText(text);
                  final roomy = constraints.maxWidth >= 1240;
                  final stacked = constraints.maxWidth < 760;
                  // PP1:非触控布局的状态徽章分档——中宽度(≥720 且非 wide)
                  // 放左下主控行空位(对齐 Capy 左下信息栏);更窄放不下、
                  // 更宽被详情卡占用,都挂顶部标题旁。每档只显示一处。
                  final showBottomTechnical =
                      !touchLayout &&
                      !wide &&
                      constraints.maxWidth >= 720 &&
                      technicalSummary.isNotEmpty;
                  // PP5:标题槽位复用——有节目条目时优先片头 Logo 图。
                  final Widget programIdentity = item != null
                      ? _PlayerTouchProgramIdentity(
                          item: item,
                          artwork: programDetailArtwork,
                          fallbackTitle: title,
                          onPressed: () => _showCurrentItem(context),
                        )
                      : _PlayerTitleLabel(title: title);
                  final horizontalInset = tabletTouch
                      ? 32.0
                      : cupertinoReferenceTouch
                      ? 16.0
                      : referenceTouch
                      ? (constraints.maxWidth * .07).clamp(24.0, 48.0)
                      : 16.0;
                  final leftInset = cupertinoTouch && !playerUi.ignoreSafeArea
                      ? math.max(horizontalInset, systemPadding.left + 8)
                      : horizontalInset;
                  final rightInset = cupertinoTouch && !playerUi.ignoreSafeArea
                      ? math.max(horizontalInset, systemPadding.right + 8)
                      : horizontalInset;
                  final leftChromeInset = cupertinoReferenceTouch
                      ? math.max(
                          leftInset - 4,
                          playerUi.ignoreSafeArea ? 0.0 : systemPadding.left,
                        )
                      : horizontalInset - 12;
                  final rightChromeInset = cupertinoReferenceTouch
                      ? math.max(
                          rightInset - 4,
                          playerUi.ignoreSafeArea ? 0.0 : systemPadding.right,
                        )
                      : horizontalInset - 12;
                  return Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: tabletTouch
                            ? (constraints.maxHeight * .20).clamp(108.0, 148.0)
                            : referenceTouch
                            ? constraints.maxHeight *
                                  (cupertinoReferenceTouch ? .28 : .19)
                            : isWindowsDesktop
                            ? 168
                            : 112,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  cupertinoReferenceTouch
                                      ? Color(
                                          tabletTouch ? 0x80000000 : 0x99000000,
                                        )
                                      : referenceTouch
                                      ? const Color(0x80000000)
                                      : Color(
                                          isWindowsDesktop
                                              ? 0xEB000000
                                              : 0xB3000000,
                                        ),
                                  Colors.transparent,
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: tabletTouch
                            ? (constraints.maxHeight * .28).clamp(168.0, 220.0)
                            : referenceTouch
                            ? constraints.maxHeight *
                                  (cupertinoReferenceTouch ? .43 : .31)
                            : isWindowsDesktop
                            ? 292
                            : 224,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  cupertinoReferenceTouch
                                      ? Color(
                                          tabletTouch ? 0xA6000000 : 0xC2000000,
                                        )
                                      : referenceTouch
                                      ? const Color(0xB3000000)
                                      : const Color(0xF5000000),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: topInset,
                        left: windowedChrome
                            ? 0
                            : referenceTouch
                            ? leftChromeInset
                            : cupertinoTouch && !playerUi.ignoreSafeArea
                            ? math.max(8.0, systemPadding.left)
                            : 8,
                        right: windowedChrome
                            ? 0
                            : referenceTouch
                            ? rightChromeInset
                            : cupertinoTouch && !playerUi.ignoreSafeArea
                            ? math.max(8.0, systemPadding.right)
                            : 8,
                        child: isWindowsDesktop
                            ? WindowsPlayerChrome(
                                onFullscreen: onToggleWindowFullscreen,
                                title: isLocalPlayback
                                    ? title
                                    : '$title · ${server.displayName}',
                                leading: Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: _PlayerOverlayIconButton(
                                    tooltip: text.text('后台播放'),
                                    icon: Icons.arrow_back_rounded,
                                    size: 40,
                                    surface: false,
                                    onPressed: onBack,
                                  ),
                                ),
                                trailing: [
                                  if (wide)
                                    _PlayerDeviceStatusStrip(
                                      status: deviceStatus,
                                      showNetworkSpeed:
                                          playerUi.showNetworkSpeed,
                                      showBattery: playerUi.showBattery,
                                    ),
                                  if (supportsEngineSwitch)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: _WindowsPlayerEngineBadgeButton(
                                        engineLabel: engineLabel.isEmpty
                                            ? 'MPV'
                                            : engineLabel,
                                        onPressed: () => unawaited(
                                          onTogglePlaybackEngine(context),
                                        ),
                                      ),
                                    ),
                                  _PlayerOverlayIconButton(
                                    key: const ValueKey(
                                      'windows-player-pin-button',
                                    ),
                                    tooltip: text.text(
                                      playerWindowAlwaysOnTop ? '取消置顶' : '窗口置顶',
                                    ),
                                    icon: playerWindowAlwaysOnTop
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    selected: playerWindowAlwaysOnTop,
                                    size: 38,
                                    surface: false,
                                    onPressed: onTogglePlayerWindowAlwaysOnTop,
                                  ),
                                  _PlayerOverlayIconButton(
                                    tooltip: '画面比例',
                                    icon: Icons.aspect_ratio,
                                    onPressed: () =>
                                        _showResizeModePicker(context),
                                  ),
                                  if (isWindowsDesktop &&
                                      (preferences
                                              .playerUiPreferences
                                              .showPipButton &&
                                          supportsPip))
                                    _PlayerOverlayIconButton(
                                      key: const ValueKey(
                                        'windows-player-pip-button',
                                      ),
                                      tooltip: text.text(
                                        desktopPictureInPicture
                                            ? '退出画中画'
                                            : '小窗播放',
                                      ),
                                      icon:
                                          Icons.picture_in_picture_alt_outlined,
                                      selected: desktopPictureInPicture,
                                      onPressed: onPip,
                                    ),
                                ],
                              )
                            : touchLayout
                            ? _buildTouchTopBar(
                                context,
                                item: item,
                                referenceTouch: referenceTouch,
                                cupertinoReferenceTouch:
                                    cupertinoReferenceTouch,
                                showSystemStatus:
                                    playerUi.showClock ||
                                    playerUi.showNetworkSpeed ||
                                    playerUi.showBattery,
                              )
                            : SizedBox(
                                height: 44,
                                child: Row(
                                  children: [
                                    _PlayerOverlayIconButton(
                                      tooltip: text.text('后台播放'),
                                      icon: Icons.arrow_back_rounded,
                                      size: 40,
                                      surface: false,
                                      onPressed: onBack,
                                    ),
                                    const SizedBox(width: 4),
                                    // PP1:非触控布局没有左下信息栏,状态徽章挂在
                                    // 顶部标题旁,仍是控制层内的一行实时摘要。
                                    if (technicalSummary.isNotEmpty &&
                                        (isWindowsDesktop
                                            ? !roomy
                                            : !showBottomTechnical))
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: math.min(
                                            300.0,
                                            constraints.maxWidth * .4,
                                          ),
                                        ),
                                        child: _technicalSummaryLabel(
                                          technicalSummary,
                                        ),
                                      ),
                                    if (technicalSummary.isNotEmpty &&
                                        (isWindowsDesktop
                                            ? !roomy
                                            : !showBottomTechnical))
                                      const SizedBox(width: 10),
                                    Expanded(
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // PP5:非触控布局同样用片头 Logo 替代
                                          // 文字标题(失败回退),徽章挂标题旁。
                                          Flexible(
                                            child: isWindowsDesktop
                                                ? fluent.Tooltip(
                                                    message: title,
                                                    child: programIdentity,
                                                  )
                                                : Tooltip(
                                                    message: title,
                                                    child: programIdentity,
                                                  ),
                                          ),
                                          if (!isLocalPlayback) ...[
                                            const SizedBox(width: 10),
                                            _PlayerSourceBadge(server: server),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (wide)
                                      _PlayerDeviceStatusStrip(
                                        status: deviceStatus,
                                        showNetworkSpeed:
                                            playerUi.showNetworkSpeed,
                                        showBattery: playerUi.showBattery,
                                      ),
                                    if (isWindowsDesktop &&
                                        supportsEngineSwitch)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 8),
                                        child: _WindowsPlayerEngineBadgeButton(
                                          engineLabel: engineLabel.isEmpty
                                              ? 'MPV'
                                              : engineLabel,
                                          onPressed: () => unawaited(
                                            onTogglePlaybackEngine(context),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                      ),
                      if (isWindowsDesktop)
                        Positioned(
                          left: 16,
                          top: 80,
                          bottom: 160,
                          child: Center(
                            child: CoveDesktopGlassPill(
                              onMedia: true,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CinemaButton(
                                    Icons.info_outline,
                                    '媒体信息',
                                    () => _showMediaDrawer(context),
                                  ),
                                  if (playerUi.showScreenshotButton &&
                                      supportsFrameExport)
                                    CinemaButton(
                                      Icons.photo_camera_outlined,
                                      '导出当前帧',
                                      onExportFrame,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      // 服务器来源只在顶部标题区域展示一次。
                      if (cupertinoReferenceTouch && playerUi.showLockButton)
                        Positioned(
                          left: leftChromeInset,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PlayerOverlayIconButton(
                              tooltip: text.text('锁定触控'),
                              glyph: const CovePlayerIcon(
                                CovePlayerGlyph.unlocked,
                              ),
                              onPressed: onToggleControlsLock,
                            ),
                          ),
                        ),
                      if ((showTouchSideRails || referenceTouch) &&
                          !cupertinoReferenceTouch)
                        Positioned(
                          left: referenceTouch ? leftChromeInset : 8,
                          top: referenceTouch ? 0 : 72,
                          bottom: referenceTouch ? 0 : 112,
                          child: Align(
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (playerUi.showLockButton)
                                  _PlayerOverlayIconButton(
                                    tooltip: text.text('锁定触控'),
                                    icon: Icons.lock_open_rounded,
                                    onPressed: onToggleControlsLock,
                                  ),
                                if (!referenceTouch &&
                                    (preferences
                                            .playerUiPreferences
                                            .showScreenshotButton &&
                                        supportsFrameExport))
                                  _PlayerOverlayIconButton(
                                    tooltip: text.text('导出当前帧'),
                                    icon: Icons.photo_camera_outlined,
                                    onPressed: () => unawaited(onExportFrame()),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (cupertinoReferenceTouch)
                        Positioned(
                          right: rightChromeInset,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PlayerOverlayIconButton(
                              tooltip: text.text('画面比例'),
                              glyph: const CovePlayerIcon(
                                CovePlayerGlyph.aspect,
                              ),
                              onPressed: () => _showTouchAspectOverlay(context),
                            ),
                          ),
                        )
                      else if (referenceTouch)
                        Positioned(
                          right: rightChromeInset,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PlayerOverlayIconButton(
                              tooltip: text.text('画面比例'),
                              icon: Icons.aspect_ratio_outlined,
                              surface: true,
                              onPressed: () => _showTouchAspectOverlay(context),
                            ),
                          ),
                        )
                      else if (showTouchSideRails && !referenceTouch)
                        Positioned(
                          right: 8,
                          top: 72,
                          bottom: 112,
                          child: Align(
                            alignment: Alignment.center,
                            child: _buildTouchSpeedRail(context),
                          ),
                        ),
                      if (playerUi.showSeekThumbnail && seekThumbnail != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: bottomInset + (compact ? 154 : 128),
                          child: Center(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x99000000),
                                    blurRadius: 20,
                                    offset: Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Stack(
                                  alignment: Alignment.bottomCenter,
                                  children: [
                                    Image.memory(
                                      seekThumbnail!,
                                      width: tabletTouch
                                          ? 224
                                          : isWindowsDesktop
                                          ? 192
                                          : 160,
                                      height: tabletTouch
                                          ? 126
                                          : isWindowsDesktop
                                          ? 108
                                          : 90,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      semanticLabel:
                                          seekThumbnailPositionMs == null
                                          ? null
                                          : clock(
                                              Duration(
                                                milliseconds:
                                                    seekThumbnailPositionMs!,
                                              ),
                                            ),
                                    ),
                                    if (seekThumbnailPositionMs != null)
                                      Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.72,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          clock(
                                            Duration(
                                              milliseconds:
                                                  seekThumbnailPositionMs!,
                                            ),
                                          ),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: leftInset,
                        right: rightInset,
                        bottom: tabletTouch
                            ? math.max(
                                math.max(bottomInset, 20.0),
                                MediaQuery.viewPaddingOf(context).bottom,
                              )
                            : bottomInset,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (touchLayout) ...[
                              if (cupertinoReferenceTouch)
                                _buildCupertinoTouchBottomBar(
                                  context,
                                  item: item,
                                  technicalSummary: technicalSummary,
                                )
                              else ...[
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _touchMediaTitle(item),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ).copyWith(
                                          fontSize: referenceTouch ? 11 : 18,
                                        ),
                                  ),
                                ),
                                if (technicalSummary.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Builder(
                                      builder: (anchor) => GestureDetector(
                                        onTap:
                                            referenceTouch &&
                                                (preferences
                                                        .playerUiPreferences
                                                        .showQualityVersionButton &&
                                                    mediaSources.length > 1)
                                            ? () =>
                                                  _showTouchMediaSources(anchor)
                                            : null,
                                        child: Text(
                                          technicalSummary,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              const TextStyle(
                                                color: Colors.white70,
                                                fontSize: 12,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ).copyWith(
                                                fontSize: referenceTouch
                                                    ? 9
                                                    : 12,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                _buildTimeline(
                                  context,
                                  referenceTouch: referenceTouch,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    if (cupertinoTouch)
                                      Flexible(
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: _buildTransportControls(
                                            context,
                                          ),
                                        ),
                                      )
                                    else
                                      _buildTransportControls(
                                        context,
                                        includeEpisodeNavigation:
                                            showTouchSideRails ||
                                            referenceTouch,
                                        referenceTouch: referenceTouch,
                                      ),
                                    if (!cupertinoTouch) const Spacer(),
                                    if (cupertinoTouch)
                                      Expanded(
                                        child: Align(
                                          alignment: Alignment.centerRight,
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: _buildUtilityControls(
                                              context,
                                              wide: false,
                                              touchLayout: true,
                                              touchSideRails:
                                                  showTouchSideRails,
                                              referenceTouch: referenceTouch,
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      _buildUtilityControls(
                                        context,
                                        wide: false,
                                        touchLayout: true,
                                        touchSideRails: showTouchSideRails,
                                        referenceTouch: referenceTouch,
                                      ),
                                  ],
                                ),
                              ],
                            ] else if (isWindowsDesktop) ...[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: CoveDesktopGlassPill(
                                  onMedia: true,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    technicalSummary.isEmpty
                                        ? engineLabel
                                        : technicalSummary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                              _buildTimeline(context),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: SizedBox(
                                  height: stacked ? 104 : 72,
                                  child: Flex(
                                    direction: stacked
                                        ? Axis.vertical
                                        : Axis.horizontal,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      _buildTransportControls(context),
                                      Expanded(
                                        child: Align(
                                          alignment: stacked
                                              ? Alignment.center
                                              : Alignment.centerRight,
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            reverse: true,
                                            child: _buildUtilityControls(
                                              context,
                                              wide: wide,
                                              touchLayout: false,
                                              touchSideRails: false,
                                              includeMediaInfoIcon: !roomy,
                                              inlineVolume:
                                                  constraints.maxWidth >= 880,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ] else
                              SizedBox(
                                height: 64,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (wide && item != null)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: SizedBox(
                                          width: 320,
                                          child: _PlayerProgramDetailsButton(
                                            item: item,
                                            artwork: programDetailArtwork,
                                            onPressed: () =>
                                                _showCurrentItem(context),
                                          ),
                                        ),
                                      ),
                                    // PP1:中宽度非触控布局,状态徽章占左下空位,
                                    // 限宽避免碰到居中的主控按钮。
                                    if (showBottomTechnical)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth:
                                                (constraints.maxWidth - 32) *
                                                .28,
                                          ),
                                          child: _technicalSummaryLabel(
                                            technicalSummary,
                                          ),
                                        ),
                                      ),
                                    _buildTransportControls(context),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: _buildUtilityControls(
                                        context,
                                        wide: wide,
                                        touchLayout: false,
                                        touchSideRails: false,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (!touchLayout && !isWindowsDesktop) ...[
                              const SizedBox(height: 2),
                              _buildTimeline(context),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
