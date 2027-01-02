part of 'player_page.dart';

// 视频控件始终叠在暗色遮罩上，浅色主题下也需要反转黑色强调色。
Color _videoAccent(BuildContext context) => resolveCoveAccent(
  Theme.of(context).colorScheme.primary,
  Brightness.dark,
).primary;

String _playerEngineDisplayName(String engine) => switch (engine) {
  'Media3' || 'Android Media3' => 'Exo',
  _ => engine,
};

class _PlayerControlLayer extends StatelessWidget {
  const _PlayerControlLayer({
    required this.visible,
    required this.title,
    this.mediaPath,
    required this.server,
    required this.currentItem,
    required this.currentProgramItem,
    required this.programDetailArtwork,
    required this.deviceStatus,
    required this.inspectorSnapshot,
    this.currentInspectorSnapshot,
    this.currentPlaybackStatisticsVisible,
    required this.playing,
    required this.position,
    required this.seeking,
    required this.maximum,
    required this.bufferedPosition,
    required this.danmakuHeatmap,
    required this.canSeek,
    required this.clock,
    required this.seekThumbnail,
    required this.seekThumbnailPositionMs,
    required this.onBack,
    required this.onShowQueue,
    required this.supportsFrameExport,
    required this.onExportFrame,
    required this.supportsFrameStep,
    required this.supportsVolume,
    required this.volume,
    required this.onSetVolume,
    required this.onToggleMute,
    required this.onFrameStepBackward,
    required this.onFrameStepForward,
    required this.playbackStatisticsVisible,
    required this.onTogglePlaybackStatistics,
    required this.onShowPlaybackInformation,
    required this.supportsEngineSwitch,
    this.engineLabel = '',
    required this.onTogglePlaybackEngine,
    this.supportsAnime4k = false,
    this.anime4kPlan,
    this.onApplyAnime4kPlan,
    this.onRuntimeAnime4kFailure,
    this.supportsDynamicBlackBarCrop = false,
    this.dynamicBlackBarCropEnabled = false,
    this.onToggleDynamicBlackBarCrop,
    this.dimSecondaryDisplays = false,
    this.onToggleDimSecondaryDisplays,
    required this.mediaSources,
    required this.selectedMediaSourceId,
    required this.currentMediaSources,
    required this.currentSelectedMediaSourceId,
    required this.onSelectMediaSource,
    required this.supportsOtherSources,
    required this.onShowOtherSources,
    this.onShowPlaybackRoutes,
    required this.supportsCast,
    required this.onCast,
    required this.sessionMaxStreamingBitrateMbps,
    required this.onSelectBitrate,
    required this.subtitleMode,
    required this.supportsSubtitleBurn,
    required this.onSelectSubtitleMode,
    required this.supportsExternalMpv,
    required this.onContinueInExternalMpv,
    required this.isLocalPlayback,
    required this.subtitleOperationInProgress,
    required this.aiTranslationActive,
    required this.onAddExternalSubtitle,
    required this.onSearchRemoteSubtitles,
    required this.onSearchSubtitleDialogue,
    required this.onRescanExternalSubtitles,
    required this.onTranslateSubtitle,
    required this.onTranslateWholeSubtitle,
    required this.onConvertChineseSubtitle,
    required this.onShowSavedTranslatedSubtitles,
    required this.onRecognizeSpeech,
    required this.onImportDanmaku,
    required this.onLoadDanmakuFromApi,
    required this.onManualSearchDanmaku,
    required this.onOpenDanmakuApiSettings,
    required this.onLoadEmbyDanmaku,
    required this.canLoadEmbyDanmaku,
    required this.loadingEmbyDanmaku,
    required this.onRematchDanmaku,
    required this.onClearDanmakuSeasonOffset,
    required this.hasDanmuApiEndpoints,
    required this.canRematchDanmaku,
    required this.preferences,
    required this.mediaDisplayPreference,
    required this.onSetPrimarySubtitleInheritance,
    required this.onSetSecondarySubtitleInheritance,
    required this.onSetSubtitleScale,
    required this.onSetSecondarySubtitleScale,
    required this.onSetSecondarySubtitlePosition,
    required this.onSetSecondarySubtitleBold,
    required this.onSetSecondarySubtitleColor,
    required this.onSetSubtitleBottomPadding,
    required this.onSetSubtitleBold,
    required this.onResetSubtitleStyle,
    required this.supportsSubtitleDelay,
    required this.supportsSecondarySubtitleDelay,
    required this.gainDb,
    required this.onSetGain,
    required this.supportsAudioDelay,
    required this.audioDelayMilliseconds,
    required this.subtitleDelayMilliseconds,
    required this.secondarySubtitleDelayMilliseconds,
    required this.onSetAudioDelay,
    required this.onSetSubtitleDelay,
    required this.onSetSecondarySubtitleDelay,
    required this.hasDanmaku,
    required this.danmakuTracks,
    required this.danmakuVisible,
    required this.currentDanmakuTracks,
    required this.currentDanmakuVisible,
    required this.currentDanmakuStatus,
    required this.danmakuStatus,
    required this.onToggleDanmaku,
    required this.onToggleDanmakuTrack,
    required this.onSetDanmakuTrackOffset,
    required this.onRemoveDanmakuTrack,
    required this.onShowShortcuts,
    required this.onShowSleepTimer,
    required this.onWatchTogether,
    required this.hasQueue,
    required this.onPlayPause,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onRewind,
    required this.onForward,
    required this.hasPrevious,
    required this.hasNext,
    required this.onPrevious,
    required this.onNext,
    required this.onPip,
    required this.supportsPip,
    required this.supportsDetachedWindow,
    required this.detachedWindow,
    required this.desktopPictureInPicture,
    required this.playerWindowAlwaysOnTop,
    required this.onToggleDetachedWindow,
    required this.onTogglePlayerWindowAlwaysOnTop,
    required this.supportsWindowFullscreen,
    required this.windowFullscreen,
    required this.windowedChrome,
    required this.speed,
    required this.resizeMode,
    required this.videoZoom,
    required this.orientationLocked,
    required this.supportsOrientationLock,
    required this.onOrientationAction,
    required this.controlsLocked,
    required this.audioTracks,
    required this.subtitleTracks,
    required this.trackRevision,
    required this.currentAudioTracks,
    required this.currentSubtitleTracks,
    required this.supportsSecondarySubtitle,
    required this.supportsSecondarySubtitleScale,
    required this.chapters,
    required this.timelineChapters,
    required this.hasTimeline,
    required this.onShowTimeline,
    required this.onSelectTimelinePosition,
    this.onLoadHoverThumbnail,
    required this.onShowChapters,
    required this.onSeasonMarkers,
    required this.hasSeasonMarkers,
    required this.onMarkIntroStart,
    required this.onMarkIntro,
    required this.onCancelIntroDraft,
    required this.onMarkOutro,
    required this.manualIntroStart,
    required this.manualIntroEnd,
    required this.manualIntroDraftStart,
    required this.manualOutroStart,
    required this.onClearIntro,
    required this.onClearOutro,
    required this.onSetSpeed,
    required this.mirror,
    required this.onToggleMirror,
    required this.onSetResizeMode,
    required this.onPreviewVideoZoom,
    required this.onSetVideoZoom,
    required this.onToggleWindowFullscreen,
    required this.onToggleControlsLock,
    required this.completionBehavior,
    required this.onSetCompletionBehavior,
    required this.onSelectAudio,
    required this.onSelectSubtitle,
    required this.onSelectSecondarySubtitle,
    required this.onFocusChange,
    required this.onPanelVisibilityChanged,
    this.windowsSideDrawerTab,
    required this.onToggleWindowsSideDrawer,
  });

