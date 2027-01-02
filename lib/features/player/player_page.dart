import '../../core/mcp/mcp_models.dart';
import '../../core/mcp/mcp_playback_bridge.dart';
import '../../player/mpv_buffer_policy.dart';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'crowd_segments.dart';
import 'playback_prewarm_controller.dart';
import 'viewing_policy.dart';
import 'audio_route_delay_store.dart';
import 'beat_calibration.dart';
import 'engine_switch_negotiation.dart';
import 'playback_session_options.dart';
import 'frame_preview.dart';
import 'watch_stats.dart';
import 'video_quality_selector.dart';
import '../../player/playback_channels.dart';

import 'dart:async';

import '../../core/network/playback_preload_gate.dart';

import 'watch_room.dart';
import 'syncplay/syncplay_client_stub.dart'
    if (dart.library.io) 'syncplay/syncplay_client_io.dart';
import 'syncplay/syncplay_engine.dart';
import 'syncplay/syncplay_models.dart';

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector/file_selector.dart';
import 'package:http/http.dart' as http;

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/app_version.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_motion.dart';
import 'cove_disc_launch_transition.dart';
import 'rolling_duration_text.dart';
import '../../ui/cove_cupertino_icons.dart';
import '../../ui/cove_player_icons.dart';
import '../../app/cove_settings.dart';
import '../../app/cove_activation_shortcuts.dart';
import '../../app/display_layout.dart';
import '../../app/platform_interactions.dart';
import '../../app/windows_window_controls.dart';
import '../../core/diagnostics/crash_report.dart';
import '../../core/diagnostics/crash_reporter.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/platform/safe_stream_cancel.dart';
import '../../core/storage/app_preferences.dart';
import '../../player/playback_startup_history.dart';
import '../../player/bluray_stream_stub.dart' if (dart.library.io) '../../player/bluray_stream_io.dart';
import '../../core/trakt/trakt_service.dart';
import 'player_toolbar_editor.dart';
import 'skip_segment_policy.dart';
import 'player_gesture_math.dart';
import 'subtitle_style_presets.dart';
import '../../features/library/cupertino_media_menu.dart';
import '../../features/library/media_item.dart';
import '../library/external_search_scope.dart';
import '../library/media_identity.dart';
import '../library/anime_tracking.dart';
import '../library/episode_mapping.dart';
import '../../features/library/assrt_subtitle_service.dart';
import '../../features/library/open_subtitles_service.dart';
import '../../features/library/media_image_request.dart';
import '../../features/library/media_server_repository.dart';
import '../../features/library/media_source.dart';
import '../../features/library/local_subtitle_text_cache.dart';
import '../badges/badge_svg.dart';
import '../badges/badge_catalog.dart';
import '../../features/library/playback_media_source.dart';
import '../../features/library/remote_subtitle.dart';
import '../../features/player/device_profile.dart';
import '../../features/player/danmaku/cove_danmaku_overlay.dart';
import '../../features/player/danmaku/surface_danmaku_overlay.dart';
import '../../features/player/danmaku/danmaku_cache.dart';
import '../../features/player/danmaku/danmu_api.dart';
import '../../features/player/danmaku/danmaku_file_importer.dart';
import '../../features/player/danmaku/danmaku_filter_rules_editor.dart';
import '../../features/player/danmaku/danmaku_models.dart';
import '../../features/player/danmaku/danmaku_parser.dart';
import '../../features/player/danmaku/danmaku_render_policy.dart';
import '../../features/player/danmaku/danmaku_settings_page.dart';
import '../../features/player/danmaku/http_danmaku_provider.dart';
import '../../features/player/danmaku/local_danmaku_probe.dart';
import '../../features/player/danmaku_episode_matcher.dart';
import '../../features/player/external_playback_policy.dart';
import '../../features/player/playback_diagnostic.dart';
import '../../features/player/playback_completion_policy.dart';
import '../../features/player/playback_inspector.dart';
import '../../features/player/emby_bif_thumbnails.dart';
import '../../features/player/jellyfin_trickplay.dart';
import '../../features/player/local_seek_thumbnail.dart';
import '../../features/player/player_setting_models.dart';
import '../../features/player/seek_step_picker.dart';
import '../../features/player/player_timeline.dart';
import '../../features/player/playback_run_guard.dart';
import '../../features/player/playback_runtime_selection.dart';
import '../../features/player/playback_session_reporter.dart';
import '../../features/player/offline_download.dart';
import 'offline_download_manifest.dart';
import 'series_downloads.dart';
import 'offline_playback_progress.dart';
import '../../features/player/server_playback_history_resume.dart';
import '../../features/player/playback_target.dart';
import '../../features/player/player_orientation_controller.dart';
import '../../features/player/player_device_status.dart';
import '../../features/player/player_shortcuts.dart';
import '../../features/player/sleep_timer.dart';
import '../../features/player/windows_player_window.dart';
import '../../features/player/windows_external_mpv_session.dart';
import '../../features/servers/server.dart';
import '../../features/servers/server_kind_icon.dart';
import '../../features/servers/session_controller.dart';
import '../../features/servers/server_icon_cache.dart';
import '../../ui/apple_theme.dart';
import '../../ui/color.dart';
import '../../ui/cove_cupertino_switch.dart';
import '../../ui/shape.dart';
import '../../ui/typography.dart';
import '../../player/media3_video.dart';
import '../../player/platform_channel_contract.dart';
import '../../player/subtitle_layout_policy.dart';
import '../../player/subtitle_playback_policy.dart';
import '../../player/subtitle_font_store.dart';
import '../../player/mpv_network_policy.dart';
import '../../player/mpv_online_cache.dart';
import '../../player/mpv_tls_relay.dart';
import '../../player/mpv_native_options_result.dart';
import '../../player/mpv_core_capabilities.dart';
import '../../player/volume_gain.dart';
import '../../player/mpv_video.dart';
import '../../player/anime4k_apply_failure.dart';
import '../../core/domain/anime4k_policy.dart';
import '../../core/domain/video_audio_processing.dart';
import '../../player/player_engine.dart';
import '../../player/playback_video_state.dart';
import '../../player/mdk_video.dart';
import '../../player/native_video_controller.dart';
import '../../player/native_playback_bridge.dart';
import 'trakt_playback_reporter.dart';
import 'simkl_playback_reporter.dart';
import 'wetrakr_playback_reporter.dart';
import 'simkl_playback_resume.dart';
import 'ai_subtitle_translator.dart';
import 'subtitle_chinese_conversion.dart';
import 'ai_subtitle_source_stub.dart'
    if (dart.library.io) 'ai_subtitle_source_io.dart';
import 'automatic_subtitle_cache_stub.dart'
    if (dart.library.io) 'automatic_subtitle_cache_io.dart';
import 'automatic_subtitle_conversion_stub.dart'
    if (dart.library.io) 'automatic_subtitle_conversion_io.dart';
import 'ai_speech_recognizer_stub.dart'
    if (dart.library.io) 'ai_speech_recognizer_io.dart';
import 'secondary_subtitle_loader_stub.dart'
    if (dart.library.io) 'secondary_subtitle_loader_io.dart';
import 'secondary_subtitle_content.dart';
part 'player_page_controls.dart';
part 'player_page_decoder.dart';
part 'player_page_versions.dart';
part 'player_page_control_danmaku.dart';
part 'player_page_control_subtitles.dart';
part 'player_page_control_selection.dart';
part 'player_page_control_options.dart';
part 'player_page_control_support.dart';
part 'player_page_control_surfaces.dart';
part 'player_page_control_support_models.dart';
part 'player_page_other_sources.dart';
part 'player_page_secondary_subtitles.dart';
part 'player_page_panels.dart';
part 'player_page_episode_strip.dart';
part 'player_page_timeline_panel.dart';
part 'player_page_timeline_markers.dart';
part 'player_page_events.dart';
part 'player_page_skip_options.dart';
part 'player_page_media_options.dart';

part 'player_page_slider.dart';

part 'player_page_control_layout.dart';
part 'player_page_touch_chrome.dart';
part 'player_page_transport.dart';
part 'player_page_timeline.dart';

part 'player_page_media_adjustments.dart';
part 'player_page_subtitle_adjustments.dart';
part 'player_page_swipes.dart';
part 'player_page_levels.dart';

part 'player_page_startup.dart';
part 'player_page_watch_progress.dart';
part 'player_page_crowd.dart';
part 'player_page_network_metadata.dart';
part 'player_page_preference_updates.dart';
part 'player_page_inspector_session.dart';
part 'player_page_disc.dart';
part 'player_page_native_events.dart';
part 'player_page_completion_recovery.dart';
part 'player_page_native_failure.dart';
part 'player_page_completion.dart';
part 'player_page_stream_refresh.dart';
part 'player_page_track_defaults.dart';
part 'player_page_control_visibility.dart';
part 'player_page_commands.dart';
part 'player_page_mcp.dart';
part 'player_page_track_selection.dart';
part 'player_page_feedback.dart';
part 'player_page_dialogs.dart';

part 'player_page_windows_drawer.dart';
part 'player_page_overlays.dart';
part 'player_gesture_feedback.dart';
part 'player_page_windows_tabs.dart';
part 'player_page_windows_info.dart';
part 'player_page_windows_progress.dart';
part 'player_page_windows_hud.dart';
part 'player_page_playback_actions.dart';
part 'player_page_engine_switch.dart';

part 'player_page_view.dart';
part 'player_page_watch.dart';
part 'player_page_interactions.dart';
part 'player_page_danmaku_actions.dart';
part 'player_page_danmaku_matching.dart';
part 'player_page_danmaku_search.dart';
part 'player_page_subtitle_actions.dart';
part 'player_page_subtitle_translation.dart';
part 'player_page_subtitle_external.dart';
part 'player_page_subtitle_search.dart';
part 'player_page_pip_actions.dart';
part 'player_page_cast_actions.dart';
part 'player_page_session_reporting.dart';
part 'player_page_windows_actions.dart';

