part of 'player_page.dart';

extension _PlayerPageOverlays on _PlayerPageState {
  Widget _controlOverlay({
    required bool starting,
    required bool referenceTouch,
    required double position,
    required double maximum,
  }) => _PlayerSidePanelVisibilityScope(
    onChanged: _onPlayerSidePanelChanged,
    child: SafeArea(
      child: _PlayerControlLayer(
        visible:
            !starting &&
            _showControls &&
            !_controlsLocked &&
            (!_isAndroid || referenceTouch || _openSidePanels == 0) &&
            (!_isAndroid || referenceTouch || _openControlPanels == 0),
        title: _currentItem?.title ?? _source.title,
        mediaPath: _source.url.scheme == 'file'
            ? _source.url.toFilePath()
            : _currentItem?.path?.split('?').first,
        server: _activeServer,
        currentItem: _currentItem,
        currentProgramItem: () => _currentItem,
        programDetailArtwork: _programDetailArtwork(),
        deviceStatus: _deviceStatus,
        inspectorSnapshot: _inspectorSnapshot,
        currentInspectorSnapshot: () => _inspectorSnapshot,
        currentPlaybackStatisticsVisible: () => _showPlaybackStatistics,
        playing: _playing,
        position: position,
        seeking: _seekPreview != null,
        maximum: maximum,
        bufferedPosition: _bufferedPosition.inMilliseconds
            .toDouble()
            .clamp(0, maximum)
            .toDouble(),
        danmakuHeatmap: _danmakuHeatmap,
        canSeek: _canSeek && maximum > 0,
        clock: _clock,
        seekThumbnail: _seekThumbnail,
        seekThumbnailPositionMs:
            _seekPreview?.round() ?? _seekThumbnailPositionMs,
        onBack: _leavePlayer,
        onShowQueue: _showQueue,
        supportsFrameExport:
            ((_isWindows && _usesNativeVideo) ||
            (_isAndroid && (_usesNativeVideo || !_source.offlineOnly))),
        onExportFrame: _exportCurrentFrame,
        supportsFrameStep: _playerCapabilities.supportsFrameStep,
        supportsVolume: _isWindows && _playerCapabilities.supportsVolume,
        volume: _volume,
        onSetVolume: _setPlayerVolume,
        onToggleMute: _togglePlayerMute,
        onFrameStepBackward: () => _stepFrame(backward: true),
        onFrameStepForward: () => _stepFrame(backward: false),
        playbackStatisticsVisible: _showPlaybackStatistics,
        onTogglePlaybackStatistics: _isAndroid
            ? () => unawaited(_showPlaybackInformation())
            : _togglePlaybackStatistics,
        onShowPlaybackInformation: (panelContext) =>
            _showPlaybackInformation(host: panelContext),
        supportsEngineSwitch: _supportsInSessionEngineSwitch,
        engineLabel: _playerEngineDisplayName(_engineLabel),
        onTogglePlaybackEngine: _togglePlaybackEngine,
        supportsAnime4k: _usesMpv && _mpvAnime4kPlan != null,
        anime4kPlan: _mpvAnime4kPlan,
        onApplyAnime4kPlan: _applyRuntimeAnime4kPlan,
        onRuntimeAnime4kFailure: _showRuntimeAnime4kFailure,
        supportsDynamicBlackBarCrop: _usesMpv,
        dynamicBlackBarCropEnabled: _dynamicBlackBarCropEnabled,
        onToggleDynamicBlackBarCrop: _toggleDynamicBlackBarCrop,
        dimSecondaryDisplays: _dimSecondaryDisplays,
        onToggleDimSecondaryDisplays: _toggleDimSecondaryDisplays,
        mediaSources: _target.mediaSources,
        selectedMediaSourceId: _target.mediaSourceId,
        currentMediaSources: () => _target.mediaSources,
        currentSelectedMediaSourceId: () => _target.mediaSourceId,
        onSelectMediaSource: _selectPlaybackMediaSource,
        supportsOtherSources:
            !_isLocalPlayback &&
            (widget.sessionController?.servers
                    .where(
                      (server) =>
                          server.id != _activeServer.id &&
                          server.token.isNotEmpty,
                    )
                    .isNotEmpty ??
                false),
        onShowOtherSources: () => unawaited(_showOtherPlaybackSources()),
        onShowPlaybackRoutes: _canSelectPlaybackRoute
            ? () => unawaited(_showPlaybackRoutes())
            : null,
        supportsCast: _isAndroid && _isServerPlayback && _currentItem != null,
        onCast: _startPlayerCast,
        sessionMaxStreamingBitrateMbps: _sessionMaxStreamingBitrateMbps,
        onSelectBitrate: _selectPlaybackBitrate,
        subtitleMode: _subtitleMode,
        supportsSubtitleBurn:
            !_isLocalPlayback && _target.subtitleStreams.isNotEmpty,
        onSelectSubtitleMode: _selectSubtitleMode,
        supportsExternalMpv: _isWindows && !_isLocalPlayback,
        onContinueInExternalMpv: _continueInExternalMpv,
        isLocalPlayback: _isLocalPlayback,
        subtitleOperationInProgress: () => _subtitleOperationInProgress,
        aiTranslationActive: () => _aiTranslationSession?.active == true,
        onAddExternalSubtitle: _addExternalSubtitleFromFile,
        onSearchRemoteSubtitles: _showRemoteSubtitleSearch,
        onSearchSubtitleDialogue: _showSubtitleDialogueSearch,
        onRescanExternalSubtitles: _rescanExternalSubtitles,
        onTranslateSubtitle: _translateSubtitle,
        onTranslateWholeSubtitle: _translateWholeSubtitle,
        onConvertChineseSubtitle: _convertChineseSubtitle,
        onShowSavedTranslatedSubtitles: _showSavedTranslatedSubtitles,
        onRecognizeSpeech: _recognizeSpeech,
        onImportDanmaku: _importDanmaku,
        onLoadDanmakuFromApi: _loadDanmakuFromApi,
        onManualSearchDanmaku: _showManualDanmakuSearch,
        onOpenDanmakuApiSettings: _openDanmakuApiSettings,
        onLoadEmbyDanmaku: _loadEmbyDanmaku,
        canLoadEmbyDanmaku: _canLoadEmbyDanmaku,
        loadingEmbyDanmaku: () => _loadingEmbyDanmaku,
        onRematchDanmaku: () => _loadDanmakuFromApi(forceRematch: true),
        onClearDanmakuSeasonOffset: _clearCurrentDanmakuSeasonOffset,
        hasDanmuApiEndpoints: widget.danmuApiEndpoints.any(
          (endpoint) => endpoint.enabled,
        ),
        canRematchDanmaku: widget.danmuApiEndpoints.any(
          (endpoint) =>
              endpoint.enabled && endpoint.protocol != DanmuApiProtocol.fongmi,
        ),
        preferences: widget.preferences,
        mediaDisplayPreference: () => _mediaDisplayPreference,
        onSetPrimarySubtitleInheritance: _setPrimarySubtitleInheritance,
        onSetSecondarySubtitleInheritance: _setSecondarySubtitleInheritance,
        onSetSubtitleScale: _setMediaSubtitleScale,
        onSetSecondarySubtitleScale: _setMediaSecondarySubtitleScale,
        onSetSecondarySubtitlePosition: _setMediaSecondarySubtitlePosition,
        onSetSecondarySubtitleBold: _setMediaSecondarySubtitleBold,
        onSetSecondarySubtitleColor: _setMediaSecondarySubtitleColor,
        onSetSubtitleBottomPadding: _setMediaSubtitleBottomPadding,
        onSetSubtitleBold: _setMediaSubtitleBold,
        onResetSubtitleStyle: _resetPlaybackSubtitleStyle,
        supportsSubtitleDelay: !_usesMdk && (_usesMpv || _isAndroid),
        supportsSecondarySubtitleDelay: !_usesMpv && _isAndroid,
        gainDb: () => _gainDb,
        onSetGain: _usesMpv || _runtime == PlaybackRuntime.androidMedia3
            ? _applyGain
            : null,
        supportsAudioDelay: _usesMpv || (_isAndroid && !_usesNativeVideo),
        audioDelayMilliseconds: () => _audioDelayMilliseconds,
        subtitleDelayMilliseconds: () => _subtitleDelayMilliseconds,
        secondarySubtitleDelayMilliseconds: () =>
            _secondarySubtitleDelayMilliseconds,
        onSetAudioDelay: _setAudioDelay,
        onSetSubtitleDelay: _setSubtitleDelay,
        onSetSecondarySubtitleDelay: _setSecondarySubtitleDelay,
        hasDanmaku: _hasDanmaku,
        danmakuTracks: _danmakuTracks,
        danmakuVisible: _sessionDanmakuEnabled,
        currentDanmakuTracks: () => _danmakuTracks,
        currentDanmakuVisible: () => _sessionDanmakuEnabled,
        currentDanmakuStatus: _danmakuStatusLabel,
        danmakuStatus: _danmakuStatusLabel(context),
        onToggleDanmaku: _toggleSessionDanmaku,
        onToggleDanmakuTrack: _toggleDanmakuTrack,
        onSetDanmakuTrackOffset: _setDanmakuTrackOffset,
        onRemoveDanmakuTrack: _removeDanmakuTrack,
        onShowShortcuts: _showShortcuts,
        onShowSleepTimer: _showSleepTimer,
        onWatchTogether: kIsWeb || (_target.isLive && _room?.connected != true)
            ? null
            : _showRoom,
        hasQueue: _queue.isNotEmpty,
        onPlayPause: _togglePlayback,
        onSeekStart: _onSliderSeekStart,
        onSeekChanged: _updateSeekPreview,
        onSeekEnd: _onSliderSeekEnd,
        onRewind: () => _seekBy(
          -widget.preferences.playerUiPreferences.rewindSeconds * 1000,
        ),
        onForward: () => _seekBy(
          widget.preferences.playerUiPreferences.forwardSeconds * 1000,
        ),
        hasPrevious: _hasPrevious,
        hasNext: _hasNext,
        onPrevious: _playPrevious,
        onNext: _playNext,
        onPip: () => unawaited(_enterPip()),
        supportsPip:
            (_isAndroid && !_usesMpv && !_source.offlineOnly) || _isWindows,
        supportsDetachedWindow: _isWindows,
        detachedWindow:
            _windowsPlayerWindowMode == WindowsPlayerWindowMode.detached,
        desktopPictureInPicture:
            _windowsPlayerWindowMode ==
            WindowsPlayerWindowMode.pictureInPicture,
        playerWindowAlwaysOnTop: _windowsPlayerWindowAlwaysOnTop,
        onToggleDetachedWindow: _toggleWindowsPlayerWindow,
        onTogglePlayerWindowAlwaysOnTop: () =>
            unawaited(_toggleWindowsAlwaysOnTop()),
        supportsWindowFullscreen: _isWindows,
        windowFullscreen: _windowsFullscreen,
        windowedChrome: _isWindows && !_windowsFullscreen,
        speed: _speed,
        resizeMode: _resizeMode,
        videoZoom: _videoZoom,
        orientationLocked: _orientationLocked,
        supportsOrientationLock: _isAndroid,
        onOrientationAction: _handleOrientationAction,
        controlsLocked: _controlsLocked,
        audioTracks: _audioTracksForPicker,
        subtitleTracks: _subtitleTracksForPicker,
        trackRevision: _trackPanelRevision,
        currentAudioTracks: () => _audioTracksForPicker,
        currentSubtitleTracks: () => _subtitleTracksForPicker,
        supportsSecondarySubtitle: _supportsSecondarySubtitle,
        supportsSecondarySubtitleScale: _supportsSecondarySubtitleScale,
        chapters:
            widget.preferences.playerUiPreferences.chapterDisplayMode ==
                PlayerChapterDisplayMode.full
            ? _target.chapters
            : const [],
        timelineChapters: _timelineChapters,
        hasTimeline:
            _timelineEntries.isNotEmpty || _timelineChapters.isNotEmpty,
        onShowTimeline: _showTimelineSearch,
        onSelectTimelinePosition: (position) =>
            unawaited(_commitSeek(position.inMilliseconds.toDouble())),
        onLoadHoverThumbnail:
            (_canLoadServerSeekThumbnail(_target) ||
                    _allowRemotePreview(_target) ||
                    _canLoadLocalSeekThumbnail(_target)) &&
                widget.preferences.playerUiPreferences.showSeekThumbnail
            ? (position, isHoverCurrent) {
                final run = _playbackRuns.snapshot();
                return _loadSeekThumbnailForTarget(
                  _target,
                  position,
                  isCurrent: () =>
                      mounted &&
                      !_isLeaving &&
                      isHoverCurrent() &&
                      _playbackRuns.isCurrent(run),
                );
              }
            : null,
        onShowChapters: _showChapterPicker,
        onSeasonMarkers: _seasonMarkerKey == null ? null : _seasonMarkers,
        hasSeasonMarkers:
            _hasSeasonMarkers && _manualMarkerItemId == _target.itemId,
        onMarkIntroStart: _markManualIntroStart,
        onMarkIntro: _markManualIntro,
        onCancelIntroDraft: _cancelManualIntroDraft,
        onMarkOutro: _markManualOutro,
        manualIntroStart: _manualMarkerItemId == _target.itemId
            ? _manualIntroStart
            : null,
        manualIntroEnd: _manualMarkerItemId == _target.itemId
            ? _manualIntroEnd
            : null,
        manualIntroDraftStart: _manualIntroDraftStart,
        manualOutroStart: _manualMarkerItemId == _target.itemId
            ? _manualOutroStart
            : null,
        onClearIntro: () => _clearManualMarker(intro: true),
        onClearOutro: () => _clearManualMarker(intro: false),
        onSetSpeed: _setSpeed,
        onSetResizeMode: _setResizeMode,
        onPreviewVideoZoom: _previewVideoZoom,
        onSetVideoZoom: _setVideoZoom,
        onToggleWindowFullscreen: _toggleWindowsFullscreen,
        onToggleControlsLock: _toggleControlsLock,
        completionBehavior: _completionBehavior,
        onSetCompletionBehavior: (value) =>
            _updatePlayerState(() => _completionBehavior = value),
        onSelectAudio: (track) => _selectTrack('audio', track),
        onSelectSubtitle: (track) => _selectTrack('subtitle', track),
        onSelectSecondarySubtitle: (track) =>
            _selectTrack('secondarySubtitle', track),
        onFocusChange: _onPlayerControlFocusChange,
        onPanelVisibilityChanged: _onPlayerControlPanelChanged,
        windowsSideDrawerTab: _windowsSideDrawerOpen ? _windowsSideDrawerTab : null,
        onToggleWindowsSideDrawer: (tab) => _toggleWindowsSideDrawer(tab: tab),
      ),
    ),
  );
  Widget _desktopDrawer(BuildContext context) => PositionedDirectional(
    top: 58,
    bottom: 108,
    end: 16,
    child: _DrawerEntrance(
      child: _WindowsPlayerSideDrawer(
        activeTab: _windowsSideDrawerTab,
        preferences: widget.preferences,
        translate: _translateSubtitle,
        translateAll: _translateWholeSubtitle,
        translating: _aiTranslationSession?.active == true,
        onSelectTab: (tab) =>
            _updatePlayerState(() => _windowsSideDrawerTab = tab),
        onClose: _closeWindowsSideDrawer,
        supportsEngineSwitch: _supportsInSessionEngineSwitch,
        decoderChoices: _decoderChoices,
        currentEngine: _engine,
        onSelectEngine: (choice) => unawaited(_switchPlaybackEngine(choice)),
        speed: _speed,
        onSetSpeed: _setSpeed,
        resizeMode: _resizeMode,
        onSetResizeMode: (mode) => unawaited(_setResizeMode(mode)),
        supportsDynamicBlackBarCrop: _usesMpv,
        dynamicBlackBarCropEnabled: _dynamicBlackBarCropEnabled,
        onToggleDynamicBlackBarCrop: () =>
            unawaited(_toggleDynamicBlackBarCrop()),
        supportsAnime4k: _usesMpv && _mpvAnime4kPlan != null,
        anime4kPlan: _mpvAnime4kPlan,
        onApplyAnime4kMode: (mode) =>
            unawaited(_applyRuntimeAnime4kPlan(Anime4kPolicy.resolve(mode))),
        audioTracks: _audioTracksForPicker,
        onSelectAudio: (track) => _selectTrack('audio', track),
        subtitleTracks: _subtitleTracksForPicker,
        onSelectSubtitle: (track) => _selectTrack('subtitle', track),
        supportsSecondarySubtitle: _supportsSecondarySubtitle,
        onSelectSecondarySubtitle: (track) =>
            _selectTrack('secondarySubtitle', track),
        subtitleScale: _subtitleScale,
        onSetSubtitleScale: _setMediaSubtitleScale,
        supportsSubtitleDelay: !_usesMdk && (_usesMpv || _isAndroid),
        audioDelayMs: _usesMpv ? _audioDelayMilliseconds : null,
        onSetAudioDelay: _setAudioDelay,
        subtitleDelayMs: _subtitleDelayMilliseconds,
        onSetSubtitleDelay: _setSubtitleDelay,
        hasDanmakuControls:
            _hasDanmaku ||
            widget.danmuApiEndpoints.any((e) => e.enabled) ||
            _canLoadEmbyDanmaku,
        danmakuVisible: _sessionDanmakuEnabled,
        danmakuStatus: _danmakuStatusLabel(context),
        danmakuTracks: _danmakuTracks,
        hasDanmuApiEndpoints: widget.danmuApiEndpoints.any((e) => e.enabled),
        canRematchDanmaku: widget.danmuApiEndpoints.any(
          (e) => e.enabled && e.protocol != DanmuApiProtocol.fongmi,
        ),
        canLoadEmbyDanmaku: _canLoadEmbyDanmaku,
        onToggleDanmaku: _toggleSessionDanmaku,
        onManualSearchDanmaku: _showManualDanmakuSearch,
        onRematchDanmaku: () => _loadDanmakuFromApi(forceRematch: true),
        onLoadEmbyDanmaku: _loadEmbyDanmaku,
        onImportDanmaku: _importDanmaku,
        onToggleDanmakuTrack: _toggleDanmakuTrack,
        onSetDanmakuTrackOffset: _setDanmakuTrackOffset,
        onRemoveDanmakuTrack: _removeDanmakuTrack,
        onEditDanmakuFilterRules: () =>
            showDanmakuFilterRulesEditor(context, widget.preferences),
        onOpenDanmakuApiSettings: _openDanmakuApiSettings,
        queue: _queue,
        queueIndex: _queueIndex,
        onSelectQueueIndex: (index) {
          if (index >= 0 &&
              index < _queue.length &&
              _queue[index].id != _currentItem?.id) {
            unawaited(_switchTo(index, queue: _queue));
          }
        },
      ),
    ),
  );
  Widget _buildAiTranslationOverlay(BuildContext context) {
    final session = _aiTranslationSession;
    if (session == null || session.playbackRun != _playbackRuns.run) {
      return const SizedBox.shrink();
    }
    final subtitlePosition =
        _position - Duration(milliseconds: _subtitleDelayMilliseconds);
    final text = session.translated.values
        .where(
          (cue) => cue.start <= subtitlePosition && subtitlePosition < cue.end,
        )
        .map((cue) => cue.text)
        .join('\n');
    if (text.isEmpty) return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    final textScale = math.sqrt(
      (size.width * size.height / (1920 * 1080)).clamp(0.0, 1.0),
    );
    final preferences = _preferences;
    final opacity = preferences.subtitleOpacity;
    return Positioned.fill(
      top: size.height * preferences.subtitleTopPadding,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment(0, 1 - 2 * _subtitleBottomPadding),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(preferences.subtitleBackgroundColor)
                    .withValues(alpha: preferences.subtitleBackgroundOpacity),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.linear(textScale),
                  style: TextStyle(
                    color: Color(preferences.subtitleColor)
                        .withValues(alpha: opacity),
                    fontFamily: _flutterSubtitleFontLoaded
                        ? SubtitleFontRuntime.family
                        : SubtitlePlaybackPolicy.fallbackFontFamily,
                    fontSize: 55 * _subtitleScale,
                    fontWeight: _subtitleBold ? FontWeight.bold : null,
                    height: 1.25,
                    shadows: [
                      if (preferences.subtitleOutlineSize > 0 ||
                          preferences.subtitleShadowOffset > 0)
                        Shadow(
                          color: Colors.black.withValues(alpha: opacity),
                          offset: Offset(0, preferences.subtitleShadowOffset),
                          blurRadius: preferences.subtitleOutlineSize / 2,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekBurstFeedback extends StatefulWidget {
  const _SeekBurstFeedback({required this.seconds});
  final int seconds;

  @override
  State<_SeekBurstFeedback> createState() => _SeekBurstFeedbackState();
}

class _SeekBurstFeedbackState extends State<_SeekBurstFeedback>
    with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final forward = widget.seconds > 0;
    const style = TextStyle(
      color: Colors.white,
      fontSize: 22,
      fontWeight: FontWeight.w800,
      fontFeatures: [FontFeature.tabularFigures()],
      shadows: CovePlayerIcon.shadows,
    );
    final arrow = AnimatedBuilder(
      animation: _drift,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          (forward ? 6 : -6) * Curves.easeInOut.transform(_drift.value),
          0,
        ),
        child: child,
      ),
      child: Text(forward ? '»' : '«', style: style.copyWith(fontSize: 30)),
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width * .08,
      ),
      child: Align(
        alignment: Alignment(forward ? 1 : -1, -.22),
        child: Row(
          textDirection: TextDirection.ltr,
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (!forward) arrow,
            Text(
              '${forward ? '+' : ''}${widget.seconds}s',
              style: style,
              textDirection: TextDirection.ltr,
            ),
            if (forward) arrow,
          ],
        ),
      ),
    );
  }
}