  final bool visible;
  final String title;
  final String? mediaPath;
  final Server server;
  final MediaItem? currentItem;
  final MediaItem? Function() currentProgramItem;
  final _ProgramDetailArtwork? programDetailArtwork;
  final PlayerDeviceStatus deviceStatus;
  final PlaybackInspectorSnapshot inspectorSnapshot;
  final PlaybackInspectorSnapshot Function()? currentInspectorSnapshot;
  final bool Function()? currentPlaybackStatisticsVisible;
  final bool playing;
  final double position;
  final bool seeking;
  final double maximum;
  final double bufferedPosition;
  final List<double> danmakuHeatmap;
  final bool canSeek;
  final String Function(Duration) clock;
  final Uint8List? seekThumbnail;
  final int? seekThumbnailPositionMs;
  final VoidCallback onBack;
  final Future<void> Function() onShowQueue;
  final bool supportsFrameExport;
  final Future<void> Function() onExportFrame;
  final bool supportsFrameStep;
  final bool supportsVolume;
  final double volume;
  final ValueChanged<double> onSetVolume;
  final VoidCallback onToggleMute;
  final Future<void> Function() onFrameStepBackward;
  final Future<void> Function() onFrameStepForward;
  final bool playbackStatisticsVisible;
  final VoidCallback onTogglePlaybackStatistics;
  final Future<void> Function(BuildContext) onShowPlaybackInformation;
  final bool supportsEngineSwitch;
  final String engineLabel;
  final Future<void> Function([BuildContext?]) onTogglePlaybackEngine;
  final bool supportsAnime4k;
  final Anime4kPlan? anime4kPlan;
  final Future<void> Function(Anime4kPlan)? onApplyAnime4kPlan;
  final VoidCallback? onRuntimeAnime4kFailure;
  final bool supportsDynamicBlackBarCrop;
  final bool dynamicBlackBarCropEnabled;
  final Future<void> Function()? onToggleDynamicBlackBarCrop;
  final bool dimSecondaryDisplays;
  final Future<void> Function()? onToggleDimSecondaryDisplays;
  final List<PlaybackMediaSource> mediaSources;
  final String selectedMediaSourceId;
  final List<PlaybackMediaSource> Function() currentMediaSources;
  final String Function() currentSelectedMediaSourceId;
  final ValueChanged<PlaybackMediaSource> onSelectMediaSource;
  final bool supportsOtherSources;
  final VoidCallback onShowOtherSources;
  final bool supportsCast;
  final Future<void> Function() onCast;
  final int? sessionMaxStreamingBitrateMbps;
  final ValueChanged<int?> onSelectBitrate;
  final VoidCallback? onShowPlaybackRoutes;
  final PlaybackSubtitleMode subtitleMode;
  final bool supportsSubtitleBurn;
  final ValueChanged<PlaybackSubtitleMode> onSelectSubtitleMode;
  final bool supportsExternalMpv;
  final Future<void> Function() onContinueInExternalMpv;
  final bool isLocalPlayback;
  final bool Function() subtitleOperationInProgress;
  final bool Function() aiTranslationActive;
  final Future<void> Function() onAddExternalSubtitle;
  final Future<void> Function() onSearchRemoteSubtitles;
  final Future<void> Function() onSearchSubtitleDialogue;
  final Future<void> Function() onRescanExternalSubtitles;
  final Future<void> Function() onTranslateSubtitle;
  final Future<void> Function() onTranslateWholeSubtitle;
  final Future<void> Function() onConvertChineseSubtitle;
  final Future<void> Function() onShowSavedTranslatedSubtitles;
  final Future<void> Function() onRecognizeSpeech;
  final Future<void> Function() onImportDanmaku;
  final Future<void> Function() onLoadDanmakuFromApi;
  final Future<void> Function() onManualSearchDanmaku;
  final Future<void> Function() onOpenDanmakuApiSettings;
  final Future<void> Function() onLoadEmbyDanmaku;
  final bool canLoadEmbyDanmaku;
  final bool Function() loadingEmbyDanmaku;
  final Future<void> Function() onRematchDanmaku;
  final Future<void> Function() onClearDanmakuSeasonOffset;
  final bool hasDanmuApiEndpoints;
  final bool canRematchDanmaku;
  final AppPreferences preferences;
  final MediaDisplayPreference Function() mediaDisplayPreference;
  final ValueChanged<bool> onSetPrimarySubtitleInheritance;
  final ValueChanged<bool> onSetSecondarySubtitleInheritance;
  final ValueChanged<double> onSetSubtitleScale;
  final ValueChanged<double> onSetSecondarySubtitleScale;
  final ValueChanged<int> onSetSecondarySubtitlePosition;
  final ValueChanged<bool> onSetSecondarySubtitleBold;
  final ValueChanged<int> onSetSecondarySubtitleColor;
  final ValueChanged<double> onSetSubtitleBottomPadding;
  final ValueChanged<bool> onSetSubtitleBold;
  final Future<void> Function() onResetSubtitleStyle;
  final bool supportsSubtitleDelay;
  final bool supportsSecondarySubtitleDelay;
  final int Function() gainDb;
  final ValueChanged<int>? onSetGain;
  final bool supportsAudioDelay;
  final int Function() audioDelayMilliseconds;
  final int Function() subtitleDelayMilliseconds;
  final int Function() secondarySubtitleDelayMilliseconds;
  final ValueChanged<int> onSetAudioDelay;
  final ValueChanged<int> onSetSubtitleDelay;
  final ValueChanged<int> onSetSecondarySubtitleDelay;
  final bool hasDanmaku;
  final List<DanmakuTrack> danmakuTracks;
  final bool danmakuVisible;
  final List<DanmakuTrack> Function() currentDanmakuTracks;
  final bool Function() currentDanmakuVisible;
  final String? Function(BuildContext) currentDanmakuStatus;
  final String? danmakuStatus;
  final VoidCallback onToggleDanmaku;
  final ValueChanged<String> onToggleDanmakuTrack;
  final Future<void> Function(DanmakuTrack) onSetDanmakuTrackOffset;
  final Future<void> Function(String) onRemoveDanmakuTrack;
  final Future<void> Function() onShowShortcuts;
  final Future<void> Function() onShowSleepTimer;
  final Future<void> Function()? onWatchTogether;
  final bool hasQueue;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final VoidCallback onRewind;
  final VoidCallback onForward;
  final bool hasPrevious;
  final bool hasNext;
  final Future<void> Function() onPrevious;
  final Future<void> Function() onNext;
  final VoidCallback onPip;
  final bool supportsPip;
  final bool supportsDetachedWindow;
  final bool detachedWindow;
  final bool desktopPictureInPicture;
  final bool playerWindowAlwaysOnTop;
  final VoidCallback onToggleDetachedWindow;
  final VoidCallback onTogglePlayerWindowAlwaysOnTop;
  final bool supportsWindowFullscreen;
  final bool windowFullscreen;
  final bool windowedChrome;
  final double speed;
  final bool mirror;
  final VoidCallback onToggleMirror;
  final String resizeMode;
  final double videoZoom;
  final bool orientationLocked;
  final bool supportsOrientationLock;
  final ValueChanged<PlayerScreenOrientation?> onOrientationAction;
  final bool controlsLocked;
  final List<_Track> audioTracks;
  final List<_Track> subtitleTracks;
  final ValueListenable<int> trackRevision;
  final List<_Track> Function() currentAudioTracks;
  final List<_Track> Function() currentSubtitleTracks;
  final bool supportsSecondarySubtitle;
  final bool supportsSecondarySubtitleScale;
  final List<MediaChapter> chapters;
  final List<PlayerTimelineChapter> timelineChapters;
  final bool hasTimeline;
  final Future<void> Function() onShowTimeline;
  final ValueChanged<Duration> onSelectTimelinePosition;
  final Future<Uint8List?> Function(Duration, bool Function())?
  onLoadHoverThumbnail;
  final Future<void> Function() onShowChapters;
  final Future<void> Function(bool)? onSeasonMarkers;
  final bool hasSeasonMarkers;
  final Future<void> Function() onMarkIntroStart;
  final Future<void> Function() onMarkIntro;
  final Future<void> Function() onCancelIntroDraft;
  final Future<void> Function() onMarkOutro;
  final Duration? manualIntroStart;
  final Duration? manualIntroEnd;
  final Duration? manualIntroDraftStart;
  final Duration? manualOutroStart;
  final Future<void> Function() onClearIntro;
  final Future<void> Function() onClearOutro;
  final ValueChanged<double> onSetSpeed;
  final Future<bool> Function(String) onSetResizeMode;
  final ValueChanged<double> onPreviewVideoZoom;
  final ValueChanged<double> onSetVideoZoom;
  final VoidCallback onToggleWindowFullscreen;
  final VoidCallback onToggleControlsLock;
  final _CompletionBehavior completionBehavior;
  final ValueChanged<_CompletionBehavior> onSetCompletionBehavior;
  final ValueChanged<_Track?> onSelectAudio;
  final ValueChanged<_Track?> onSelectSubtitle;
  final ValueChanged<_Track?> onSelectSecondarySubtitle;
  final ValueChanged<bool> onFocusChange;
  final ValueChanged<bool> onPanelVisibilityChanged;
  final int? windowsSideDrawerTab;
  final ValueChanged<int> onToggleWindowsSideDrawer;

  @override
  Widget build(BuildContext context) {
    BadgeCatalog.shared.ready;
    return ListenableBuilder(
      listenable: BadgeCatalog.shared,
      builder: (context, _) => _controls(context),
    );
  }
}