const _localPlaybackServer = Server(
  id: 'local-media',
  kind: ServerKind.jellyfin,
  url: 'http://localhost',
  token: '',
  userId: 'local',
  userName: 'Local',
  deviceId: 'local',
  serverName: '本地媒体',
);

const _subtitleFileTypeGroup = XTypeGroup(
  label: 'Subtitle',
  extensions: <String>[
    'srt',
    'vtt',
    'ass',
    'ssa',
    'smi',
    'sami',
    'sub',
    'sup',
    'idx',
  ],
  mimeTypes: <String>[
    'application/x-subrip',
    'text/plain',
    'text/vtt',
    'text/x-ssa',
  ],
  uniformTypeIdentifiers: <String>['public.text', 'public.subtitle'],
  webWildCards: <String>[
    '.srt',
    '.vtt',
    '.ass',
    '.ssa',
    '.smi',
    '.sami',
    '.sub',
    '.sup',
    '.idx',
  ],
);

const _vobSubDataFileTypeGroup = XTypeGroup(
  label: 'VobSub data',
  extensions: <String>['sub'],
);

const _explicitDanmakuTrackId = 'explicit';
const _sourceDanmakuTrackId = 'source-provider';
const _apiDanmakuTrackId = 'api-provider';
const _embyDanmakuTrackPrefix = 'emby-plugin:';

DanmakuComment _offsetDanmakuComment(DanmakuComment comment, int milliseconds) {
  if (milliseconds == 0) return comment;
  return DanmakuComment(
    start: comment.start + Duration(milliseconds: milliseconds),
    text: comment.text,
    type: comment.type,
    duration: comment.duration,
    color: comment.color,
    fontSize: comment.fontSize,
    count: comment.count,
    gradient: comment.gradient,
    strokeGradient: comment.strokeGradient,
    extra: comment.extra,
  );
}

MediaItem _localMediaItem(MediaResource resource) => MediaItem(
  id: resource.ref.resourceId,
  name: resource.title,
  type: resource.kind == MediaResourceKind.audio ? 'Audio' : 'Video',
  isFolder: false,
  runtimeTicks: resource.duration?.inMicroseconds == null
      ? null
      : resource.duration!.inMicroseconds * 10,
  resumeTicks: resource.userState.resumePosition.inMicroseconds * 10,
  isFavorite: resource.userState.isFavorite,
  isPlayed: resource.userState.isPlayed,
);

String? localDirectorySelectionScope(MediaResource resource, Uri sourceUrl) {
  final rawPath = sourceUrl.path.isNotEmpty
      ? sourceUrl.path
      : resource.ref.resourceId;
  final normalized = rawPath.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  if (slash <= 0) return null;
  return normalized.substring(0, slash);
}

PlayerSource _localPlayerSource(
  MediaResource resource,
  MediaPlayback playback,
  List<DanmakuComment> danmakuComments,
) => PlayerSource(
  url: playback.uri,
  title: resource.title,
  mediaHeaders: playback.headers,
  danmakuProvider:
      probeSiblingLocalDanmakuProvider(playback.uri) ??
      (playback.danmakuUri != null
          ? HttpDanmakuProvider(
              playback.danmakuUri!,
              headers: playback.danmakuHeaders,
            )
          : null),
  externalSubtitles: playback.externalSubtitles
      .map(
        (subtitle) => PlayerSubtitle(
          url: subtitle.uri,
          label: subtitle.label,
          codec: subtitle.codec,
          companionUrl: subtitle.companionUri,
          selectedByDefault: subtitle.selectedByDefault,
          cues: subtitle.cues,
        ),
      )
      .toList(growable: false),
  externalAudioTracks: deduplicatePlayerAudioTracks(
    playback.externalAudioTracks.map(
      (track) => PlayerAudioTrack(
        url: track.uri,
        label: track.label,
        codec: track.codec,
        language: track.language,
        selectedByDefault: track.selectedByDefault,
      ),
    ),
  ),
  externalAudioFailures: [
    for (final entry in playback.externalAudioFailures.indexed)
      PlayerAudioTrackFailure(
        label: entry.$2.label,
        codec: entry.$2.codec,
        language: entry.$2.language,
        message: entry.$2.message,
        sourceKey: 'source:${entry.$1}',
      ),
  ],
  danmakuComments: danmakuComments,
);

List<PlayerSubtitle> _externalSubtitlesForTarget(
  PlaybackTarget target, {
  int? primarySubtitleStreamIndex,
  int? secondarySubtitleStreamIndex,
  int? burnedSubtitleStreamIndex,
  bool subtitlesDisabled = false,
}) {
  final effectivePrimarySubtitleStreamIndex = subtitlesDisabled
      ? null
      : primarySubtitleStreamIndex ??
            target.subtitleStreams
                .where((stream) => stream.isDefault)
                .map((stream) => stream.index)
                .firstOrNull;
  final subtitles = <String, PlayerSubtitle>{};
  for (final index in [
    effectivePrimarySubtitleStreamIndex,
    secondarySubtitleStreamIndex,
  ]) {
    final subtitle = target.playbackSidecar(index);
    if (subtitle == null ||
        subtitle.streamIndex == burnedSubtitleStreamIndex ||
        !_supportsNativeSidecarSubtitle(subtitle.codec, url: subtitle.url)) {
      continue;
    }
    subtitles[subtitle.url.toString()] = PlayerSubtitle(
      url: subtitle.url,
      label: subtitle.label,
      codec: subtitle.codec,
      selectedByDefault:
          !subtitlesDisabled &&
          subtitle.streamIndex == effectivePrimarySubtitleStreamIndex,
      cues: const [],
    );
  }
  return subtitles.values.toList(growable: false);
}

bool _supportsNativeSidecarSubtitle(String? codec, {Uri? url}) {
  final declaredCodec = codec?.trim().toLowerCase();
  final value = declaredCodec == null || declaredCodec.isEmpty
      ? url?.pathSegments.lastOrNull?.split('.').last.toLowerCase()
      : declaredCodec;
  return isTextSubtitleCodec(value) ||
      const {'pgs', 'sup', 'pgssub', 'hdmv_pgs_subtitle'}.contains(value);
}

bool _supportsIndependentSecondarySubtitle(String? codec, {Uri? url}) {
  final declaredCodec = codec?.trim().toLowerCase();
  final value = declaredCodec == null || declaredCodec.isEmpty
      ? url?.pathSegments.lastOrNull?.split('.').last.toLowerCase()
      : declaredCodec;
  return _supportsNativeSidecarSubtitle(codec, url: url) ||
      const {'sub', 'microdvd', 'idx', 'vobsub'}.contains(value) ||
      (url?.pathSegments.isNotEmpty == true &&
          url!.pathSegments.last.toLowerCase().endsWith('.idx'));
}

List<PlayerSubtitle> _mergePlayerSubtitles(
  Iterable<PlayerSubtitle> first,
  Iterable<PlayerSubtitle> second,
) {
  final values = <String, PlayerSubtitle>{};
  for (final subtitle in first.followedBy(second)) {
    values.putIfAbsent(subtitle.url.toString(), () => subtitle);
  }
  return values.values.toList(growable: false);
}

PlaybackTarget _localPlaybackTarget(
  MediaResource resource,
  MediaPlayback playback,
) => PlaybackTarget(
  itemId: resource.ref.resourceId,
  mediaSourceId: resource.ref.sourceId,
  playSessionId: 'local-${resource.ref.hashCode}',
  playMethod: 'DirectPlay',
  source: playback.uri,
  mediaHeaders: playback.headers,
  externalSubtitles: const [],
  mediaDuration: resource.duration,
  resumePosition: playback.resumePosition,
);

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.source,
    required this.server,
    this.sessionController,
    required this.target,
    required this.engine,
    this.mdkControllerFactory,
    this.requestedEngine,
    this.initialEngineReason,
    required this.preferences,
    required this.playbackPreferences,
    this.initialMaxStreamingBitrateMbps,
    this.queue = const [],
    this.loadEpisodeQueue = false,
    this.orientationController,
    this.initialDeviceStatus = const PlayerDeviceStatus(),
    this.queueIndex = 0,
    this.initialAudioStreamIndex,
    this.initialSubtitleStreamIndex,
    this.subtitleInitiallyDisabled = false,
    this.mediaSourceLocked = false,
    this.mediaItem,
    this.simklPlayback,
    this.danmuApiEndpoints = const [],
    this.initialDanmakuEnabled,
    this.localSession,
    this.explicitLocalQueue = false,
    this.onLocalPlaybackResult,
  });

  factory PlayerPage.local({
    Key? key,
    required LocalPlaybackSession session,
    required AppPreferences preferences,
    MdkVideoController Function()? mdkControllerFactory,
    PlayerEnginePreference? engine,
    bool explicitQueue = false,
    ValueChanged<LocalPlaybackResult>? onResult,
    List<DanmakuComment> danmakuComments = const [],
    bool? initialDanmakuEnabled,
  }) {
    final current = _localMediaItem(session.resource);
    return PlayerPage(
      key: key,
      source: _localPlayerSource(
        session.resource,
        session.playback,
        danmakuComments,
      ),
      server: _localPlaybackServer,
      target: _localPlaybackTarget(session.resource, session.playback),
      engine: engine ?? preferences.playerEngine,
      mdkControllerFactory: mdkControllerFactory,
      preferences: preferences,
      playbackPreferences: preferences.playbackPreferences(),
      queue: session.queue.items.map(_localMediaItem).toList(growable: false),
      queueIndex: session.queue.currentIndex,
      mediaItem: current,
      initialDanmakuEnabled: initialDanmakuEnabled,
      localSession: session,
      explicitLocalQueue: explicitQueue,
      onLocalPlaybackResult: onResult,
    );
  }

  final PlayerSource source;
  final Server server;
  final SessionController? sessionController;
  final PlaybackTarget target;
  final PlayerEnginePreference engine;
  final MdkVideoController Function()? mdkControllerFactory;
  final PlayerEnginePreference? requestedEngine;
  final String? initialEngineReason;
  final AppPreferences preferences;
  final PlaybackPreferences playbackPreferences;
  final int? initialMaxStreamingBitrateMbps;
  final List<MediaItem> queue;
  final bool loadEpisodeQueue;
  final PlayerOrientationController? orientationController;
  final PlayerDeviceStatus initialDeviceStatus;
  final int queueIndex;
  final int? initialAudioStreamIndex;
  final int? initialSubtitleStreamIndex;
  final bool subtitleInitiallyDisabled;
  final bool mediaSourceLocked;
  final MediaItem? mediaItem;
  final SimklPlaybackSelection? simklPlayback;
  final List<DanmuApiEndpoint> danmuApiEndpoints;
  final bool? initialDanmakuEnabled;
  final LocalPlaybackSession? localSession;
  final bool explicitLocalQueue;
  final ValueChanged<LocalPlaybackResult>? onLocalPlaybackResult;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

