part of 'player_page.dart';

extension _PlayerPageTransport on _PlayerControlLayer {
  Widget _buildTouchSpeedRail(BuildContext context) {
    final text = context.l10n;
    final increaseSpeed = speed >= _referenceSpeedPresets.last
        ? null
        : _referenceSpeedPresets.firstWhere((value) => value > speed);
    final decreaseSpeed = speed <= _referenceSpeedPresets.first
        ? null
        : _referenceSpeedPresets.lastWhere((value) => value < speed);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PlayerOverlayIconButton(
            tooltip: text.text('提高速度'),
            icon: Icons.add_rounded,
            surface: false,
            onPressed: increaseSpeed == null
                ? null
                : () => onSetSpeed(increaseSpeed),
          ),
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('倍速'),
              label: _speedLabel(speed),
              surface: false,
              onPressed: () => _showTouchSpeedMenu(anchorContext),
            ),
          ),
          _PlayerOverlayIconButton(
            tooltip: text.text('降低速度'),
            icon: Icons.remove_rounded,
            surface: false,
            onPressed: decreaseSpeed == null
                ? null
                : () => onSetSpeed(decreaseSpeed),
          ),
        ],
      ),
    );
  }

  String _touchMediaTitle(MediaItem? item) {
    if (item == null) return title;
    final season = item.parentIndexNumber;
    final episode = item.indexNumber;
    final prefix = [
      if (season != null) 'S$season',
      if (episode != null) 'E$episode',
    ].join();
    return prefix.isEmpty ? item.name : '$prefix ${item.name}';
  }

  String _technicalSummaryText(CoveLocalizations text) {
    final snapshot = inspectorSnapshot;
    final transcoding = snapshot.playMethod == 'Transcode';
    final source = transcoding
        ? null
        : mediaSources
              .where((entry) => entry.id == selectedMediaSourceId)
              .firstOrNull;
    final width = (snapshot.videoWidth ?? 0) > 0
        ? snapshot.videoWidth!
        : source?.width ?? 0;
    final height = (snapshot.videoHeight ?? 0) > 0
        ? snapshot.videoHeight!
        : source?.height ?? 0;
    final range =
        _playerDynamicRangeBadgeLabel(snapshot.videoHdrFormat) ??
        _playerDynamicRangeBadgeLabel(source?.videoRangeType) ??
        _playerDynamicRangeBadgeLabel(source?.videoRange);
    return [
      _playerEngineDisplayName(snapshot.engine),
      playbackResolution(width, height),
      playbackVideoCodec(snapshot.videoCodec) ??
          playbackVideoCodec(source?.videoCodec),
      if (range != 'SDR') range,
      if (isWindowsDesktop) ...[
        snapshot.audioCodec?.toUpperCase(),
        if (snapshot.videoBitrate case final bitrate? when bitrate > 0)
          _formatBitrate(bitrate),
        if (snapshot.videoFrameRate case final fps? when fps > 0)
          '${fps.toStringAsFixed(fps == fps.roundToDouble() ? 0 : 2)} fps',
      ],
      if (transcoding) text.text('转码'),
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
  }

  /// 状态徽章的统一渲染:小字号半透明白单行,随控制层快照刷新。
  Widget _technicalSummaryLabel(
    String summary, {
    double fontSize = 11,
    Color color = Colors.white70,
  }) => Text(
    summary,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: color,
      fontSize: fontSize,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _buildTransportControls(
    BuildContext context, {
    bool includeEpisodeNavigation = true,
    bool referenceTouch = false,
    bool cupertinoReferenceTouch = false,
  }) {
    final text = context.l10n;
    final playerUi = preferences.playerUiPreferences;
    final playFirst = referenceTouch && !cupertinoReferenceTouch;
    final showPlay = isWindowsDesktop || playerUi.showCenterPlayButton;
    final playPause = _PlayerOverlayIconButton(
      tooltip: playing ? text.text('暂停') : text.text('播放'),
      icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      glyph: cupertinoReferenceTouch || isWindowsDesktop
          ? CovePlayerIcon(
              playing ? CovePlayerGlyph.pause : CovePlayerGlyph.play,
            )
          : null,
      prominent: true,
      onPressed: onPlayPause,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (includeEpisodeNavigation &&
            playerUi.showPreviousEpisodeButton &&
            hasPrevious)
          _PlayerOverlayIconButton(
            tooltip: text.text('上一集'),
            icon: Icons.skip_previous_rounded,
            glyph: cupertinoReferenceTouch || isWindowsDesktop
                ? const CovePlayerIcon(CovePlayerGlyph.previous)
                : null,
            onPressed: () => unawaited(onPrevious()),
          ),
        if (playFirst && playerUi.showCenterPlayButton) playPause,
        if (playFirst &&
            playerUi.showSeekBackwardButton &&
            playerUi.showCenterPlayButton)
          const SizedBox(width: 4),
        if (playerUi.showSeekBackwardButton)
          _PlayerOverlayIconButton(
            tooltip: text.format('快退 {seconds} 秒', {
              'seconds': playerUi.rewindSeconds,
            }),
            icon: cupertinoReferenceTouch
                ? null
                : isWindowsDesktop
                ? Icons.fast_rewind_rounded
                : Icons.replay_rounded,
            glyph: cupertinoReferenceTouch || isWindowsDesktop
                ? const CovePlayerIcon(CovePlayerGlyph.rewind)
                : null,
            onPressed: onRewind,
          ),
        if (!playFirst &&
            !cupertinoReferenceTouch &&
            playerUi.showSeekBackwardButton &&
            showPlay)
          SizedBox(width: isWindowsDesktop ? 10 : 4),
        if (!playFirst && showPlay) playPause,
        if (!playFirst &&
            !cupertinoReferenceTouch &&
            playerUi.showSeekForwardButton &&
            showPlay)
          SizedBox(width: isWindowsDesktop ? 10 : 4),
        if (playerUi.showSeekForwardButton)
          _PlayerOverlayIconButton(
            tooltip: text.format('快进 {seconds} 秒', {
              'seconds': playerUi.forwardSeconds,
            }),
            icon: cupertinoReferenceTouch
                ? null
                : isWindowsDesktop
                ? Icons.fast_forward_rounded
                : Icons.forward_rounded,
            glyph: cupertinoReferenceTouch || isWindowsDesktop
                ? const CovePlayerIcon(CovePlayerGlyph.forward)
                : null,
            onPressed: onForward,
          ),
        if (includeEpisodeNavigation &&
            playerUi.showNextEpisodeButton &&
            hasNext)
          _PlayerOverlayIconButton(
            tooltip: text.text('下一集'),
            icon: Icons.skip_next_rounded,
            glyph: cupertinoReferenceTouch || isWindowsDesktop
                ? const CovePlayerIcon(CovePlayerGlyph.next)
                : null,
            onPressed: () => unawaited(onNext()),
          ),
      ],
    );
  }

  Widget _buildUtilityControls(
    BuildContext context, {
    required bool wide,
    required bool touchLayout,
    required bool touchSideRails,
    bool referenceTouch = false,
    bool includeQueue = true,
    bool inlineVolume = false,
  }) {
    final text = context.l10n;
    final windows = isWindowsDesktop;
    if (referenceTouch) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isLocalPlayback &&
              (preferences.playerUiPreferences.showQualityVersionButton &&
                  mediaSources.length > 1))
            Builder(
              builder: (anchor) => _PlayerOverlayIconButton(
                tooltip: text.text('播放版本'),
                icon: Icons.video_library_outlined,
                onPressed: () => _showTouchMediaSources(anchor),
              ),
            ),
          if (!isLocalPlayback &&
              (preferences.playerUiPreferences.showCrossServerSourceButton &&
                  supportsOtherSources))
            _PlayerOverlayIconButton(
              tooltip: text.text('其他服务器版本'),
              icon: Icons.arrow_circle_right_outlined,
              onPressed: onShowOtherSources,
            ),
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('倍速'),
              icon: Icons.timer_outlined,
              onPressed: () => _showTouchSpeedMenu(anchorContext),
            ),
          ),
          if (hasQueue && includeQueue)
            _PlayerOverlayIconButton(
              tooltip: text.text('选集'),
              icon: Icons.format_list_bulleted_rounded,
              onPressed: () => unawaited(onShowQueue()),
            ),
          if (audioTracks.isNotEmpty)
            _PlayerOverlayIconButton(
              tooltip: text.text('音轨'),
              icon: Icons.graphic_eq_rounded,
              onPressed: () => _showTrackPicker(
                context,
                icon: Icons.graphic_eq_rounded,
                title: text.text('音轨'),
                currentTracks: currentAudioTracks,
                allowNone: false,
                onSelect: onSelectAudio,
              ),
            ),
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('音轨与字幕'),
              icon: subtitleTracks.any((track) => track.selected)
                  ? Icons.closed_caption_rounded
                  : Icons.closed_caption_outlined,
              onPressed: () => _showTouchSubtitleMenu(anchorContext),
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (windows && supportsVolume) ...[
          _VolumePill(volume: volume, onSet: onSetVolume, mute: onToggleMute),
          if (onSetGain != null)
            CinemaButton(
              Icons.graphic_eq,
              'MPV 增益 +${gainDb()} dB',
              () => onSetGain!(gainDb() > 0 ? 0 : 6),
              selected: gainDb() > 0,
            ),
        ] else if (supportsVolume && inlineVolume) ...[
          _PlayerOverlayIconButton(
            tooltip: text.text(volume <= 0 ? '取消静音' : '静音'),
            icon: volume <= 0
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            onPressed: onToggleMute,
          ),
          SizedBox(
            width: 104,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: volume.clamp(0.0, 100.0),
                max: 100,
                activeColor: _videoAccent(context),
                inactiveColor: Colors.white38,
                onChanged: onSetVolume,
              ),
            ),
          ),
        ] else if (supportsVolume)
          _WindowsPlayerVolumeButton(
            volume: volume,
            onChanged: onSetVolume,
            onToggleMute: onToggleMute,
            onOpenChanged: onPanelVisibilityChanged,
          ),
        if (windows && preferences.playerUiPreferences.showDanmakuButton)
          _PlayerOverlayIconButton(
            tooltip: text.text('弹幕'),
            glyph: const CovePlayerIcon(CovePlayerGlyph.danmaku),
            selected: danmakuVisible,
            onPressed: onToggleDanmaku,
          )
        else if (!windows &&
            preferences.playerUiPreferences.showDanmakuButton &&
            (touchLayout ||
                hasDanmaku ||
                hasDanmuApiEndpoints ||
                canLoadEmbyDanmaku))
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('弹幕'),
              glyph: _PlayerDanmakuGlyph(enabled: danmakuVisible),
              selected: danmakuVisible,
              onPressed: () => unawaited(
                touchLayout
                    ? _showTouchDanmakuMenu(anchorContext)
                    : _showDanmakuPanel(context),
              ),
            ),
          ),
        if (hasTimeline)
          _PlayerOverlayIconButton(
            tooltip: text.text('搜索字幕和弹幕'),
            icon: Icons.manage_search_outlined,
            onPressed: () => unawaited(onShowTimeline()),
          ),
        if (windows)
          _WindowsPlayerTracksButton(
            trackRevision: trackRevision,
            currentAudioTracks: currentAudioTracks,
            currentSubtitleTracks: currentSubtitleTracks,
            onSelectAudio: onSelectAudio,
            onSelectSubtitle: onSelectSubtitle,
            onOpenFullSubtitleSettings: () =>
                unawaited(_showSubtitlePanel(context)),
            onOpenChanged: onPanelVisibilityChanged,
          )
        else
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: touchLayout ? text.text('音轨与字幕') : text.text('字幕'),
              icon: subtitleTracks.any((track) => track.selected)
                  ? Icons.closed_caption_rounded
                  : Icons.closed_caption_outlined,
              selected: subtitleTracks.any((track) => track.selected),
              onPressed: () => touchLayout
                  ? _showTouchSubtitleMenu(anchorContext)
                  : _showSubtitlePanel(context),
            ),
          ),
        if (!touchLayout)
          _PlayerOverlayIconButton(
            tooltip: text.text('音轨'),
            icon: Icons.audiotrack_rounded,
            glyph: windows ? const CovePlayerIcon(CovePlayerGlyph.audio) : null,
            muted: audioTracks.isEmpty,
            onPressed: audioTracks.isEmpty
                ? null
                : () => _showTrackPicker(
                    context,
                    icon: Icons.audiotrack_rounded,
                    title: text.text('音轨'),
                    currentTracks: currentAudioTracks,
                    allowNone: false,
                    onSelect: onSelectAudio,
                  ),
          ),
        if (windows)
          _WindowsPlayerSpeedButton(
            speed: speed,
            onChanged: onSetSpeed,
            onOpenChanged: onPanelVisibilityChanged,
          ),
        if (hasQueue)
          _PlayerOverlayIconButton(
            tooltip: text.text('选集'),
            icon: Icons.playlist_play_rounded,
            glyph: windows ? const CovePlayerIcon(CovePlayerGlyph.queue) : null,
            onPressed:
                windows &&
                    preferences.episodePanelStyle != EpisodePanelStyle.bottom &&
                    onOpenWindowsQueueDrawer != null
                ? onOpenWindowsQueueDrawer
                : () => unawaited(onShowQueue()),
          ),
        if (windows) ...[
          _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-media-info-button'),
            tooltip: text.text('媒体信息'),
            glyph: const CovePlayerIcon(CovePlayerGlyph.info),
            onPressed: () => _showMediaDrawer(context),
          ),
          if (preferences.playerUiPreferences.showScreenshotButton &&
              supportsFrameExport)
            _PlayerOverlayIconButton(
              tooltip: text.text('导出当前帧'),
              glyph: const CovePlayerIcon(CovePlayerGlyph.camera),
              onPressed: onExportFrame,
            ),
        ],
        if (wide && !windows)
          _PlayerOverlayIconButton(
            tooltip: text.text('画面比例'),
            icon: Icons.aspect_ratio_rounded,
            onPressed: () => touchLayout
                ? _showTouchAspectOverlay(context)
                : _showResizeModePicker(context),
          ),
        if (supportsWindowFullscreen && !windows)
          _PlayerOverlayIconButton(
            tooltip: text.text(windowFullscreen ? '退出全屏' : '全屏'),
            icon: windowFullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            onPressed: onToggleWindowFullscreen,
          ),
        if (windows && onToggleWindowsSideDrawer != null)
          _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-side-drawer-button'),
            tooltip: text.text('实时调节面板'),
            glyph: const CovePlayerIcon(CovePlayerGlyph.engine),
            selected: windowsSideDrawerOpen,
            onPressed: onToggleWindowsSideDrawer,
          ),
        if (!touchLayout)
          _buildMoreMenuButton(
            context,
            wide: wide,
            touchLayout: false,
            touchSideRails: false,
            icon: Icons.more_vert_rounded,
          ),
      ],
    );
  }

  Widget _buildMoreMenuButton(
    BuildContext context, {
    required bool wide,
    required bool touchLayout,
    required bool touchSideRails,
    required IconData icon,
  }) {
    final text = context.l10n;
    final windows = isWindowsDesktop;
    return Builder(
      builder: (anchorContext) {
        final menu = CoveMenuButton(
          actions: _moreActions(
            anchorContext,
            supportsAnime4k: supportsAnime4k,
            anime4kPlan: anime4kPlan,
            onApplyAnime4kPlan: onApplyAnime4kPlan,
            onRuntimeAnime4kFailure: onRuntimeAnime4kFailure,
            includeEpisodeNavigation:
                touchLayout &&
                (!touchSideRails ||
                    CoveDesignSystemScope.of(context) ==
                        CoveInterfaceStyle.cupertino),
            includeAudio: windows,
            includeSpeed:
                windows ||
                (touchLayout && !touchSideRails) ||
                (!touchLayout && !wide),
            includeResizeMode: windows || (!touchLayout && !wide),
            includeControlsLock: !touchSideRails,
            includeFrameExport: !touchSideRails,
            includeOrientationLock: !touchLayout,
            supportsCast: supportsCast,
            onCast: onCast,
          ),
          builder: (context, open, isOpen) => _PlayerOverlayIconButton(
            tooltip: text.text('更多'),
            icon: icon,
            glyph: windows ? const CovePlayerIcon(CovePlayerGlyph.more) : null,
            selected: isOpen,
            size: touchLayout ? 40 : (windows ? 40 : 44),
            surface: !touchLayout && !windows,
            onPressed: open,
          ),
          onOpenChanged: onPanelVisibilityChanged,
        );
        if (!touchLayout || defaultTargetPlatform != TargetPlatform.android) {
          return menu;
        }
        return CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: Theme.of(context).colorScheme.copyWith(
                surfaceContainerHigh: const Color(0xFF1D1D20),
                onSurface: Colors.white,
                onSurfaceVariant: Colors.white70,
              ),
            ),
            child: menu,
          ),
        );
      },
    );
  }
}
