/// Shared Flutter-side names for the Android platform-channel boundary.
///
/// Kotlin keeps its own constants because it is built independently. The
/// companion contract test verifies both sides so channel drift is detected in
/// CI before it reaches a device.
abstract final class CovePlatformChannels {
  static const mcp = 'cove_player/mcp';
  static const whisper = 'cove_player/whisper';
  static const whisperMethods = <String>{'open', 'transcribe', 'close'};
  static const mcpMethods = {
    'mcpNetworkTypes',
    'mcpStartService',
    'mcpStopService',
    'mcpRegisterMdns',
    'mcpUnregisterMdns',
  };
  static const generalAppearance = 'cove_player/general_appearance';
  static const media3ViewType = 'cove_player/media3_view';
  static const danmakuSurfaceViewType = 'cove_player/danmaku_surface';
  static const media3Control = 'cove_player/media3_control';
  static const media3Events = 'cove_player/media3_events';
  static const secondarySubtitleData = 'cove_player/secondary_subtitle_data';
  static const secondarySubtitleEvents =
      'cove_player/secondary_subtitle_events';
  static const nativePlayback = 'cove_player/native_playback';
  static const offlineDownloads = 'cove_player/offline_downloads';
  static const offlineDownloadEvents = 'cove_player/offline_download_events';
  static const deviceOrientation = 'cove_player/device_orientation';
  static const playerDeviceStatus = 'cove_player/player_device_status';
  static const deviceCapabilities = 'cove_player/device_capabilities';
  static const externalPlayer = 'cove_player/external_player';
  static const castControl = 'cove_player/cast_control';
  static const castEvents = 'cove_player/cast_events';
  static const dlnaMulticast = 'cove_player/dlna_multicast';
  static const crashDiagnostics = 'cove_player/crash_diagnostics';
  static const documentTree = 'cove_player/document_tree';
  static const documentExport = 'cove_player/document_export';
  static const androidMediaOpen = 'cove_player/android_media_open';
  static const documentExportMethods = <String>{'exportJson'};
  static const windowControl = 'cove_player/window_control';

  static const deviceOrientationMethods = <String>{
    'isAutoRotateEnabled',
    'setSensorLandscapeOrientation',
    'restoreBrowseOrientation',
  };
  static const playerDeviceStatusMethods = <String>{'read'};
  static const deviceCapabilitiesMethods = <String>{
    'memoryInfo',
    'mediaCodecs',
    'playbackCapabilities',
    'displayHdrTypes',
    'setPlaybackFrameRate',
    'setHighestRefreshRate',
  };
  static const externalPlayerMethods = <String>{'openVideo'};
  static const castControlMethods = <String>{'start'};
  static const dlnaMulticastMethods = <String>{'acquire', 'release'};
  static const crashDiagnosticsMethods = <String>{
    'previousAbnormalExit',
    'exportReport',
  };
  static const windowControlMethods = <String>{
    'acceptBackupDrop',
    'setFullscreen',
    'startDrag',
    'minimize',
    'toggleMaximize',
    'close',
  };

  static const media3ControlMethods = <String>{
    'play',
    'pause',
    'seekBy',
    'seekTo',
    'thumbnail',
    'exportFrame',
    'frameAction',
    'saveGalleryImage',
    'setSeekMode',
    'setScrubbingMode',
    'setAudioDelay',
    'position',
    'duration',
    'retry',
    'recoverAfterResume',
    'setSpeed',
    'setVolumeGain',
    'setVideoMirror',
    'setResizeMode',
    'setSubtitleStyle',
    'selectTrack',
    'addSubtitle',
    'enterPip',
    'brightness',
    'setBrightness',
    'volume',
    'setVolume',
    'requestNotifications',
    'setKeepScreenOn',
    'hasInterpolationModel',
    'importInterpolationModel',
    'streamingCacheUsage',
    'clearStreamingCache',
    'hasDetailHead',
    'writeDetailHead',
    'preload',
    'cancelPreload',
    'stop',
  };

  static const media3ViewParameters = <String>{
    'url',
    'itemId',
    'sessionId',
    'sourceMimeType',
    'reportContext',
    'title',
    'subtitle',
    'artworkUri',
    'headers',
    'mediaHeaders',
    'offlineCacheKey',
    'streamingCacheScopeKey',
    'offlineOnly',
    'externalSubtitles',
    'subtitlePolicy',
    'startPositionMs',
    'engine',
    'bufferPreset',
    'startupSpeedProfile',
    'startupBufferSeconds',
    'hlsPrefetchEnabled',
    'videoDecoderPreference',
    'audioDecoderPreference',
    'mediaSessionEnabled',
    'normalizeMovies',
    'boostDialogue',
    'exoLibassEnabled',
    'videoProcessing',
    'streamingCacheSizeBytes',
    'clearCacheAfterPlayback',
    'bufferTimeLimitSeconds',
    'bufferByteLimit',
    'audioOutputMode',
    'musicSoundEnabled',
    'isMusic',
    'isLive',
    'musicBandGains',
    'musicBassBoost',
    'musicSpatialAudio',
    'musicChannelMode',
    'musicBalance',
    'musicPreampDb',
    'musicSkipSilence',
    'mediaProxyRoute',
    'subtitleScale',
    'subtitleBold',
    'subtitleBottomPadding',
    'subtitleTopPadding',
    'subtitleBackgroundColor',
    'subtitleBackgroundOpacity',
    'subtitleDelayMilliseconds',
    'subtitleColor',
    'subtitleOpacity',
    'subtitleOutlineSize',
    'subtitleShadowOffset',
    'ignoreInvalidCertificates',
    'initialSpeed',
    'initialResizeMode',
    'initialSeekMode',
    'initialAudioStreamIndex',
    'initialSubtitleStreamIndex',
    'initialSubtitleDisabled',
  };

  static const media3SnapshotFields = <String>{
    'sessionId',
    'type',
    'positionMs',
    'durationMs',
    'bufferedPositionMs',
    'canSeek',
    'isPlaying',
    'isBuffering',
    'videoCodec',
    'audioCodec',
    'videoWidth',
    'videoHeight',
    'videoBitrate',
    'videoHdrFormat',
    'dvProfile',
    'dvPath',
    'renderPath',
    'interpolation',
    'interpolationActive',
    'interpolatedFrames',
    'audioOutput',
    'videoColorSpace',
    'videoColorRange',
    'videoColorTransfer',
    'assCorrectionUs',
    'normalization',
    'videoFrameRate',
    'videoDecoder',
    'audioDecoder',
    'inputBitrate',
    'videoHardware',
    'videoHardwareAvailable',
    'videoBitDepth',
    'renderedFrames',
    'droppedFrames',
    'audioSampleRate',
    'audioChannels',
    'audioBitrate',
  };

  static const offlineDownloadMethods = <String>{
    'enqueue',
    'configure',
    'pause',
    'resume',
    'retry',
    'remove',
    'status',
    'list',
    'storageStatus',
    'offlineIntegrity',
    'completedSource',
  };

  static const offlineDownloadFields = <String>{
    'id',
    'title',
    'state',
    'bytesDownloaded',
    'contentLength',
    'failureReason',
  };
}