typedef LocalPlaybackResult = ({
  MediaResourceRef? resource,
  Duration? position,
  Duration? duration,
  bool completed,
  String status,
});

enum _CompletionBehavior { stop, next, repeatOne, repeatAll }

enum _VerticalGesture { brightness, volume }

enum _SinglePointerGesture { seek, vertical }

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  WatchRoom? _room;
  SyncplayClient? _syncplay;
  final _syncplayEngine = SyncplayEngine();
  static int _nextMedia3OwnerId = 0;

  final int _media3OwnerId = _nextMedia3OwnerId++;
  final _repository = MediaServerRepository();
  final MpvVideoController _mpvController = MpvVideoController();
  MdkVideoController? _mdkController;
  MdkVideoController get _activeMdkController => _mdkController ??=
      widget.mdkControllerFactory?.call() ?? MdkVideoController();
  late final NativePlaybackBridge _nativeBridge = NativePlaybackBridge(
    onCommand: (command, arguments) =>
        command == 'stop' ? _leavePlayer() : _control(command, arguments),
    onPip: (enabled) {
      if (!mounted || !_usesMdk) return;
      setState(() {
        _isInPictureInPicture = enabled;
        if (!enabled && _restoreControlsAfterPip) _showControls = true;
      });
    },
  );
  final JellyfinTrickplayLoader _trickplayLoader = JellyfinTrickplayLoader();
  final LocalSeekThumbnail _localSeekThumbnail = LocalSeekThumbnail();
  int? _localThumbnailGeneration;
  final EmbyBifThumbnailLoader _embyBifLoader = EmbyBifThumbnailLoader();
  StreamSubscription<Map<dynamic, dynamic>>? _events;
  Future<void>? _eventsCancellation;
  PlaybackSessionReporter? _nativeReporter;
  ({int run, Future<void> future})? _pendingNativeCompletion;
  final Set<Future<void>> _pendingNativeStops = {};
  final Set<Future<void>> _pendingReplacementStops = {};
  late PlayerEnginePreference _engine;
  late PlaybackRuntime _runtime;
  Timer? _hideControlsTimer;
  Timer? _deviceStatusTimer;
  Timer? _localProgressCheckpoint;
  Timer? _nextEpisodeTimer;
  Timer? _primaryMediaStartupTimer;
  Duration _position = Duration.zero;
  late final bool _privatePlayback;
  Duration _duration = Duration.zero;
  Duration _bufferedPosition = Duration.zero;
  bool _canSeek = false;
  bool _playing = true;
  final Map<TraktService, int> _completedHistoryAccounts = {};
  final Map<TraktService, int> _historyAttempts = {};
  late final TraktPlaybackReporter _traktPlaybackReporter;
  WeTrakrPlaybackReporter? _weTrakr;
  late final SimklPlaybackReporter _simklPlaybackReporter;
  SimklPlaybackSelection? _simklPlayback;
  bool _showControls = true;
  bool _restoreControlsAfterPip = false;
  bool _showPlaybackStatistics = false;
  Timer? _playbackStatisticsTimer;
  final ValueNotifier<int> _playbackStatisticsRefresh = ValueNotifier(0);
  final ValueNotifier<int> _trackPanelRevision = ValueNotifier(0);
  bool _controlsLocked = false;
  bool _controlsHaveFocus = false;
  int _openControlPanels = 0;
  int _openSidePanels = 0;
  bool _buffering = true;
  bool _orientationLocked = false;
  bool _windowsFullscreen = false;
  bool _dimSecondaryDisplays = false;
  bool? _lastTaskbarVisible;
  bool? _lastTaskbarPlaying;
  bool? _lastTaskbarHasPrevious;
  bool? _lastTaskbarHasNext;
  bool _dynamicBlackBarCropEnabled = false;
  Timer? _rightArrowHoldTimer;
  bool _keyboardTempSpeedActive = false;
  WindowsPlayerWindowMode _windowsPlayerWindowMode =
      WindowsPlayerWindowMode.main;
  bool _windowsPlayerWindowAlwaysOnTop = false;
  late final _orientationController =
      widget.orientationController ?? PlayerOrientationController();
  late _CompletionBehavior _completionBehavior;
  late bool _lastAutoPlayNext;
  double _speed = 1;
  double _lastAppliedManualSpeed = 1;
  int _speedChangeGeneration = 0;
  int _speedRequestGeneration = 0;
  Future<void> _speedDispatchTail = Future<void>.value();
  final _routeDelay = AudioRouteDelayStore();
  int _audioDelayChangeGeneration = 0;
  Future<void> _audioDelayChange = Future<void>.value();
  double _volume = 100;
  double _lastAudibleVolume = 100;
  double _longPressSpeedValue = 1;
  double _longPressSpeedStart = 1;
  bool _longPressSpeedActive = false;
  bool _showLongPressSpeedHint = false;
  bool _mirror=false;
  String _resizeMode = 'fit';
  int _resizeModeChangeGeneration = 0;
  double _videoZoom = 1;
  double? _pinchZoomStart;
  bool _pinchZoomActive = false;
  late String _lastPreferredResizeMode;
  late MusicSoundPreferences _lastMusicSoundPreferences;
  int _musicCacheRequestedRun = -1;
  late bool _lastMusicCacheEnabled;
  late double _lastPreferredDefaultSpeed;
  late TrackLanguagePreference _lastPreferredAudioLanguage;
  late TrackLanguagePreference _lastPreferredSubtitleLanguage;
  late TrackLanguagePreference _lastPreferredSecondarySubtitleLanguage;
  late SubtitleChineseConversionPreference _lastSubtitleChineseConversion;
  int _automaticPrimarySubtitleGeneration = 0;
  int _automaticSecondarySubtitleGeneration = 0;
  Completer<void>? _automaticPrimarySubtitleAbort;
  Completer<void>? _automaticSecondarySubtitleAbort;
  Object _automaticSubtitleCacheOwner = Object();
  int _automaticSubtitleCacheRun = -1;
  final Map<String, _AutomaticSubtitleBinding> _automaticSubtitleBindings = {};
  final Set<String> _automaticSubtitleAttempts = {};
  final Set<String> _automaticSubtitleCommitting = {};
  _Track? _automaticSubtitleOriginalPrimary;
  _Track? _automaticSubtitleOriginalSecondary;
  _AutomaticSubtitleBinding? _automaticPrimaryPendingSelection;
  bool _automaticPrimaryRestoring = false;
  List<_Track> _audioTracks = const [];
  List<PlayerAudioTrackFailure> _externalAudioFailures = const [];
  List<_Track> _subtitleTracks = const [];
  MpvCoreCapabilities _mpvCoreCapabilities =
      const MpvCoreCapabilities.unknown();
  Anime4kPlan? _mpvAnime4kPlan;
  List<DanmakuTrack> _danmakuTracks = const [];
  List<DanmakuTrack>? _activeDanmakuTrackSource;
  List<DanmakuComment> _activeDanmakuCommentsCache = const [];
  List<DanmakuComment>? _danmakuHeatmapSource;
  Duration? _danmakuHeatmapDuration;
  List<double> _danmakuHeatmapCache = const [];
  var _sessionDanmakuEnabled = false;
  var _loadingDanmakuFromApi = false;
  var _loadingEmbyDanmaku = false;
  var _embyDanmakuLoadGeneration = 0;
  Completer<void>? _embyDanmakuAbort;
  var _danmakuLoadState = _DanmakuLoadState.idle;
  String? _danmakuLoadError;
  var _danmakuLoadGeneration = 0;
  var _subtitleOperationInProgress = false;
  var _subtitleOperationGeneration = 0;
  final _aiSubtitleTranslator = AiSubtitleTranslator();
  final _aiSubtitleSource = AiSubtitleSource();
  final _aiSpeechRecognizer = AiSpeechRecognizer();
  _AiTranslationSession? _aiTranslationSession;
  Completer<void>? _wholeSubtitleAbort;
  bool Function()? _wholeSubtitleStillCurrent;
  bool _flutterSubtitleFontLoaded = false;
  String? _lastFlutterSubtitleFontPath;
  bool _aiUsageWarningShown = false;
  double? _seekPreview;
  String? _seekGestureLabel;
  double? _gestureSeekStart;
  bool _cancelHorizontalSeek = false;
  Timer? _pendingVideoTap;
  Offset? _firstVideoTap;
  bool _firstTapMouse = false;
  final _twoFinger = TwoFingerTaps();
  Timer? _zoomHintTimer;
  bool _zoomHint = false;
  final _levels = _GestureLevels();
  Timer? _seekBurstTimer;
  int _seekBurstSeconds = 0;
  int _seekBurstTargetMs = 0;
  bool _gestureStartedInSystemEdge = false;
  final Set<int> _playerTouchPointers = {};
  bool _gestureHadMultiplePointers = false;
  bool _gestureCancelled = false;
  Offset _singlePointerMovement = Offset.zero;
  Offset _singlePointerStart = Offset.zero;
  double? _seekSliderStart;
  double _gestureSeekDelta = 0;
  static const _remotePreviewDelay = Duration(milliseconds: 300);
  Timer? _thumbnailTimer;
  int _thumbnailGeneration = 0;
  late int _lastControlOverlayDurationSeconds;
  late bool _lastShowSeekThumbnail;
  Uint8List? _seekThumbnail;
  int? _seekThumbnailPositionMs;
  int? _seekOverridePositionMs;
  DateTime? _seekOverrideUntil;
  int _seekGeneration = 0;
  final FocusNode _remoteFocusNode = FocusNode();
  PointerDeviceKind? _lastPlayerPointerKind;
  late PlayerSource _source;
  final List<MediaPlayback> _ownedPlaybackPlans = [];
  final PlayerTimelineCache _timelineCache = PlayerTimelineCache();
  late PlaybackTarget _target;
  ({int run, int? audio, int? subtitle})? _negotiatedTracks;
  late Server _activeServer;
  late PlaybackSessionOptions _sessionOptions;
  int _playbackMetadataGeneration = 0;
  MediaItem? _currentItem;
  bool _hasSeasonMarkers = false;
  String? _manualMarkerItemId;
  int _manualMarkerGeneration = 0;
  Duration? _manualIntroStart;
  Duration? _manualIntroEnd;
  Duration? _manualIntroDraftStart;
  Duration? _manualOutroStart;
  MediaItem? _programDetailItem;
  late int _queueIndex;
  late List<MediaItem> _queue;
  var _switchingItem = false;
  var _completedDuringItemSwitch = false;
  var _localPlaybackCompleted = false;
  Future<void> _localProgressWrite = Future<void>.value();
  _PreviousPlaybackSource? _previousPlaybackSource;
  var _isLeaving = false;
  final _playbackFeedbackMessengerKey = GlobalKey<ScaffoldMessengerState>();

  // State 的 context 位于播放器局部暗色主题之外。
  BuildContext get _playerModalContext =>
      _playbackFeedbackMessengerKey.currentContext ?? context;

  CoveFeedbackHandle? _playbackErrorFeedback;
  ({String message, CoveFeedbackAction action, bool decoderFailure})?
  _playbackRetry;
  var _windowsSideDrawerOpen = false;
  var _windowsSideDrawerTab = 0;
  var _windowsSideDrawerHoldingPanel = false;
  Timer? _windowsOsdTimer;
  String? _windowsOsdMessage;
  var _windowsOsdSeverity = CoveFeedbackSeverity.info;
  CoveFeedbackAction? _windowsOsdAction;
  Future<void>? _leaveTask;
  late final AsyncCallback _windowsOpenMediaExit = _leavePlayer;
  var _showedEngineFallback = false;
  PlaybackRunToken? _refreshingRun;
  var _refreshedCurrentStream = false;
  var _remoteDirectFallbackAttempted = false;
  var _switchingEngine = false;
  StreamSubscription<dynamic>? _castEventChanges;
  int _castRequestSerial = 0;
  String? _activeCastRequestId;
  int? _activeCastPlaybackRun;
  bool _castBusy = false;
  bool _castTranscodeRetryAttempted = false;
  bool _activeCastForceTranscode = false;
  final PlaybackRunGuard _playbackRuns = PlaybackRunGuard();
  var _nativePrimaryMediaOpened = false;
  int? _mpvTlsRetryRun;
  int? _mpvDirectRetryRun;
  int? _mpvSoftwareRetryRun;
  var _media3PrimaryMediaOpened = false;
  ({
    PlaybackTarget target,
    DateTime expires,
    PlaybackRuntime runtime,
    String? version,
  })?
  _preparedEpisode;
  String? _nextPreloadSession;
  int? _nextPreloadAttemptId;
  MpvTlsRelay? _mpvPreloadRelay;
  Completer<void>? _nextPreloadAbort;
  int _nextPreloadGeneration = 0;
  bool _nextPreloadResolving = false;
  late bool _lastNextPreloadAvailable;
  var _primaryFirstFrameRendered = false;
  bool _startupSuspended = false;
  final Stopwatch _media3StartupElapsed = Stopwatch();
  Stopwatch? _episodeSwitchTimer;
  Duration _media3StartupDeadline = Duration.zero;
  var _startupTimeoutRetryUsed = false;
  final Set<String> _attemptedMediaSourceIds = {};
  bool _triedAlternateRoute = false;
  bool _episodeSwipe = false;
  var _isInPictureInPicture = false;
  var _appliedAudioLanguage = false;
  var _appliedSubtitleLanguage = false;
  var _appliedSecondarySubtitleLanguage = false;
  var _appliedInitialAudioSelection = false;
  var _appliedInitialSubtitleSelection = false;
  var _subtitleChoiceRun = 0;
  var _audioChoiceRun = 0;
  PlaybackSourceFingerprint? _preferredSourceFingerprint;
  PlaybackSelectionPreference? _localSavedSelection;
  late bool _mediaSourceLocked;
  int? _preferredAudioStreamIndex;
  int? _preferredSubtitleStreamIndex;
  int? _preferredSecondarySubtitleStreamIndex;
  bool _secondarySubtitleSelectionDisabled = false;
  List<MediaSubtitleCue> _nonMpvSecondaryCues = const [];
  Duration _nonMpvSecondaryLongestCue = Duration.zero;
  List<SecondarySubtitleImageFrame> _nonMpvSecondaryImages = const [];
  String _embeddedSecondaryText = '';
  List<SecondarySubtitleImage> _embeddedSecondaryImages = const [];
  int? _embeddedSecondaryId;
  StreamSubscription<dynamic>? _embeddedSecondaryEvents;
  DateTime? _lastEmbeddedSecondarySync;
  _Track? _nonMpvSecondaryTrack;
  int _nonMpvSecondarySelectionGeneration = 0;
  int? get _sessionMaxStreamingBitrateMbps => _sessionOptions.maxBitrateMbps;
  PlaybackSubtitleMode get _subtitleMode => _sessionOptions.subtitleMode;
  String? get _playbackRouteUrl => _sessionOptions.routeUrl;
  late bool _subtitleSelectionDisabled;
  final Set<String> _skippedSegmentIds = {};
  static const _undoSeconds = 5;
  Timer? _skipUndoTimer;
  ({int run, Duration position, String label, int seconds})? _skipUndo;
  bool _completionDuringSkip = false;
  int? _nextEpisodeSeconds;
  _VerticalGesture? _verticalGesture;
  _SinglePointerGesture? _singlePointerGesture;
  var _verticalGestureGeneration = 0;
  double? _verticalGestureStart;
  double _verticalGestureDelta = 0;
  double? _systemLevel;
  double? _pendingMediaBrightness;
  Timer? _systemLevelTimer;
  Timer? _remoteSeekRepeatTimer;
  LogicalKeyboardKey? _remoteSeekRepeatKey;
  var _remoteSeekRepeatDelta = 0;
  var _remoteSeekRepeatInFlight = false;
  final PlaybackSessionDiagnostics _sessionDiagnostics =
      PlaybackSessionDiagnostics();
  late PlaybackInspectorSnapshot _inspectorSnapshot;
  final _stallWindow = _PlaybackStallWindow();
  int? _pauseOnFrameRun;
  DecoderPreference? _pendingDecoder;
  bool _changingDecoder = false;
  var _inspectorHasStarted = false;
  var _appVersion = CoveAppVersion.fallback;
  late final SleepTimerController _sleepTimer;
  late PlayerDeviceStatus _deviceStatus = widget.initialDeviceStatus;
  late final Widget _playbackStatisticsOverlay = IgnorePointer(
    child: RepaintBoundary(
      child: ValueListenableBuilder<int>(
        valueListenable: _playbackStatisticsRefresh,
        builder: (context, revision, child) => _PlaybackStatisticsOverlay(
          snapshot: _inspectorSnapshot,
          selection: _playbackSelectionFields(context.l10n),
          clock: _clock,
          deviceStatus: _deviceStatus,
          playbackSpeed: _speed,
        ),
      ),
    ),
  );

  bool get _isLocalPlayback => widget.localSession != null;
  bool get _isServerPlayback => !_isLocalPlayback && !_source.offlineOnly;

  bool get _supportsSecondarySubtitle => _usesMpv
      ? _mpvCoreCapabilities.supports(MpvCoreCapability.secondarySubtitle)
      : _isAndroid;

  bool get _supportsSecondarySubtitleScale => _usesMpv
      ? _mpvCoreCapabilities.supports(
              MpvCoreCapability.secondarySubtitleScale,
            ) ||
            _mpvCoreCapabilities.supports(MpvCoreCapability.secondarySubtitle)
      : _isAndroid;

  bool get _canUseTouchGestures =>
      !_isLeaving && !_controlsLocked && !_isInPictureInPicture;

  bool get _isTouchGestureInput =>
      !_isWindows || _lastPlayerPointerKind == PointerDeviceKind.touch;

  void _onPlayerPointerDown(PointerDownEvent event) {
    _lastPlayerPointerKind = event.kind;
    if (event.kind == PointerDeviceKind.touch) {
      if (_playerTouchPointers.isEmpty) {
        _gestureHadMultiplePointers = false;
        _singlePointerStart = event.localPosition;
        _gestureCancelled = false;
        _gestureStartedInSystemEdge = _isInSystemGestureEdge(
          event.localPosition,
        );
      }
      _playerTouchPointers.add(event.pointer);
      if (_playerTouchPointers.length > 1) _gestureHadMultiplePointers = true;
    }
    if (!_isWindows ||
        _isLeaving ||
        _controlsLocked ||
        !_canSeek ||
        event.kind != PointerDeviceKind.mouse) {
      return;
    }
    final button = smallestButton(event.buttons);
    if (button == kBackMouseButton) {
      unawaited(
        _seekBy(-widget.preferences.playerUiPreferences.rewindSeconds * 1000),
      );
    } else if (button == kForwardMouseButton) {
      unawaited(
        _seekBy(widget.preferences.playerUiPreferences.forwardSeconds * 1000),
      );
    }
  }

  void _onPlayerPointerUp(PointerUpEvent event) {
    _playerTouchPointers.remove(event.pointer);
  }

  void _onPlayerPointerCancel(PointerCancelEvent event) {
    if (!_playerTouchPointers.remove(event.pointer)) return;
    _gestureCancelled = true;
    if (_seekSliderStart != null) _clearSeekPreview();
  }

  BlurayStream? _indexedDisc;
  Uri? _discTransport;
  bool get _isBlurayIso {
    if (kIsWeb || _target.isLive || _target.playMethod == 'Transcode') {
      return false;
    }
    if (_source.url.path.toLowerCase().endsWith('.iso')) return true;
    if (_isLocalPlayback) return _source.title.toLowerCase().endsWith('.iso');
    if (_target.playMethod != 'DirectPlay' &&
        !_source.url.queryParameters.entries.any(
          (entry) =>
              entry.key.toLowerCase() == 'static' &&
              entry.value.toLowerCase() == 'true',
        )) {
      return false;
    }
    final version = _target.mediaSources
        .where((source) => source.id == _target.mediaSourceId)
        .firstOrNull;
    return version?.container?.toLowerCase() == 'iso' ||
        (version?.fileName?.toLowerCase().endsWith('.iso') ?? false);
  }

  bool get _usesMpv => _engine == PlayerEnginePreference.mpv;
  bool get _usesMdk => _engine == PlayerEnginePreference.mdk;
  bool get _usesNativeVideo => _usesMpv || _usesMdk;
  String get _engineLabel => _runtime == PlaybackRuntime.webBrowser
      ? 'Web'
      : _usesMdk
      ? 'MDK'
      : _usesMpv
      ? 'MPV'
      : 'Media3';

  String get _requestedEngineLabel =>
      switch (widget.requestedEngine ?? widget.engine) {
        PlayerEnginePreference.automatic => 'automatic',
        PlayerEnginePreference.exoPlayer => 'Media3',
        PlayerEnginePreference.mpv => 'MPV',
        PlayerEnginePreference.mdk => 'MDK',
      };

  bool get _requestDvCorrection =>
      _usesMpv &&
      (_detectedP5Run == _playbackRuns.run ||
          (_preferences.mpvDolbyVisionFixEnabled &&
              _inspectorUsesSourceVideoMetadata &&
              _target.videoHdrFormat == 'Dolby Vision'));

  int? _detectedP5Run;

  String? get _decoderRequest =>
      _usesMdk || _runtime == PlaybackRuntime.webBrowser
      ? null
      : _usesMpv
      ? (_requestDvCorrection
            ? (_currentDecoder == DecoderPreference.hardwareCopy
                  ? 'hardwareCopy (DV)'
                  : 'software (DV)')
            : _currentDecoder.name)
      : _currentDecoder.name;
  NativeVideoController get _nativeController =>
      _usesMdk ? _activeMdkController : _mpvController;

  bool get _supportsInSessionEngineSwitch =>
      (_isWindows && _runtime != PlaybackRuntime.webBrowser) ||
      (_isAndroid && !_isLocalPlayback && !_source.offlineOnly);

  bool get _canRecoverMedia3WithMpv =>
      _supportsInSessionEngineSwitch ||
      (_isAndroid &&
          _isLocalPlayback &&
          _runtime == PlaybackRuntime.androidMedia3);

  void _refreshView(VoidCallback change) => setState(change);
  final _fallbackBudget = EpisodeFallbackBudget();
  bool _tryEngineFallback(String reason) {
    final option = widget.preferences.playbackFallbackEngine;
    if (option == PlaybackFallbackEngine.off ||
        _pendingDecoder != null ||
        _switchingItem ||
        _switchingEngine ||
        _refreshingStream ||
        _isLeaving) {
      return false;
    }
    final target = option == PlaybackFallbackEngine.mpv
        ? PlayerEnginePreference.mpv
        : PlayerEnginePreference.mdk;
    if (_engine == target ||
        (_isBlurayIso && target != PlayerEnginePreference.mpv) ||
        !(_supportsInSessionEngineSwitch || (_isAndroid && _isLocalPlayback))) {
      return false;
    }
    if (!_fallbackBudget.take(_target.itemId)) return false;
    showCoveFeedback(context, '播放失败，正在切换至 ${target.name.toUpperCase()}');
    unawaited(_switchPlaybackEngine(target, reason: reason));
    return true;
  }

  void _updatePlayerState(VoidCallback update) {
    final audio = _audioTracks;
    final currentItem = _currentItem;
    final target = _target;
    final externalSubtitles = _source.externalSubtitles;
    final subtitles = _subtitleTracks;
    final secondary = _nonMpvSecondaryTrack;
    final danmaku = _danmakuTracks;
    final danmakuEnabled = _sessionDanmakuEnabled;
    final danmakuState = _danmakuLoadState;
    final danmakuError = _danmakuLoadError;
    final loadingEmbyDanmaku = _loadingEmbyDanmaku;
    final subtitleOperation = _subtitleOperationInProgress;
    final aiTranslation = _aiTranslationSession?.active == true;
    setState(update);
    if (!identical(audio, _audioTracks) ||
        !identical(currentItem, _currentItem) ||
        !identical(target, _target) ||
        !identical(externalSubtitles, _source.externalSubtitles) ||
        !identical(subtitles, _subtitleTracks) ||
        !identical(secondary, _nonMpvSecondaryTrack) ||
        !identical(danmaku, _danmakuTracks) ||
        danmakuEnabled != _sessionDanmakuEnabled ||
        danmakuState != _danmakuLoadState ||
        danmakuError != _danmakuLoadError ||
        loadingEmbyDanmaku != _loadingEmbyDanmaku ||
        subtitleOperation != _subtitleOperationInProgress ||
        aiTranslation != (_aiTranslationSession?.active == true)) {
      _trackPanelRevision.value++;
    }
    if (subtitleOperation && !_subtitleOperationInProgress) {
      scheduleMicrotask(() {
        if (mounted && !_isLeaving) _observeAutomaticSubtitleTracks();
      });
    }
  }

  PlaybackPreferences get _preferences =>
      widget.preferences.playbackPreferences();

  MediaDisplayPreference get _mediaDisplayPreference => widget.preferences
      .mediaDisplayPreference(_activeServer.id, _target.itemId);

  double get _subtitleScale =>
      _mediaDisplayPreference.subtitleScale ?? _preferences.subtitleScale;
  double get _secondarySubtitleScale =>
      _mediaDisplayPreference.secondarySubtitleScale ??
      _preferences.secondarySubtitleScale;
  int get _secondarySubtitlePosition =>
      _mediaDisplayPreference.secondarySubtitlePosition ??
      _preferences.secondarySubtitlePosition;
  bool get _secondarySubtitleBold =>
      _mediaDisplayPreference.secondarySubtitleBold ?? false;
  int get _secondarySubtitleColor =>
      _mediaDisplayPreference.secondarySubtitleColor ??
      _preferences.subtitleColor;
  double get _subtitleBottomPadding =>
      _mediaDisplayPreference.subtitleBottomPadding ??
      _preferences.subtitleBottomPadding;
  bool get _subtitleBold => _mediaDisplayPreference.subtitleBold ?? false;

  Set<String> get _rememberedDisabledDanmakuTracks =>
      widget.preferences.playerUiPreferences.rememberDanmakuSources
      ? _mediaDisplayPreference.disabledDanmakuTrackIds
      : const {};

  int get _audioDelayMilliseconds => _routeDelay.read(
    widget.preferences.playerUiPreferences,
    _mediaDisplayPreference.audioDelayMilliseconds ?? 0,
  );

  int get _subtitleDelayMilliseconds =>
      _mediaDisplayPreference.subtitleDelayMilliseconds ??
      _preferences.subtitleDelayMilliseconds;

  int get _secondarySubtitleDelayMilliseconds =>
      _mediaDisplayPreference.secondarySubtitleDelayMilliseconds ??
      _preferences.subtitleDelayMilliseconds;

  int _savedDanmakuTrackOffset(String trackId) =>
      _mediaDisplayPreference.danmakuTrackOffsets[trackId] ?? 0;

  List<DanmakuComment> get _activeDanmakuComments {
    if (identical(_activeDanmakuTrackSource, _danmakuTracks)) {
      return _activeDanmakuCommentsCache;
    }
    _activeDanmakuTrackSource = _danmakuTracks;
    return _activeDanmakuCommentsCache = List<DanmakuComment>.unmodifiable([
      for (final track in _danmakuTracks)
        if (track.enabled)
          ...track.comments.map(
            (comment) =>
                _offsetDanmakuComment(comment, track.timeOffsetMilliseconds),
          ),
    ]);
  }

  List<double> get _danmakuHeatmap {
    if (!widget.preferences.danmakuHeatmapEnabled ||
        _duration <= Duration.zero) {
      return const [];
    }
    final comments = _activeDanmakuComments;
    if (identical(_danmakuHeatmapSource, comments) &&
        _danmakuHeatmapDuration == _duration) {
      return _danmakuHeatmapCache;
    }
    const bucketCount = 120;
    final counts = List<int>.filled(bucketCount, 0);
    for (final comment in comments) {
      if (comment.start < Duration.zero || comment.start > _duration) continue;
      final index = math.min(
        bucketCount - 1,
        comment.start.inMilliseconds * bucketCount ~/ _duration.inMilliseconds,
      );
      counts[index]++;
    }
    final smoothed = List<double>.generate(bucketCount, (index) {
      var total = counts[index];
      var samples = 1;
      if (index > 0) {
        total += counts[index - 1];
        samples++;
      }
      if (index + 1 < bucketCount) {
        total += counts[index + 1];
        samples++;
      }
      return total / samples;
    });
    final maximum = smoothed.fold<double>(0, math.max);
    _danmakuHeatmapSource = comments;
    _danmakuHeatmapDuration = _duration;
    return _danmakuHeatmapCache = maximum <= 0
        ? const []
        : List<double>.unmodifiable(smoothed.map((value) => value / maximum));
  }

  int get _danmakuCommentCount =>
      _danmakuTracks.fold(0, (total, track) => total + track.commentCount);

  bool get _hasDanmaku => _danmakuTracks.any((track) => track.commentCount > 0);

  PlayerCapabilities get _playerCapabilities => _usesNativeVideo
      ? _nativeController.capabilities
      : Media3Video.capabilities;

  PlayerCommandExecutor get _playerCommands =>
      _usesNativeVideo ? _nativeController : Media3Video.commands;

  List<PlayerTimelineChapter> get _timelineChapters =>
      widget.preferences.playerUiPreferences.chapterDisplayMode ==
          PlayerChapterDisplayMode.hidden
      ? const []
      : normalizePlayerChapters(_target.chapters, duration: _duration);

  List<PlayerTimelineEntry> get _timelineEntries {
    final preferences = _preferences;
    final preferenceSignature = Object.hash(
      preferences.danmakuTimeOffsetMilliseconds,
      preferences.danmakuMergeDuplicates,
      Object.hashAll(
        preferences.danmakuFilterRules.map(
          (rule) => Object.hash(rule.type, rule.pattern),
        ),
      ),
    );
    return _timelineCache.resolve(
      sourceIdentity: _source,
      tracksIdentity: _danmakuTracks,
      duration: _duration,
      preferencesSignature: preferenceSignature,
      build: () => buildPlayerTimelineEntries(
        subtitles: _source.externalSubtitles,
        danmaku: DanmakuRenderPolicy.apply(
          _activeDanmakuComments,
          timeOffsetMilliseconds: preferences.danmakuTimeOffsetMilliseconds,
          mergeDuplicates: preferences.danmakuMergeDuplicates,
          convertToSimplified: preferences.danmakuConvertToSimplified,
          filterRules: preferences.danmakuFilterRules,
        ),
        duration: _duration,
      ),
    );
  }

  List<DanmakuTrack> _tracksForSource(PlayerSource source) {
    final saved = widget.preferences.mediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
    );
    final savedOffsets = saved.danmakuTrackOffsets;
    final disabledTracks =
        widget.preferences.playerUiPreferences.rememberDanmakuSources
        ? saved.disabledDanmakuTrackIds
        : const <String>{};
    final tracks = <DanmakuTrack>[];
    final ids = <String>{};
    for (final track in source.danmakuTracks) {
      if (track.id.trim().isEmpty || !ids.add(track.id)) continue;
      tracks.add(
        track.copyWith(
          enabled: track.enabled && !disabledTracks.contains(track.id),
          timeOffsetMilliseconds: savedOffsets[track.id] ?? 0,
        ),
      );
    }
    if (source.danmakuComments.isNotEmpty &&
        !tracks.any((track) => track.source == DanmakuSource.explicit)) {
      tracks.add(
        DanmakuTrack(
          id: _explicitDanmakuTrackId,
          label: '已提供弹幕',
          source: DanmakuSource.explicit,
          comments: source.danmakuComments,
          removable: false,
          enabled: !disabledTracks.contains(_explicitDanmakuTrackId),
          timeOffsetMilliseconds: savedOffsets[_explicitDanmakuTrackId] ?? 0,
        ),
      );
    }
    return List<DanmakuTrack>.unmodifiable(tracks);
  }

  List<DanmakuTrack> _replaceDanmakuTrack(DanmakuTrack next) {
    final tracks = [..._danmakuTracks];
    final index = tracks.indexWhere((track) => track.id == next.id);
    if (index < 0) {
      tracks.add(next);
    } else {
      tracks[index] = next;
    }
    return List<DanmakuTrack>.unmodifiable(tracks);
  }

  String _uniqueDanmakuTrackId(String base) {
    var id = base;
    var suffix = 2;
    while (_danmakuTracks.any((track) => track.id == id)) {
      id = '$base-$suffix';
      suffix++;
    }
    return id;
  }

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  bool get _isWindows => defaultTargetPlatform == TargetPlatform.windows;

  bool get _refreshingStream {
    final run = _refreshingRun;
    return run != null && _playbackRuns.isCurrent(run);
  }

  bool get _acceptsPlaybackEvents => _playbackRuns.acceptsEvents;

  bool get _primaryMediaOpened =>
      _usesNativeVideo ? _nativePrimaryMediaOpened : _media3PrimaryMediaOpened;

  bool get _canFallbackRemoteDirectSource =>
      _target.isRemoteDirectSource &&
      (_target.serverFallbackAvailable || _target.playMethod == 'DirectPlay') &&
      !_remoteDirectFallbackAttempted &&
      (!_primaryMediaOpened || _isEmyaRedirectSource(_target.source));

  bool _fallbackRemoteDirectSource({String? failureCategory}) {
    if (!_canFallbackRemoteDirectSource) return false;
    if (failureCategory != null &&
        !const {
          'network',
          'server_busy',
          'server_unavailable',
          'stream_expired',
          'stream_ended',
          'unknown',
        }.contains(failureCategory)) {
      return false;
    }
    unawaited(
      _refreshPlaybackTarget(
        forceServerFallback: true,
        retryReason: 'STRM 直连失败，切换到服务器播放',
      ),
    );
    return true;
  }

  bool get _isCurrentQueueItemAudio =>
      _queueIndex >= 0 &&
      _queueIndex < _queue.length &&
      _queue[_queueIndex].isAudio;

  Server _serverForTarget(PlaybackTarget target) {
    final reportUrl = target.reportServerUrl.trim();
    return reportUrl.isEmpty
        ? _activeServer
        : _activeServer.copyWith(url: reportUrl);
  }

  Uri? _artworkForTarget(PlaybackTarget target, MediaItem? item) {
    if (item == null) return _source.artworkUri;
    final request = MediaImageRequest.primary(
      _serverForTarget(target),
      item,
      role: MediaImageRole.detailHero,
      quality: ImageQuality.standard,
    );
    return request.uri;
  }

  _ProgramDetailArtwork? _programDetailArtwork() {
    final currentItem = _currentItem;
    final item =
        _programDetailItem ??
        (currentItem?.seriesId?.trim().isNotEmpty == true ? null : currentItem);
    if (item == null) return null;
    final server = _serverForTarget(_target);
    if (item.logoImageTag?.trim().isNotEmpty == true) {
      return _ProgramDetailArtwork(
        request: MediaImageRequest.logo(
          server,
          item,
          quality: ImageQuality.standard,
        ),
        isLogo: true,
      );
    }
    if (item.primaryImageTag?.trim().isNotEmpty == true) {
      return _ProgramDetailArtwork(
        request: MediaImageRequest.primary(
          server,
          item,
          role: MediaImageRole.episode,
          quality: ImageQuality.standard,
        ),
        isLogo: false,
      );
    }
    return null;
  }

  Future<void> _loadProgramDetailItem(MediaItem? item) async {
    final seriesId = item?.seriesId?.trim();
    if (item == null || seriesId == null || seriesId.isEmpty) return;
    final server = _serverForTarget(_target);
    try {
      final ancestors = await _repository.ancestors(server, item.id);
      final series = ancestors
          .where((ancestor) => ancestor.id == seriesId || ancestor.isSeries)
          .firstOrNull;
      if (!mounted ||
          _currentItem?.id != item.id ||
          _activeServer.id != server.id ||
          series == null) {
        return;
      }
      setState(() => _programDetailItem = series);
    } on Object {
      // The program-detail action remains available when ancestor enrichment
      // is unavailable on an older server route.
    }
  }

  Future<void> _refreshDeviceStatus() async {
    final value = await PlayerDeviceStatusReader.read();
    if (!mounted) return;
    setState(() => _deviceStatus = value);
    if (_nextPreloadAttemptId != null && !_canSpendPreloadBudget) {
      _cancelNextPreload(reason: 'resource_pressure');
    } else if (_nextPreloadSession == null &&
        _playing &&
        _nextPreloadAvailable) {
      unawaited(_preloadNextEpisode());
    }
  }

  void _startDeviceStatusUpdates() {
    _deviceStatusTimer?.cancel();
    if (_isLeaving || _isInPictureInPicture) return;
    unawaited(_refreshDeviceStatus());
    _deviceStatusTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_refreshDeviceStatus()),
    );
  }

  void _stopDeviceStatusUpdates() {
    _deviceStatusTimer?.cancel();
    _deviceStatusTimer = null;
  }

  bool _ownsPlaybackReplacement(PlaybackRunToken token) =>
      mounted && !_isLeaving && _playbackRuns.isCurrent(token);

  String get _media3SessionId =>
      '$_media3OwnerId:${_target.itemId}:${_target.playSessionId}:${_playbackRuns.run}';

  bool _shouldIgnoreSeekEvent(int positionMs) {
    final target = _seekOverridePositionMs;
    final until = _seekOverrideUntil;
    if (target == null || until == null) return false;
    if ((positionMs - target).abs() <= 1200) {
      _seekOverridePositionMs = null;
      _seekOverrideUntil = null;
      return false;
    }
    if (DateTime.now().isBefore(until)) return true;
    _seekOverridePositionMs = null;
    _seekOverrideUntil = null;
    return false;
  }

  @override
  void initState() {
    super.initState();
    McpPlaybackBridge.owner = this;
    McpPlaybackBridge.command = _mcpCommand;
    _privatePlayback = widget.preferences.privatePlayback;
    if (!_privatePlayback) {
      _traktPlaybackReporter = TraktPlaybackReporter(
        trakt: widget.preferences.trakt,
        additionalServices: () => [widget.preferences.ducklog],
        historyRecorded: (service) =>
            _completedHistoryAccounts[service] == service.accountRevision,
        resolveShowIds: _resolveTraktShowIds,
        currentServer: () => _activeServer,
      );
      _weTrakr = WeTrakrPlaybackReporter(
        widget.preferences.wetrakr,
        _resolveTraktShowIds,
        incognito: _privatePlayback,
      );
      _simklPlaybackReporter = SimklPlaybackReporter(widget.preferences.simkl);
      _simklPlayback = widget.simklPlayback;
    }
    WidgetsBinding.instance.addObserver(this);
    _lastControlOverlayDurationSeconds =
        widget.preferences.controlOverlayDurationSeconds;
    _lastShowSeekThumbnail =
        widget.preferences.playerUiPreferences.showSeekThumbnail;
    widget.preferences.addListener(_onPreferencesChanged);
    _lastFlutterSubtitleFontPath = widget.preferences.subtitleFontPath;
    _sleepTimer = SleepTimerController(onElapsed: _onSleepTimerElapsed);
    _sleepTimer.addListener(_onSleepTimerChanged);
    _source = widget.source;
    _activeServer = widget.server;
    _queue = widget.queue;
    _externalAudioFailures = _source.externalAudioFailures;
    _target = widget.target;
    SeriesDownloads.shared.watchPlayer(
      this,
      (s, id) =>
          _activeServer.id == s.id &&
          _activeServer.userId == s.userId &&
          _target.itemId == id,
    );
    if (_isAndroid) {
      _actionOwner = _media3OwnerId;
      _actions.setMethodCallHandler((call) async {
        if (!mounted || _isLeaving) return;
        switch (call.method) {
          case 'audioRoute':
            _activateAudioRoute(call.arguments as String);
          case 'framePreview':
            final data = call.arguments as Map;
            showFramePreview(
              context,
              data['preview'] as Uint8List,
              Uri.parse(data['uri'] as String),
            );
          case 'memoryPressure':
            if (_usesMpv) {
              _mpvController.onMemoryPressure?.call(call.arguments as int);
            }
          case 'toggle':
            _togglePlayback();
          case 'forward':
            await _seekBy(10000);
          case 'rewind':
            await _seekBy(-10000);
        }
      });
      unawaited(_loadAudioRoute());
      _syncPipActions(force: true);
    }
    unawaited(_startNetworkMonitor());
    if (_target.mediaSourceId.isNotEmpty) {
      _attemptedMediaSourceIds.add(_target.mediaSourceId);
    }
    _sessionOptions = PlaybackSessionOptions(
      maxBitrateMbps: widget.initialMaxStreamingBitrateMbps,
    );
    final localPlayback = widget.localSession?.playback;
    if (localPlayback != null) _ownedPlaybackPlans.add(localPlayback);
    _loadPlaybackMetadata(_target);
    _startDeviceStatusUpdates();
    _currentItem =
        widget.mediaItem ??
        _queue.where((item) => item.id == widget.target.itemId).firstOrNull;
    unawaited(_loadManualMarkers());
    final savedSelection = _currentItem == null
        ? const PlaybackSelectionPreference()
        : _isLocalPlayback
        ? widget.preferences.playbackSelection(
            'local:${widget.localSession!.source.descriptor.id}',
            'local',
            _currentItem!.id,
            seriesId: localDirectorySelectionScope(
              widget.localSession!.resource,
              _source.url,
            ),
          )
        : widget.preferences.playbackSelection(
            _activeServer.id,
            _activeServer.userId,
            _currentItem!.id,
            seriesId: _currentItem!.seriesId,
            seasonId: _currentItem!.seasonId,
          );
    _localSavedSelection = _isLocalPlayback ? savedSelection : null;
    if (_sessionMaxStreamingBitrateMbps == null &&
        (savedSelection.maxStreamingBitrateMbps ?? 0) > 0) {
      _sessionOptions = PlaybackSessionOptions(
        maxBitrateMbps: savedSelection.maxStreamingBitrateMbps,
      );
    }
    _preferredSourceFingerprint = savedSelection.sourceDefault == true
        ? null
        : savedSelection.source;
    _mediaSourceLocked =
        widget.mediaSourceLocked ||
        (savedSelection.sourceDefault != true && savedSelection.source != null);
    _preferredAudioStreamIndex =
        widget.initialAudioStreamIndex ??
        (savedSelection.audioDefault == true
            ? null
            : _streamIndexForFingerprint(
                    _target.audioStreams,
                    savedSelection.audio,
                  ) ??
                  _defaultStreamIndex(_target.audioStreams));
    _preferredSubtitleStreamIndex =
        widget.initialSubtitleStreamIndex ??
        (widget.subtitleInitiallyDisabled
            ? null
            : savedSelection.primarySubtitleDefault == true
            ? null
            : _streamIndexForFingerprint(
                    _target.subtitleStreams,
                    savedSelection.primarySubtitle,
                  ) ??
                  _defaultStreamIndex(_target.subtitleStreams));
    _preferredSecondarySubtitleStreamIndex =
        savedSelection.secondarySubtitleDisabled == true
        ? null
        : _streamIndexForFingerprint(
            _target.subtitleStreams,
            savedSelection.secondarySubtitle,
          );
    _secondarySubtitleSelectionDisabled =
        savedSelection.secondarySubtitleDisabled == true;
    _subtitleSelectionDisabled =
        widget.subtitleInitiallyDisabled ||
        (widget.initialSubtitleStreamIndex == null &&
            savedSelection.subtitlesDisabled == true);
    _duration = _knownPlaybackDuration();
    unawaited(_loadProgramDetailItem(_currentItem));
    _danmakuTracks = _tracksForSource(_source);
    _danmakuLoadState = _danmakuCommentCount == 0
        ? _DanmakuLoadState.idle
        : _DanmakuLoadState.loaded;
    _sessionDanmakuEnabled =
        widget.initialDanmakuEnabled ?? _preferences.danmakuEnabled;
    _runtime = resolveCurrentPlaybackRuntime(
      _isBlurayIso ? PlayerEnginePreference.mpv : widget.engine,
    ).runtime;
    _engine = switch (_runtime) {
      PlaybackRuntime.androidMedia3 => PlayerEnginePreference.exoPlayer,
      PlaybackRuntime.androidMdk ||
      PlaybackRuntime.windowsMdk => PlayerEnginePreference.mdk,
      _ => PlayerEnginePreference.mpv,
    };
    _lastNextPreloadAvailable = _nextPreloadAvailable;
    CrashReporter.instance.setPlaybackContext(
      engine: _engineLabel,
      playMethod: _target.playMethod,
    );
    _beginInspectorSession();
    unawaited(_loadDanmakuForCurrentItem());
    PlaybackSupportBundle.attach(
      this,
      () => _sessionDiagnostics.buildBundle(
        _inspectorSnapshot,
        appVersion: _appVersion,
        publish: false,
        currentSession: true,
      ),
    );
    unawaited(_loadAppVersion());
    _queueIndex = widget.queueIndex;
    _lastAutoPlayNext = widget.explicitLocalQueue || _preferences.autoPlayNext;
    _completionBehavior = _lastAutoPlayNext
        ? _CompletionBehavior.next
        : _CompletionBehavior.stop;
    _lastPreferredDefaultSpeed = _preferences.defaultSpeed;
    _lastMusicSoundPreferences = widget.preferences.musicSoundPreferences;
    _lastMusicCacheEnabled = widget.preferences.musicCacheEnabled;
    final ui = widget.preferences.playerUiPreferences;
    _speed = ui.speedCarryMode == SpeedCarryMode.always
        ? ui.lastManualSpeed ?? _preferences.defaultSpeed
        : _preferences.defaultSpeed;
    _lastAppliedManualSpeed = _speed;
    final displayPreference = widget.preferences.mediaDisplayPreference(
      _activeServer.id,
      _target.itemId,
    );
    _resizeMode =
        displayPreference.resizeMode ?? _preferences.defaultResizeMode;
    _videoZoom = displayPreference.videoZoom ?? 1;
    _lastPreferredResizeMode = _preferences.defaultResizeMode;
    _lastPreferredAudioLanguage = _preferences.audioLanguage;
    _lastPreferredSubtitleLanguage = _preferences.subtitleLanguage;
    _lastSubtitleChineseConversion = _preferences.subtitleChineseConversion;
    _lastPreferredSecondarySubtitleLanguage =
        _preferences.secondarySubtitleLanguage;
    if (_isWindows) {
      CoveWindowsWindowControls.initialize();
      CoveWindowsWindowControls.fullscreenState.addListener(
        _onWindowsFullscreenChanged,
      );
      CoveWindowsWindowControls.playerWindowMode.addListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.playerWindowAlwaysOnTop.addListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.registerPlayerWindowCloseRequested(
        _onWindowsPlayerWindowCloseRequested,
      );
      CoveWindowsWindowControls.registerSystemMediaCommand(
        _onWindowsSystemMediaCommand,
      );
      CoveWindowsWindowControls.registerPlayerOpenMediaExit(
        _windowsOpenMediaExit,
      );
      _syncWindowsTaskbarPlaybackState(force: true);
    }
    if (_isAndroid) {
      unawaited(_setKeepScreenOn(true));
      unawaited(
        _setAutoPictureInPicture(widget.preferences.autoPictureInPicture),
      );
      CoveDiscLaunchTransition.whenOrientationReady(
        context,
        () {
          if (_isLeaving) return;
          unawaited(
            _orientationController.setAlwaysShowStatusBar(
              widget.preferences.playerUiPreferences.alwaysShowStatusBar,
            ),
          );
          if (widget.orientationController == null) {
            unawaited(_orientationController.enter());
          }
          unawaited(
            _orientationController.setDefaultOrientation(
              _preferences.defaultOrientation,
              videoWidth: _target.videoWidth,
              videoHeight: _target.videoHeight,
            ),
          );
        },
        onExit: widget.orientationController == null
            ? _orientationController.dispose
            : null,
      );
    }
    if (_isWindows) unawaited(_setWindowsFullscreen(true));
    if (_source.offlineOnly) {
      OfflinePlaybackProgress.shared.begin(_activeServer, _target.itemId);
    }
    if (!_privatePlayback && (_isLocalPlayback || _source.offlineOnly)) {
      _startLocalProgressCheckpoint();
    }
    if (_usesNativeVideo) {
      if (_isServerPlayback) _nativeReporter = _createNativeReporter(_target);
    } else {
      unawaited(_listenToMedia3Events());
      if (_isAndroid) {
        Media3Video.control.invokeMethod<void>('requestNotifications');
      }
      _control('setSpeed', {'speed': _speed});
      _control('setResizeMode', {'mode': _resizeMode});
      _control('setSeekMode', {'mode': _preferences.seekMode.name});
      final storedBrightness = displayPreference.brightness;
      if (_isAndroid && storedBrightness != null) {
        unawaited(
          _control('setBrightness', {'value': storedBrightness}).then((_) {
            if (mounted) _levels.brightness = storedBrightness;
          }),
        );
      }
      _loadDuration();
    }
    _armPrimaryMediaStartupTimeout();
    _scheduleControlHide();
    if (widget.loadEpisodeQueue && _isServerPlayback && _currentItem != null) {
      unawaited(_loadEpisodeQueue(_activeServer, _currentItem!));
    }
  }

  final _watchRecorder = WatchRecorder();
  Timer? _watchTimer;
  List<MediaSegment> _crowdSegments = const [];
  static const _actions = PlaybackChannels.actions;
  static int? _actionOwner;
  StreamSubscription<List<ConnectivityResult>>? _connections;
  bool _networkReady = false;
  bool _cellular = false;
  bool _wifi = false;
  bool? _pipPlaying;
  double? _displayFps;
  int _gainDb = 0;
  int _gainRequest = 0;

  int? _prefixProbeRun;

  bool _localPlaybackResultSent = false;

  void _sendLocalPlaybackResult({bool completed = false}) {
    final callback = widget.onLocalPlaybackResult;
    if (callback == null || _localPlaybackResultSent) return;
    _localPlaybackResultSent = true;
    callback((
      resource: _localResource?.ref,
      position: !_privatePlayback && _primaryMediaOpened ? _position : null,
      duration: _duration > Duration.zero ? _duration : null,
      completed: !_privatePlayback && completed,
      status: _playbackRuns.resultStatus(
        opened: _primaryMediaOpened,
        completed: completed,
      ),
    ));
  }

  @override
  void dispose() {
    unawaited(_indexedDisc?.dispose());
    McpPlaybackBridge.detach(this);
    SeriesDownloads.shared.forgetPlayer(this);
    if (!_usesNativeVideo) {
      unawaited(
        Media3Video.control.invokeMethod<void>('setScrubbingMode', {
          'enabled': false,
        }),
      );
    }
    unawaited(_connections?.cancel());
    if (_actionOwner == _media3OwnerId) {
      _actions.setMethodCallHandler(null);
      _actionOwner = null;
    }
    _clearSkipUndo();
    _watchTimer?.cancel();
    if (!_privatePlayback) {
      _sampleWatch();
      _watchRecorder.flush();
    }
    _room?.dispose();
    unawaited(_syncplay?.disconnect());
    _matchRefreshRate(null);
    _sendLocalPlaybackResult();
    _cancelNextPreload();
    _cancelEmbyDanmakuLoad();
    _isLeaving = true;
    unawaited(cancelPlatformStream(_castEventChanges));
    _castEventChanges = null;
    _aiTranslationSession?.abort.complete();
    _aiTranslationSession = null;
    _cancelWholeSubtitleTranslation();
    _nextAutomaticSubtitleGeneration(false);
    _nextAutomaticSubtitleGeneration(true);
    AutomaticSubtitleCache.shared.release(_automaticSubtitleCacheOwner);
    _aiSubtitleTranslator.dispose();
    _aiSubtitleSource.dispose();
    _aiSpeechRecognizer.dispose();
    unawaited(_embeddedSecondaryEvents?.cancel() ?? Future<void>.value());
    if (_isAndroid) {
      unawaited(PlaybackChannels.subtitles.invokeMethod<void>('closeEmbedded'));
    }
    _updateTraktPlayback(pause: true);
    if (!_privatePlayback) {
      _weTrakr?.stop(position: _position, duration: _duration);
      _simklPlaybackReporter.stop(position: _position, duration: _duration);
    }
    _windowsOsdTimer?.cancel();
    _windowsOsdTimer = null;
    _dismissPlaybackErrorFeedback();
    if (PlaybackSupportBundle.ownsSession(this)) {
      _sessionDiagnostics.buildBundle(
        _inspectorSnapshot,
        appVersion: _appVersion,
      );
    }
    PlaybackSupportBundle.detach(this);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.playback,
      event: 'playback_stopped',
      fields: {'engine': _engineLabel},
    );
    unawaited(_setKeepScreenOn(false));
    unawaited(_setAutoPictureInPicture(false));
    widget.preferences.removeListener(_onPreferencesChanged);
    if (_isWindows) {
      _clearWindowsTaskbarPlaybackState();
      if (_dimSecondaryDisplays) {
        _dimSecondaryDisplays = false;
        unawaited(WindowsPlayerWindow.setDimSecondaryDisplays(false));
      }
      CoveWindowsWindowControls.fullscreenState.removeListener(
        _onWindowsFullscreenChanged,
      );
      CoveWindowsWindowControls.playerWindowMode.removeListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.playerWindowAlwaysOnTop.removeListener(
        _onWindowsPlayerWindowChanged,
      );
      CoveWindowsWindowControls.unregisterPlayerWindowCloseRequested(
        _onWindowsPlayerWindowCloseRequested,
      );
      CoveWindowsWindowControls.unregisterSystemMediaCommand(
        _onWindowsSystemMediaCommand,
      );
      CoveWindowsWindowControls.unregisterPlayerOpenMediaExit(
        _windowsOpenMediaExit,
      );
      unawaited(_restoreWindowsPlayerWindow());
    }
    WidgetsBinding.instance.removeObserver(this);
    _playbackRuns.invalidatePendingReplacements();
    _rightArrowHoldTimer?.cancel();
    _rightArrowHoldTimer = null;
    _cancelTransientPlayerInteractions(notify: false);
    _hideControlsTimer?.cancel();
    _playbackStatisticsTimer?.cancel();
    _playbackStatisticsRefresh.dispose();
    _trackPanelRevision.dispose();
    _nextEpisodeTimer?.cancel();
    _primaryMediaStartupTimer?.cancel();
    _systemLevelTimer?.cancel();
    _stopDeviceStatusUpdates();
    _timelineCache.clear();
    _localProgressCheckpoint?.cancel();
    if (widget.source.offlineOnly) {
      unawaited(
        _recordLocalProgress().whenComplete(
          () => OfflinePlaybackProgress.shared.end(
            widget.server,
            widget.target.itemId,
          ),
        ),
      );
    } else if (_isLocalPlayback) {
      unawaited(_recordLocalProgress());
    }
    unawaited(_releaseActiveLocalPlayback());
    CrashReporter.instance.clearPlaybackContext();
    _sleepTimer
      ..removeListener(_onSleepTimerChanged)
      ..dispose();
    unawaited(_cancelMedia3Events());
    _remoteFocusNode.dispose();
    final reporter = _nativeReporter;
    _nativeReporter = null;
    // 已启动的旧会话清理仍可能使用仓库，先让它们结束再关闭客户端。
    final pendingStops = <Future<void>>[
      ..._pendingNativeStops,
      ..._pendingReplacementStops,
      if (reporter != null)
        reporter.stop(snapshot: _nativeReportingSnapshot(position: _position)),
    ];
    if (pendingStops.isEmpty) {
      _repository.dispose();
    } else {
      unawaited(
        _ignoreReportError(Future.wait(pendingStops).then<void>((_) {}))
            .whenComplete(_repository.dispose),
      );
    }
    _mpvController.dispose();
    unawaited(_mdkController?.dispose() ?? Future<void>.value());
    unawaited(_nativeBridge.detach());
    _trickplayLoader.dispose();
    _embyBifLoader.dispose();
    if (_isAndroid && widget.orientationController == null) {
      unawaited(_orientationController.dispose());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      if ((state == AppLifecycleState.hidden ||
              state == AppLifecycleState.paused) &&
          _nextPreloadSession != null) {
        _cancelNextPreload(reason: 'background');
      }
      _stopDeviceStatusUpdates();
      _cancelTransientPlayerInteractions();
      if ((state == AppLifecycleState.hidden ||
              state == AppLifecycleState.paused) &&
          _preferences.backgroundPlaybackBehavior ==
              BackgroundPlaybackBehavior.pause &&
          !_isInPictureInPicture) {
        _startupSuspended = true;
        _cancelPrimaryMediaStartupTimeout();
        unawaited(_control('pause'));
      }
      if (_isLocalPlayback || _source.offlineOnly) {
        unawaited(_recordLocalProgress());
      }
      return;
    }
    if (_startupSuspended) {
      _startupSuspended = false;
      if (!_primaryFirstFrameRendered && _playbackRetry == null) {
        _armPrimaryMediaStartupTimeout();
      }
    }
    _startDeviceStatusUpdates();
    if (_isAndroid && !_isLeaving && !_isInPictureInPicture) {
      CoveDiscLaunchTransition.whenOrientationReady(context, () {
        unawaited(_orientationController.refreshAutomaticOrientation());
      });
      if (!_usesNativeVideo) {
        unawaited(Media3Video.control.invokeMethod<void>('recoverAfterResume'));
      }
    }
    if (_isServerPlayback &&
        !_isLeaving &&
        !_refreshingStream &&
        !_switchingItem &&
        !_switchingEngine &&
        !_acceptsPlaybackEvents &&
        _playbackRuns.networkFailed) {
      _playbackRuns.networkFailed = false;
      unawaited(_refreshPlaybackTarget(retryReason: '网络恢复'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _buildPlayerPage(context);
    if (!_isAndroid || kIsWeb) return page;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: page,
    );
  }
}
