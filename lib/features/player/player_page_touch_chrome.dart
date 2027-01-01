part of 'player_page.dart';

extension _PlayerPageTouchChrome on _PlayerControlLayer {
  Widget _buildCupertinoTouchBottomBar(
    BuildContext context, {
    required MediaItem? item,
    required String technicalSummary,
  }) {
    const shadow = [Shadow(color: Colors.black87, blurRadius: 6)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (CoveCupertinoLayout.isAndroidPad(context) &&
            item?.seriesName?.trim().isNotEmpty == true)
          Text(
            item!.seriesName!.trim(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.title3
                .of(context, emphasized: true)
                .copyWith(color: Colors.white, shadows: shadow),
          ),
        Text(
          _touchMediaTitle(item),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.callout
              .of(context, emphasized: true)
              .copyWith(color: Colors.white, shadows: shadow),
        ),
        if (technicalSummary.isNotEmpty) ...[
          const SizedBox(height: 4),
          Builder(
            builder: (anchor) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap:
                  (preferences.playerUiPreferences.showQualityVersionButton &&
                      mediaSources.length > 1)
                  ? () => _showTouchMediaSources(anchor)
                  : null,
              child: Semantics(
                button:
                    (preferences.playerUiPreferences.showQualityVersionButton &&
                    mediaSources.length > 1),
                child: Text(
                  technicalSummary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveTextStyle.caption1
                      .of(context)
                      .copyWith(
                        color: Colors.white70,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        shadows: shadow,
                      ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        _buildTimeline(context, referenceTouch: true),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              flex: 3,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _buildTransportControls(
                  context,
                  includeEpisodeNavigation: true,
                  referenceTouch: true,
                  cupertinoReferenceTouch: true,
                ),
              ),
            ),
            Flexible(
              flex: 4,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _cupertinoTools(
                    preferences.playerUiPreferences.bottomTools,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _cupertinoTools(List<PlayerTool> tools) {
    final labels = preferences.playerUiPreferences.toolLabels;
    return [
      for (final tool in tools)
        if (switch (tool) {
          PlayerTool.pip =>
            (preferences.playerUiPreferences.showPipButton && supportsPip),
          PlayerTool.rotate =>
            (preferences.playerUiPreferences.showRotationButton &&
                supportsOrientationLock),
          PlayerTool.next =>
            preferences.playerUiPreferences.showNextEpisodeButton && hasNext,
          PlayerTool.danmaku =>
            preferences.playerUiPreferences.showDanmakuButton,
          PlayerTool.audio => audioTracks.isNotEmpty,
          PlayerTool.queue => hasQueue,
          PlayerTool.engine => supportsEngineSwitch,
          PlayerTool.sources =>
            (preferences.playerUiPreferences.showQualityVersionButton &&
                mediaSources.length > 1),
          _ => true,
        })
          Builder(
            builder: (anchor) {
              final label = anchor.l10n.text(tool.label);
              final VoidCallback action = switch (tool) {
                PlayerTool.pip => onPip,
                PlayerTool.rotate => () => onOrientationAction(
                  MediaQuery.orientationOf(anchor) == Orientation.portrait
                      ? PlayerScreenOrientation.landscape
                      : PlayerScreenOrientation.portrait,
                ),
                PlayerTool.next => onNext,
                PlayerTool.queue => onShowQueue,
                PlayerTool.speed => () => _showTouchSpeedMenu(anchor),
                PlayerTool.danmaku => () => _showTouchDanmakuMenu(anchor),
                PlayerTool.engine => () => onTogglePlaybackEngine(anchor),
                PlayerTool.sources => () => _showTouchMediaSources(anchor),
                PlayerTool.info => () => onShowPlaybackInformation(anchor),
                PlayerTool.timer => onShowSleepTimer,
                PlayerTool.skip => () => _showTouchSkipMenu(anchor),
                PlayerTool.audio => () => _showTrackPicker(
                  anchor,
                  anchored: true,
                  icon: CupertinoIcons.speaker_2,
                  title: label,
                  currentTracks: currentAudioTracks,
                  allowNone: false,
                  onSelect: onSelectAudio,
                ),
                PlayerTool.tracks => () => _showTrackPicker(
                  anchor,
                  anchored: true,
                  icon: CupertinoIcons.captions_bubble,
                  title: label,
                  currentTracks: currentSubtitleTracks,
                  allowNone: true,
                  onSelect: onSelectSubtitle,
                  includeSubtitleActions: true,
                  includeAudio: false,
                ),
              };
              final speedTool = tool == PlayerTool.speed;
              final selected =
                  tool == PlayerTool.tracks &&
                  subtitleTracks.any((track) => track.selected);
              return _PlayerOverlayIconButton(
                tooltip: label,
                label: labels && !speedTool ? label : null,
                labelFontSize: 13,
                glyph: playerToolIcon(
                  tool,
                  speed: speed,
                  danmakuVisible: danmakuVisible,
                ),
                selected: selected,
                onPressed: action,
              );
            },
          ),
    ];
  }

  PlaybackMediaSource? get _badgeSource =>
      mediaSources
          .where((entry) => entry.id == selectedMediaSourceId)
          .firstOrNull ??
      (mediaSources.length == 1 ? mediaSources.single : null);

  bool get _showPlayingBadges =>
      BadgeCatalog.shared.enabled &&
      preferences.playerUiPreferences.playerBadges &&
      BadgeCatalog.shared.match(_badgeSource, inspectorSnapshot).isNotEmpty;

  Widget _playingBadges(BuildContext context) => MediaBadgeStrip(
    source: _badgeSource,
    snapshot: inspectorSnapshot,
    fallback: const SizedBox.shrink(),
    onDark: true,
    height: 17,
  );

  Widget _buildTouchTopBar(
    BuildContext context, {
    required MediaItem? item,
    required bool showSystemStatus,
    required bool referenceTouch,
    required bool cupertinoReferenceTouch,
  }) {
    if (cupertinoReferenceTouch) {
      return _buildCupertinoTouchTopBar(
        context,
        item: item,
        showSystemStatus: showSystemStatus,
      );
    }
    final text = context.l10n;
    final now = DateTime.now();
    final timeLabel =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final cupertinoTouch = _isCupertinoAndroidPlayer(context);
    final showSourceBelowTitle =
        cupertinoTouch &&
        !isLocalPlayback &&
        server.displayName.trim().isNotEmpty;
    final statusHeight = cupertinoReferenceTouch
        ? math.max(14.0, MediaQuery.textScalerOf(context).scale(11) * 1.25)
        : referenceTouch
        ? 12.0
        : 24.0;
    final actionHeight = cupertinoReferenceTouch
        ? 44.0
        : referenceTouch
        ? 40.0
        : 44.0;
    return SizedBox(
      height: showSourceBelowTitle || _showPlayingBadges
          ? null
          : showSystemStatus
          ? statusHeight + actionHeight
          : cupertinoReferenceTouch
          ? actionHeight
          : 44.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSystemStatus)
            SizedBox(
              height: statusHeight,
              child: Row(
                children: [
                  if (preferences.playerUiPreferences.showClock)
                    Text(
                      timeLabel,
                      style: _PlayerStatusTextStyle(
                        fontSize: cupertinoReferenceTouch
                            ? 11
                            : referenceTouch
                            ? 10
                            : 12,
                      ),
                    ),
                  const Spacer(),
                  _PlayerDeviceStatusStrip(
                    status: deviceStatus,
                    compact: true,
                    showNetworkSpeed:
                        preferences.playerUiPreferences.showNetworkSpeed,
                    showBattery: preferences.playerUiPreferences.showBattery,
                  ),
                ],
              ),
            ),
          SizedBox(
            height: actionHeight,
            child: Row(
              children: [
                _PlayerOverlayIconButton(
                  tooltip: text.text('后台播放'),
                  icon: referenceTouch
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  size: 40,
                  surface: false,
                  onPressed: onBack,
                ),
                if (cupertinoReferenceTouch)
                  _PlayerOverlayIconButton(
                    tooltip: text.text('画面比例'),
                    icon: Icons.aspect_ratio_outlined,
                    onPressed: () => _showTouchAspectOverlay(context),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 片头 Logo 加载失败时回退文字;来源保留真实服务器名。
                        Flexible(
                          child: item != null
                              ? _PlayerTouchProgramIdentity(
                                  item: item,
                                  artwork: programDetailArtwork,
                                  fallbackTitle:
                                      cupertinoTouch &&
                                          item.seriesName?.trim().isNotEmpty ==
                                              true
                                      ? item.seriesName!.trim()
                                      : title,
                                  onPressed: () => _showCurrentItem(context),
                                )
                              : _PlayerTitleLabel(title: title),
                        ),
                        if (!isLocalPlayback && !cupertinoTouch) ...[
                          const SizedBox(width: 8),
                          _PlayerSourceBadge(
                            server: server,
                            compact: referenceTouch,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (referenceTouch) ...[
                  if ((preferences.playerUiPreferences.showPipButton &&
                      supportsPip))
                    _PlayerOverlayIconButton(
                      tooltip: text.text('画中画'),
                      icon: Icons.picture_in_picture_alt_outlined,
                      onPressed: onPip,
                    ),
                  Builder(
                    builder: (anchorContext) => _PlayerOverlayIconButton(
                      tooltip: text.text('跳过片头/片尾'),
                      icon: Icons.bolt_outlined,
                      onPressed: () =>
                          unawaited(_showTouchSkipMenu(anchorContext)),
                    ),
                  ),
                  if (preferences.playerUiPreferences.showDanmakuButton)
                    Builder(
                      builder: (anchorContext) => _PlayerOverlayIconButton(
                        tooltip: text.text('弹幕'),
                        glyph: _PlayerDanmakuGlyph(enabled: danmakuVisible),
                        selected: danmakuVisible,
                        onPressed: () =>
                            unawaited(_showTouchDanmakuMenu(anchorContext)),
                      ),
                    ),
                ],
                if ((preferences.playerUiPreferences.showRotationButton &&
                    supportsOrientationLock))
                  _PlayerOverlayIconButton(
                    tooltip: text.text(referenceTouch ? '切换竖屏' : '锁定横屏'),
                    icon: referenceTouch
                        ? Icons.open_in_full_rounded
                        : orientationLocked
                        ? Icons.screen_lock_rotation
                        : Icons.screen_rotation_outlined,
                    selected: !referenceTouch && orientationLocked,
                    size: 40,
                    surface: false,
                    onPressed: () => onOrientationAction(
                      referenceTouch ? PlayerScreenOrientation.portrait : null,
                    ),
                  ),
                if (referenceTouch)
                  Builder(
                    builder: (anchorContext) => _PlayerOverlayIconButton(
                      tooltip: text.text('播放设置'),
                      icon: Icons.settings_outlined,
                      onPressed: () =>
                          unawaited(_showTouchPlaybackMenu(anchorContext)),
                      onLongPress: () => unawaited(
                        _withControlPanel(
                          () => _showTouchAdvancedMenu(anchorContext),
                        ),
                      ),
                    ),
                  )
                else
                  _buildMoreMenuButton(
                    context,
                    wide: false,
                    touchLayout: true,
                    touchSideRails: showSystemStatus,
                    icon: Icons.more_vert_rounded,
                  ),
              ],
            ),
          ),
          if (_showPlayingBadges)
            Padding(
              padding: const EdgeInsets.only(left: 48, right: 48),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _playingBadges(context),
              ),
            ),
          if (showSourceBelowTitle)
            Padding(
              padding: const EdgeInsets.only(left: 48, top: 3),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _PlayerSourceBadge(server: server, compact: true),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCupertinoTouchTopBar(
    BuildContext context, {
    required MediaItem? item,
    required bool showSystemStatus,
  }) {
    final text = context.l10n;
    final playerUi = preferences.playerUiPreferences;
    final now = DateTime.now();
    final tools = _cupertinoTools(playerUi.topTools);
    final pad = CoveCupertinoLayout.isAndroidPad(context);
    final toolsWidth = math.min(
      tools.length * 44.0,
      MediaQuery.sizeOf(context).width * .42,
    );
    final actions = <Widget>[
      SizedBox(
        width: toolsWidth,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: tools),
        ),
      ),
      Builder(
        builder: (anchorContext) => _PlayerOverlayIconButton(
          tooltip: text.text('播放设置'),
          glyph: const CovePlayerIcon(CovePlayerGlyph.more),
          onPressed: () => unawaited(
            _showTouchPlaybackMenu(anchorContext, includeMediaActions: true),
          ),
          onLongPress: () => unawaited(
            _withControlPanel(() => _showTouchAdvancedMenu(anchorContext)),
          ),
        ),
      ),
    ];
    return SizedBox(
      height: (pad ? 94.0 : 76.0) + (_showPlayingBadges ? 21 : 0),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: toolsWidth + 44,
            top: pad ? 22 : 6,
            child: Row(
              children: [
                _PlayerOverlayIconButton(
                  tooltip: text.text('后台播放'),
                  glyph: const CovePlayerIcon(CovePlayerGlyph.back),
                  onPressed: onBack,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: item != null
                        ? _PlayerTouchProgramIdentity(
                            item: item,
                            artwork: programDetailArtwork,
                            fallbackTitle:
                                item.seriesName?.trim().isNotEmpty == true
                                ? item.seriesName!.trim()
                                : title,
                            onPressed: () => _showCurrentItem(context),
                          )
                        : _PlayerTitleLabel(
                            title: title,
                            compact: true,
                            appleLandscape: true,
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (pad && showSystemStatus && playerUi.showClock)
            Positioned(
              left: 0,
              top: 0,
              child: Text(
                '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                style: const _PlayerStatusTextStyle(fontSize: 13),
              ),
            ),
          if (showSystemStatus)
            Positioned(
              top: 0,
              right: 0,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!pad && playerUi.showClock)
                    Text(
                      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                      style: const _PlayerStatusTextStyle(fontSize: 11),
                    ),
                  _PlayerDeviceStatusStrip(
                    status: deviceStatus,
                    compact: true,
                    textOnly: !pad,
                    showNetworkSpeed: playerUi.showNetworkSpeed,
                    showBattery: playerUi.showBattery,
                  ),
                ],
              ),
            ),
          Positioned(
            top: 24,
            right: 0,
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
          Positioned(
            left: 48,
            right: toolsWidth + 44,
            top: pad ? 68 : 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                if (_showPlayingBadges) _playingBadges(context),
                if (!isLocalPlayback && server.displayName.trim().isNotEmpty)
                  pad
                      ? _PlayerSourceBadge(server: server, compact: true)
                      : Text(
                          server.displayName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveTextStyle.caption1
                              .of(context)
                              .copyWith(color: Colors.white70),
                        ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
