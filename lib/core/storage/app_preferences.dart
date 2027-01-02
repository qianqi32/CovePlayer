import '../update/release_update_checker.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show listEquals, setEquals, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/cove_app_config.dart';
import '../trakt/trakt_service.dart';
import '../simkl/simkl_service.dart';
import '../wetrakr/wetrakr_service.dart';
import '../diagnostics/runtime_diagnostic_log.dart';
import '../network/cove_http_client.dart';
import '../domain/ai_subtitle_policy.dart';
import '../domain/danmaku_api_endpoint.dart';
import '../domain/danmaku_models.dart';
import '../domain/player_setting_models.dart';
import '../domain/anime4k_policy.dart';
import '../domain/mpv_custom_configuration.dart';
import '../domain/cupertino_home_configuration.dart';
import 'app_preferences_models.dart';
import 'cove_secure_storage.dart';
import 'canonical_json.dart';

export '../domain/anime4k_policy.dart' show Anime4kMode;
export '../domain/cupertino_home_configuration.dart';
export 'app_preferences_models.dart';

part 'app_preferences_restore.dart';
part 'app_preferences_ai.dart';
part 'app_preferences_profiles.dart';
part 'app_preferences_appearance.dart';
part 'app_preferences_playback.dart';
part 'app_preferences_tracks.dart';
part 'app_preferences_danmaku.dart';
part 'app_preferences_media.dart';

part 'app_preferences_backup.dart';
part 'app_preferences_portable.dart';

part 'app_preferences_backup_write.dart';

part 'app_preferences_backup_validation.dart';
part 'app_preferences_backup_keys.dart';
part 'app_preferences_validation.dart';
part 'app_preferences_serialization.dart';
part 'app_preferences_network_security.dart';
part 'app_preferences_proxy.dart';
part 'app_preferences_cupertino_general.dart';

class AppPreferences extends ChangeNotifier {
  AppPreferences({FlutterSecureStorage? storage, CoveAppConfig? config})
    : _storage = storage ?? coveSecureStorage,
      _config = config ?? const CoveAppConfig() {
    trakt.addListener(_accountChanged);
    ducklog.addListener(_accountChanged);
    wetrakr.addListener(_onTrackingPreference);
  }

  var _revisions = (0, 0);
  void _accountChanged() {
    final revisions = (trakt.accountRevision, ducklog.accountRevision);
    if (_revisions == revisions) return;
    _revisions = revisions;
    notifyListeners();
  }

  (String, int?) get resumeIdentity =>
      (syncContinueSource, syncServiceFor(syncContinueSource)?.accountRevision);
  (String, int?) get favoritesIdentity => (
    syncFavoritesSource,
    syncServiceFor(syncFavoritesSource)?.accountRevision,
  );

  PortableCatalogs? catalogs;
  final _seasonRules = <String, Map<String, dynamic>>{};
  void catalogsChanged() {
    if (_hasRestoredFromStorage) notifyListeners();
  }

  bool? _lastTrackingSync;
  void _onTrackingPreference() {
    if (_lastTrackingSync == wetrakr.preferredSync) return;
    _lastTrackingSync = wetrakr.preferredSync;
    if (_hasRestoredFromStorage) notifyListeners();
  }

  final CoveAppConfig _config;
  String _tmdbUserToken = '';
  String _tmdbApiBaseUrl = 'https://api.themoviedb.org';
  String _tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';
  String _tmdbLanguage = '';
  String _aiSubtitleApiBaseUrl = 'https://api.deepseek.com/v1';
  String _aiSubtitleApiKey = '';
  String _aiSubtitleModel = 'deepseek-chat';
  String _aiSubtitleTargetLanguage = '简体中文';
  bool _aiSubtitleBilingual = true;
  int _aiSubtitleBatchSize = 20;
  String _aiSubtitleCustomPrompt = '';
  int _aiSubtitleUsedTokens = 0;
  bool _skipAiSubtitleCostWarning = false;
  Future<void> _aiSubtitleUsageWrite = Future.value();
  String _aiSpeechApiBaseUrl = '';
  String _aiSpeechApiKey = '';
  String _aiSpeechModel = '';
  String _aiSpeechLanguage = '';
  bool _aiSpeechTranslateAfterRecognition = false;
  String _aiSpeechMode = 'cloud';
  late final TraktService trakt = TraktService(_config);
  late final TraktService ducklog = TraktService(
    _config,
    serviceOptions: TraktServiceOptions.ducklog(_config),
  );

  TraktService get activitySync =>
      ducklog.syncEnabled && ducklog.connected ? ducklog : trakt;
  late final SimklService simkl = SimklService(_config);
  late final WeTrakrService wetrakr = WeTrakrService(
    _config,
    isPrivate: () => privatePlayback,
  );

  static const _themeModeKey = 'theme_mode';
  static const _materialDynamicColorEnabledKey =
      'material_dynamic_color_enabled';
  static const _paletteStyleKey = 'miuix_palette_style';
  static const _colorSpecKey = 'color_spec';
  static const _appLocaleKey = 'app_locale';
  static const _accentColorKey = 'accent_color';
  static const _accentColorsKey = 'accent_colors';
  static const _navigationModeKey = 'navigation_mode';
  static const _bottomNavigationStyleKey = 'bottom_navigation_style';
  static const _autoHideBottomNavigationKey = 'auto_hide_bottom_navigation';
  static const _motionPreferenceKey = 'motion_preference';
  static const _pageTransitionKey = 'page_transition';
  static const _amoledDarkModeKey = 'amoled_dark_mode';
  static const _playerFollowAccentKey = 'player_follow_accent';
  static const _themeColorStyleKey = 'theme_color_style';
  static const _fontScaleKey = 'font_scale';
  static const _rememberLibraryTabKey = 'remember_library_tab';
  static const _rememberLibraryPositionKey = 'remember_library_position';
  static const _episodeStillBackgroundKey = 'episode_still_background';
  static const _doubleBackToExitKey = 'double_back_to_exit';
  static const _detailTitleStyleKey = 'detail_title_style';
  static const _posterSizeKey = 'poster_size';
  static const _listDensityKey = 'list_density';
  static const _imageQualityKey = 'image_quality';
  static const _imageCacheLimitKey = 'image_cache_limit';
  static const _imageCacheExpiryKey = 'image_cache_expiry';
  static const _mediaDataCacheEnabledKey = 'media_data_cache_enabled';
  static const _mediaDataCacheExpiryKey = 'media_data_cache_expiry';
  static const _showDetailArtworkKey = 'show_detail_artwork';
  static const _searchHistoryEnabledKey = 'search_history_enabled';
  static const _aggregateMaxRowsKey = 'aggregate_max_rows';
  static const _showSearchTechnicalTagsKey = 'show_search_technical_tags';
  static const _networkProxyRoutesKey = 'network_proxy_routes';
  static const _tmdbUserTokenKey = 'tmdb_user_read_access_token';
  static const _tmdbApiBaseUrlKey = 'tmdb_api_base_url';
  static const _tmdbImageBaseUrlKey = 'tmdb_image_base_url';
  static const _tmdbLanguageKey = 'tmdb_language';
  static const _aiSubtitleApiBaseUrlKey = 'ai_subtitle_api_base_url';
  static const _aiProfilesKey = 'ai_subtitle_profiles_v1';
  static const _aiSubtitleApiKeyKey = 'ai_subtitle_api_key';
  static const _aiSubtitleModelKey = 'ai_subtitle_model';
  static const _aiSubtitleTargetLanguageKey = 'ai_subtitle_target_language';
  static const _aiSubtitleBilingualKey = 'ai_subtitle_bilingual';
  static const _aiSubtitleBatchSizeKey = 'ai_subtitle_batch_size';
  static const _aiSubtitleCustomPromptKey = 'ai_subtitle_custom_prompt';
  static const _aiSubtitleUsedTokensKey = 'ai_subtitle_used_tokens';
  static const _skipAiSubtitleCostWarningKey = 'ai_subtitle_skip_cost_warning';
  static const _aiSpeechApiBaseUrlKey = 'ai_speech_api_base_url';
  static const _aiSpeechApiKeyKey = 'ai_speech_api_key';
  static const _aiSpeechModelKey = 'ai_speech_model';
  static const _aiSpeechLanguageKey = 'ai_speech_language';
  static const _aiSpeechTranslateAfterRecognitionKey =
      'ai_speech_translate_after_recognition';
  static const _aiSpeechModeKey = 'ai_speech_mode';
  static const _offlineDownloadNetworkPolicyKey =
      'offline_download_network_policy';
  static const _offlineDownloadStorageReserveKey =
      'offline_download_storage_reserve';
  static const _playerEngineKey = 'player_engine';
  static const _playbackVersionPreferenceKey = 'playback_version_preference';
  static const _livePlaybackPreferenceKey = 'live_playback_preference';
  static const _autoPlayNextKey = 'auto_play_next';
  static const _downloadNextEpisodeKey = 'download_next_episode';
  static const _rememberVideoSourceKey = 'remember_video_source';
  static const _rememberVideoQualityKey = 'remember_video_quality';
  static const _rememberAudioTrackKey = 'remember_audio_track';
  static const _rememberSubtitleTrackKey = 'remember_subtitle_track';
  static const _calendarPastDaysKey = 'calendar_past_days';
  static const _calendarFutureDaysKey = 'calendar_future_days';
  static const _calendarHiddenShowsKey = 'calendar_hidden_shows';
  static const _calendarHideWatchedKey = 'calendar_hide_watched';
  static const _calendarBangumiEnabledKey = 'calendar_bangumi_enabled';
  static const _calendarPublicTraktUsernameKey =
      'calendar_public_trakt_username';
  static const _calendarServerSourcesKey = 'calendar_server_sources';
  static const _syncCalendarSourceKey = 'sync_calendar_source';
  static const _syncContinueSourceKey = 'sync_continue_source';
  static const _syncFavoritesSourceKey = 'sync_favorites_source';
  static const _syncDetailHistorySourceKey = 'sync_detail_history_source';
  static const _backgroundPlaybackBehaviorKey = 'background_playback_behavior';
  static const _autoPictureInPictureKey = 'auto_picture_in_picture';
  static const _mediaSessionEnabledKey = 'media_session_enabled';
  static const _startupSpeedProfileKey = 'startup_speed_profile';
  static const _detailPrewarmEnabledKey = 'detail_prewarm_enabled';
  static const _detailHeadPrefetchEnabledKey = 'detail_head_prefetch_enabled';
  static const _nextPreloadWifiOnlyKey = 'next_preload_wifi_only';
  static const _mpvPreloadNextEpisodeKey = 'mpv_preload_next_episode';
  static const _mpvStreamingCacheSizeKey = 'mpv_streaming_cache_size';
  static const _exoPreloadNextEpisodeKey = 'exo_preload_next_episode';
  static const _exoStreamingCacheSizeKey = 'exo_streaming_cache_size';
  static const _exoClearCacheAfterPlaybackKey =
      'exo_clear_cache_after_playback';
  static const _introSkipPolicyKey = 'intro_skip_policy';
  static const _outroSkipPolicyKey = 'outro_skip_policy';
  static const _defaultSpeedKey = 'default_speed';
  static const _longPressSpeedEnabledKey = 'long_press_speed_enabled';
  static const _longPressSpeedKey = 'long_press_speed';
  static const _defaultResizeModeKey = 'default_resize_mode';
  static const _seekStepSecondsKey = 'seek_step_seconds';
  static const _seekModeKey = 'seek_mode';
  static const _controlOverlayDurationSecondsKey =
      'control_overlay_duration_seconds';
  static const _playerUiPreferencesKey = 'player_ui_preferences';
  static const _anime4kModeKey = 'anime4k_mode';
  static const _mpvCustomConfigurationKey = 'mpv_custom_configuration';
  static const _mpvGpuNextEnabledKey = 'mpv_gpu_next_enabled';
  static const _mpvFastDecodeEnabledKey = 'mpv_fast_decode_enabled';
  static const _mpvReconnectKey = 'mpv_http_reconnect';
  static const _mpvDolbyVisionFixEnabledKey = 'mpv_dolby_vision_fix_enabled';
  static const _mpvStretchImageSubtitlesEnabledKey =
      'mpv_stretch_image_subtitles_enabled';
  static const _audioLanguageKey = 'audio_language';
  static const _subtitleLanguageKey = 'subtitle_language';
  static const _subtitleChineseConversionKey = 'subtitle_chinese_conversion';
  static const _secondarySubtitleLanguageKey = 'secondary_subtitle_language';
  static const _secondarySubtitlePositionKey = 'secondary_subtitle_position';
  static const _primaryAssOverrideKey = 'primary_ass_override';
  static const _secondaryAssOverrideKey = 'secondary_ass_override';
  static const _subtitleScaleKey = 'subtitle_scale';
  static const _secondarySubtitleScaleKey = 'secondary_subtitle_scale';
  static const _subtitleBottomPaddingKey = 'subtitle_bottom_padding';
  static const _subtitleTopPaddingKey = 'subtitle_top_padding';
  static const _subtitleBackgroundColorKey = 'subtitle_background_color';
  static const _subtitleBackgroundOpacityKey = 'subtitle_background_opacity';
  static const _subtitleDelayKey = 'subtitle_delay_milliseconds';
  static const _subtitleColorKey = 'subtitle_color';
  static const _subtitleOpacityKey = 'subtitle_opacity';
  static const _subtitleOutlineSizeKey = 'subtitle_outline_size';
  static const _subtitleShadowOffsetKey = 'subtitle_shadow_offset';
  static const _subtitleFontPathKey = 'subtitle_font_path';
  static const _subtitleFontFamilyKey = 'subtitle_font_family';
  static const _subtitleFontFileNameKey = 'subtitle_font_file_name';
  static const _wifiMaxBitrateMbpsKey = 'wifi_max_bitrate_mbps';
  static const _mobileMaxBitrateMbpsKey = 'mobile_max_bitrate_mbps';
  static const _bufferPresetKey = 'buffer_preset';
  static const _mpvBufferPresetKey = 'mpv_buffer_preset';
  static const _exoBufferPresetKey = 'exo_buffer_preset';
  static const _exoStartupBufferSecondsKey = 'exo_startup_buffer_seconds';
  static const _exoHlsPrefetchEnabledKey = 'exo_hls_prefetch_enabled';
  static const _defaultOrientationKey = 'player_default_orientation';
  static const _centerDoubleTapEnabledKey = 'center_double_tap_enabled';
  static const _sideDoubleTapSeekEnabledKey = 'side_double_tap_seek_enabled';
  static const _horizontalSeekGestureEnabledKey =
      'horizontal_seek_gesture_enabled';
  static const _brightnessGestureEnabledKey = 'brightness_gesture_enabled';
  static const _volumeGestureEnabledKey = 'volume_gesture_enabled';
  static const _danmakuEnabledKey = 'danmaku_enabled';
  static const _danmakuFontSizeKey = 'danmaku_font_size';
  static const _danmakuAreaKey = 'danmaku_area';
  static const _danmakuVerticalPositionKey = 'danmaku_vertical_position';
  static const _danmakuDurationKey = 'danmaku_duration';
  static const _danmakuShowTopKey = 'danmaku_show_top';
  static const _danmakuShowBottomKey = 'danmaku_show_bottom';
  static const _danmakuShowScrollKey = 'danmaku_show_scroll';
  static const _danmakuMaxRowsKey = 'danmaku_max_rows';
  static const _danmakuScrollMaxRowsKey = 'danmaku_scroll_max_rows';
  static const _danmakuTopMaxRowsKey = 'danmaku_top_max_rows';
  static const _danmakuBottomMaxRowsKey = 'danmaku_bottom_max_rows';
  static const _danmakuHeatmapEnabledKey = 'danmaku_heatmap_enabled';
  static const _danmakuConvertToSimplifiedKey = 'danmaku_convert_to_simplified';
  static const _danmakuMatchPolicyKey = 'danmaku_match_policy';
  static const _danmuApiEndpointsKey = 'danmu_api_endpoints';
  static const _decoderPreferenceKey = 'decoder_preference';
  static const _bufferTimeLimitKey = 'buffer_time_limit';
  static const _bufferByteLimitKey = 'buffer_byte_limit';
  static const _mpvDecoderPreferenceKey = 'mpv_decoder_preference';
  static const _exoVideoDecoderPreferenceKey = 'exo_video_decoder_preference';
  static const _exoAudioDecoderPreferenceKey = 'exo_audio_decoder_preference';
  static const _mpvBufferTimeLimitKey = 'mpv_buffer_time_limit';
  static const _mpvBufferByteLimitKey = 'mpv_buffer_byte_limit';
  static const _exoBufferTimeLimitKey = 'exo_buffer_time_limit';
  static const _exoBufferByteLimitKey = 'exo_buffer_byte_limit';
  static const _audioOutputModeKey = 'audio_output_mode';
  static const _musicReplayGainModeKey = 'music_replay_gain_mode';
  static const _musicSoundPreferencesKey = 'music_sound_preferences';
  static const _musicCacheEnabledKey = 'music_cache_enabled';
  static const _musicCacheSizeKey = 'music_cache_size';
  static const _exoAssModeKey = 'exo_ass_render_mode';
  static const _exoAssPixelsKey = 'exo_ass_max_pixels';
  static const _assPixels = {0, 921600, 2073600};
  static const _exoLibassEnabledKey = 'exo_libass_enabled';
  static const _danmakuOpacityKey = 'danmaku_opacity';
  static const _danmakuBoldKey = 'danmaku_bold';
  static const _danmakuStrokeWidthKey = 'danmaku_stroke_width';
  static const _danmakuShadowKey = 'danmaku_shadow';
  static const _danmakuOnBlackBarsKey = 'danmaku_on_black_bars';
  static const _danmakuLineHeightKey = 'danmaku_line_height';
  static const _danmakuAvoidOverlapKey = 'danmaku_avoid_overlap';
  static const _danmakuMergeDuplicatesKey = 'danmaku_merge_duplicates';
  static const _danmakuFilterRulesKey = 'danmaku_filter_rules';
  static const _danmakuTimeOffsetKey = 'danmaku_time_offset';
  static const _mediaDisplayPreferencesKey = 'media_display_preferences';
  static const _danmakuMatchMemoriesKey = 'danmaku_match_memories';
  static const _danmakuSeasonOffsetsKey = 'danmaku_season_offsets';
  static const _playbackSelectionPreferencesKey =
      'playback_selection_preferences';
  static const _serverListSortKey = 'server_list_sort';
  static const _serverListLayoutKey = 'server_list_layout';
  static const _showServerUserNamesKey = 'show_server_user_names';
  static const _showServerLastOpenedKey = 'show_server_last_opened';
  static const _retentionRemindersKey = 'retention_reminders';
  static const _dismissedRetentionDayKey = 'dismissed_retention_day';
  static const _crowdSegmentsKey = 'crowd_segments';
  static const _pipSeekKey = 'pip_seek';
  static const _matchDanmakuWithYearKey = 'match_danmaku_with_year';
  static const _remoteThumbnailsKey = 'remote_thumbnails';
  static const _cellularMbKey = 'cellular_mb';
  static const _showPrivateServersKey = 'show_private_servers';
  static const _showServerStatisticsKey = 'show_server_statistics';
  static const _showResourceSearchKey = 'show_resource_search';
  static const _hideResourceFolderFilterKey = 'hide_resource_folder_filter';
  static const _serverFoldersKey = 'server_folders';
  static const _checkForUpdatesOnStartupKey = 'check_for_updates_on_startup';
  static const _includePrereleasesKey = 'include_prereleases';
  static const _showFeaturedCarouselKey = 'show_featured_carousel';
  static const _carouselExclusionRulesKey = 'carousel_exclusion_rules';
  static const _showPosterRatingsKey = 'show_poster_ratings';
  static const _showSeriesEpisodeCountsKey = 'show_series_episode_counts';
  static const _autoOpenLastLibraryOnStartupKey =
      'auto_open_last_library_on_startup';
  static const _cupertinoLandscapeMenuBottomKey =
      'cupertino_landscape_menu_bottom';
  static const _cupertinoGlassStyleKey = 'cupertino_glass_style';
  static const _cupertinoGlassIntensityKey = 'cupertino_glass_intensity';
  static const _cupertinoDetailTransitionKey = 'cupertino_detail_transition';
  static const _cupertinoBottomBarBehaviorKey = 'cupertino_bottom_bar_behavior';
  static const _cupertinoBackgroundStyleKey = 'cupertino_background_style';
  static const _cupertinoFontPathKey = 'cupertino_font_path';
  static const _cupertinoFontNameKey = 'cupertino_font_name';
  static const _impellerEnabledKey = 'impeller_enabled';
  static const _mediaHttp2EnabledKey = 'media_http2_enabled';
  static const _cupertinoHomePagesKey = 'cupertino_home_pages';
  static const _cupertinoSourceHomePagesKey = 'cupertino_source_home_pages';
  static const _cupertinoHomePageSelectionKey = 'cupertino_home_page_selection';
  static const _localConfigurationVersion = 7;

  /// Preferences that may cross devices through WebDAV incremental sync.
  ///
  /// This is intentionally independent from [_localConfigurationKeys]. New
  /// backup fields stay local until their privacy and cross-device semantics
  /// are reviewed and they are explicitly added here.
  static const syncPreferenceKeys = <String>{
    ..._legacySyncKeys,
    ..._portableKeys,
    'cupertinoBackgroundStyle',
  };
  static const _legacySyncKeys = <String>{
    'themeMode',
    'materialDynamicColorEnabled',
    'miuixMonetEnabled',
    'miuixPaletteStyle',
    'colorSpec',
    'miuixBlurEnabled',
    'miuixLiquidGlassEnabled',
    'appLocale',
    'accentColor',
    'accentColors',
    'navigationMode',
    'bottomNavigationStyle',
    'autoHideBottomNavigation',
    'showFeaturedCarousel',
    'carouselExclusionRules',
    'showPosterRatings',
    'showSeriesEpisodeCounts',
    'autoOpenLastLibraryOnStartup',
    'cupertinoHomePages',
    'cupertinoSourceHomePages',
    'cupertinoHomePageSelection',
    'motionPreference',
    'pageTransition',
    'amoledDarkMode',
    'playerFollowAccent',
    'themeColorStyle',
    'fontScale',
    'rememberLibraryTab',
    'rememberLibraryPosition',
    'episodeStillBackground',
    'doubleBackToExit',
    'detailTitleStyle',
    'posterSize',
    'listDensity',
    'imageQuality',
    'imageCacheLimit',
    'imageCacheExpiry',
    'mediaDataCacheEnabled',
    'mediaDataCacheExpiry',
    'showDetailArtwork',
    'searchHistoryEnabled',
    'aggregateMaxRows',
    'showSearchTechnicalTags',
    'offlineDownloadNetworkPolicy',
    'offlineDownloadStorageReserve',
    'playerEngine',
    'playbackVersionPreference',
    'livePlaybackPreference',
    'autoPlayNext',
    'rememberVideoSource',
    'rememberVideoQuality',
    'rememberAudioTrack',
    'rememberSubtitleTrack',
    'calendarPastDays',
    'calendarFutureDays',
    'calendarBangumiEnabled',
    'introSkipPolicy',
    'outroSkipPolicy',
    'backgroundPlaybackBehavior',
    'autoPictureInPicture',
    'mediaSessionEnabled',
    'mpvPreloadNextEpisode',
    'mpvStreamingCacheSize',
    'exoPreloadNextEpisode',
    'exoStreamingCacheSize',
    'exoClearCacheAfterPlayback',
    'defaultSpeed',
    'longPressSpeedEnabled',
    'longPressSpeed',
    'defaultResizeMode',
    'seekStepSeconds',
    'seekMode',
    'controlOverlayDurationSeconds',
    'playerUiPreferences',
    'anime4kMode',
    'mpvGpuNextEnabled',
    'mpvFastDecodeEnabled',
    'mpvDolbyVisionFixEnabled',
    'mpvDolbyVisionMode',
    'mpvReconnectEnabled',
    'mpvStretchImageSubtitlesEnabled',
    'audioLanguage',
    'subtitleLanguage',
    'secondarySubtitleLanguage',
    'secondarySubtitlePosition',
    'primaryAssOverride',
    'secondaryAssOverride',
    'subtitleScale',
    'secondarySubtitleScale',
    'subtitleBottomPadding',
    'subtitleTopPadding',
    'subtitleBackgroundColor',
    'subtitleBackgroundOpacity',
    'subtitleDelayMilliseconds',
    'subtitleColor',
    'subtitleOpacity',
    'subtitleOutlineSize',
    'subtitleShadowOffset',
    'wifiMaxBitrateMbps',
    'mobileMaxBitrateMbps',
    'bufferPreset',
    'defaultOrientation',
    'centerDoubleTapEnabled',
    'sideDoubleTapSeekEnabled',
    'horizontalSeekGestureEnabled',
    'brightnessGestureEnabled',
    'volumeGestureEnabled',
    'serverListSort',
    'serverListLayout',
    'showServerUserNames',
    'showServerLastOpened',
    'showPrivateServers',
    'showServerStatistics',
    'showResourceSearch',
    'hideResourceFolderFilter',
    'checkForUpdatesOnStartup',
    'danmakuEnabled',
    'danmakuFontSize',
    'danmakuArea',
    'danmakuVerticalPosition',
    'danmakuDuration',
    'danmakuShowTop',
    'danmakuShowBottom',
    'danmakuShowScroll',
    'danmakuMaxRows',
    'danmakuScrollMaxRows',
    'danmakuTopMaxRows',
    'danmakuBottomMaxRows',
    'danmakuHeatmapEnabled',
    'danmakuConvertToSimplified',
    'danmakuMatchPolicy',
    'decoderPreference',
    'bufferTimeLimit',
    'bufferByteLimit',
    'audioOutputMode',
    'musicReplayGainMode',
    'danmakuOpacity',
    'danmakuBold',
    'danmakuStrokeWidth',
    'danmakuShadow',
    'danmakuOnBlackBars',
    'exoStartupBufferSeconds',
    'exoHlsPrefetchEnabled',
    'danmakuLineHeight',
    'danmakuAvoidOverlap',
    'danmakuMergeDuplicates',
    'danmakuFilterRules',
    'danmakuTimeOffsetMilliseconds',
  };

  /// A setting palette is rendered as one group of interactive swatches. Keep
  /// it bounded so imported or persisted configuration cannot create an
  /// unmanageable settings surface.
  static const maxAccentColors = 32;
  static const maxDanmuApiEndpoints = 8;
  static const maxMediaDisplayPreferences = 512;
  static const maxDanmakuMatchMemories = 512;
  static const maxDanmakuSeasonOffsets = 256;
  static const maxPlaybackSelectionPreferences = 1024;
  static const maxDanmakuFilterRules = 64;
  static final _defaultSpeedValues = {0.5, 0.75, 1.0, 1.25, 1.5, 2.0};
  static final _longPressSpeedValues = {1.5, 2.0, 2.5, 3.0, 4.0, 6.0, 8.0};
  static const _controlOverlayDurationSecondsValues = {0, 3, 4, 5, 8};
  static const _maxBitrateMbpsValues = {2, 5, 8, 12, 20, 40, 80, 120};
  static const _subtitleScaleMinimum = .5;
  static const _subtitleScaleMaximum = 2.0;
  static const _subtitleBottomPaddingMinimum = 0.0;
  static const _subtitleBottomPaddingMaximum = 1.0;
  static const _subtitleDelayMinimum = -10000;
  static const _subtitleDelayMaximum = 10000;
  static const _subtitleOpacityMinimum = .2;
  static const _subtitleOpacityMaximum = 1.0;
  static const _subtitleOutlineMinimum = 0.0;
  static const _subtitleOutlineMaximum = 8.0;
  static const _subtitleShadowMinimum = 0.0;
  static const _subtitleShadowMaximum = 8.0;
  static bool _validDanmakuFontSize(num? value) =>
      value != null && value.isFinite && value >= 10 && value <= 48;
  static final _danmakuAreaValues = {.25, .5, .66, .82, 1.0};
  static bool _validDanmakuDuration(num? value) =>
      value != null && value.isFinite && value >= 4 && value <= 16;
  static bool _validDanmakuOpacity(num? value) =>
      value != null && value.isFinite && value >= 0 && value <= 1;
  static final _danmakuStrokeWidthValues = {0.0, 1.0, 1.5, 2.0, 3.0};
  static final _danmakuShadowValues = {0.0, 1.0, 2.0, 3.0, 4.0};
  static const _exoStartupBufferSecondsValues = {0, 2, 5, 10, 15};
  static bool _validDanmakuLineHeight(num? value) =>
      value != null && value.isFinite && value >= 1 && value <= 2.5;
  static bool _validDanmakuMaxRows(int? value) =>
      value != null && value >= 0 && value <= 20;
  static const _danmakuTimeOffsetMinimum = -10000;
  static const _danmakuTimeOffsetMaximum = 10000;
  static const _aggregateMaxRowsValues = {0, 1, 2, 3, 5};

  final FlutterSecureStorage _storage;
  Future<String?> readMcpSettings() => _storage.read(key: 'mcpDeviceSettings');
  Future<void> saveMcpSettings(String value) =>
      _storage.write(key: 'mcpDeviceSettings', value: value);
  var _changeRevision = 0;
  var _hasRestoredFromStorage = false;
  var _hasRestoreFailure = false;
  Future<void> _restoreOperationQueue = Future<void>.value();
  Future<void> _playbackSelectionWriteQueue = Future<void>.value();
  final Map<String, Timer> _debounceTimers = {};
  final Map<String, String> _debounceValues = {};
  final Map<String, List<Completer<void>>> _debounceWaiters = {};
  final Map<String, Future<void>> _debounceWriteTails = {};
  final Map<String, Object> _savedDanmakuValues = {};
  static const _highFrequencyWriteDelay = Duration(milliseconds: 250);

  DesktopNavigation _desktopNavigation = DesktopNavigation.islands;
  bool _collapseEmptyRows = true;
  ThemeMode _themeMode = ThemeMode.system;
  bool _materialDynamicColorEnabled = true;
  AppPaletteStyle _paletteStyle = AppPaletteStyle.tonalSpot;
  AppColorSpec _colorSpec = AppColorSpec.spec2021;
  AppLocalePreference _appLocalePreference = AppLocalePreference.system;
  static const _legacyAccentColors = <int>[
    0xFF000000,
    0xFFF44336,
    0xFFE91E63,
    0xFF9C27B0,
    0xFF673AB7,
    0xFF3F51B5,
    0xFF2196F3,
    0xFF00BCD4,
    0xFF009688,
    0xFF4FAF50,
    0xFFFFEB3B,
    0xFFFFC107,
    0xFFFF9800,
    0xFF795548,
    0xFF607D8F,
    0xFFFF9CA8,
  ];

  static const defaultAccentColors = <int>[
    0xFF000000,
    0xFF2563EB,
    0xFF0891B2,
    0xFF0D9488,
    0xFF4D7C0F,
    0xFFD97706,
    0xFFE11D48,
    0xFF7C3AED,
    0xFF4F46E5,
    0xFF475569,
  ];

  // 仅替换完整旧版预设前缀，保留追加的自选色与原选中项。
  static List<int> _upgradePalette(List<int> colors, int? selected) {
    final count = _legacyAccentColors.length;
    if (colors.length < count ||
        !listEquals(colors.sublist(0, count), _legacyAccentColors)) {
      return colors;
    }
    return {...defaultAccentColors, ...colors.skip(count), ?selected}.toList();
  }

  int? _accentColor = defaultAccentColors.first;
  List<int> _accentColors = List<int>.of(defaultAccentColors);
  AppNavigationMode _navigationMode = AppNavigationMode.automatic;
  AppBottomNavigationStyle _bottomNavigationStyle =
      AppBottomNavigationStyle.floating;
  bool _autoHideBottomNavigation = true;
  bool _showFeaturedCarousel = true;
  String _carouselExclusionRules = '';
  bool _showPosterRatings = true;
  bool _showSeriesEpisodeCounts = true;
  AppMotionPreference _motionPreference = AppMotionPreference.standard;
  AppPageTransition _pageTransition = AppPageTransition.system;
  bool _amoledDarkMode = false;
  bool _playerFollowAccent = true;
  CoveColorStyle _themeColorStyle = CoveColorStyle.vivid;
  AppFontScale _fontScale = AppFontScale.standard;
  bool _rememberLibraryTab = false;
  bool _rememberLibraryPosition = false;
  bool _episodeStillBackground = false;
  bool _doubleBackToExit = false;
  DetailTitleStyle _detailTitleStyle = DetailTitleStyle.platform;
  PosterSize _posterSize = PosterSize.standard;
  ListDensity _listDensity = ListDensity.standard;
  ImageQuality _imageQuality = ImageQuality.standard;
  ImageCacheLimit _imageCacheLimit = ImageCacheLimit.mb512;
  CacheExpiry _imageCacheExpiry = CacheExpiry.days30;
  bool _mediaDataCacheEnabled = true;
  CacheExpiry _mediaDataCacheExpiry = CacheExpiry.days30;
  bool _showDetailArtwork = true;
  bool _searchHistoryEnabled = true;
  int _aggregateMaxRows = 0;
  bool _showSearchTechnicalTags = false;
  OfflineDownloadNetworkPolicy _offlineDownloadNetworkPolicy =
      OfflineDownloadNetworkPolicy.wifiOnly;
  OfflineDownloadStorageReserve _offlineDownloadStorageReserve =
      OfflineDownloadStorageReserve.mb512;
  PlayerEnginePreference _playerEngine = PlayerEnginePreference.automatic;
  PlaybackVersionPreference _playbackVersionPreference =
      PlaybackVersionPreference.serverOrder;
  LivePlaybackPreference _livePlaybackPreference =
      LivePlaybackPreference.automatic;
  bool _autoPlayNext = true;
  bool _downloadNextEpisode = false;
  bool _rememberVideoSource = true;
  bool _rememberVideoQuality = false;
  bool _rememberAudioTrack = true;
  bool _rememberSubtitleTrack = true;
  int _calendarPastDays = 14;
  int _calendarFutureDays = 60;
  Map<int, String> _calendarHiddenShows = {};
  bool _calendarHideWatched = false;
  bool _calendarBangumiEnabled = false;
  String _calendarPublicTraktUsername = '';
  Set<CalendarServerSource> _calendarServerSources = const {};
  String _syncCalendarSource = 'trakt';
  String _syncContinueSource = 'mediaServer';
  String _syncFavoritesSource = 'mediaServer';
  String _syncDetailHistorySource = 'mediaServer';
  BackgroundPlaybackBehavior _backgroundPlaybackBehavior =
      BackgroundPlaybackBehavior.pause;
  bool _autoPictureInPicture = false;
  bool _mediaSessionEnabled = true;
  static BufferByteLimit get _defaultBufferLimit =>
      defaultTargetPlatform == TargetPlatform.windows
      ? BufferByteLimit.mib256
      : BufferByteLimit.mib128;

  StartupSpeedProfile _startupSpeedProfile = StartupSpeedProfile.smart;
  bool _detailPrewarmEnabled = true;
  bool _detailHeadPrefetchEnabled = false;
  bool _nextPreloadWifiOnly = true;
  bool _mpvPreloadNextEpisode = true;
  StreamingCacheSize _mpvStreamingCacheSize = StreamingCacheSize.wifi;
  bool _exoPreloadNextEpisode = true;
  StreamingCacheSize _exoStreamingCacheSize = StreamingCacheSize.wifi;
  bool _exoClearCacheAfterPlayback = false;
  SegmentSkipPolicy _introSkipPolicy = SegmentSkipPolicy.showButton;
  SegmentSkipPolicy _outroSkipPolicy = SegmentSkipPolicy.showButton;
  double _defaultSpeed = 1;
  bool _longPressSpeedEnabled = true;
  double get _longPressSpeed => _playerUiPreferences.longPressFastSpeed;
  String _defaultResizeMode = 'fit';
  int _seekStepSeconds = 10;
  SeekMode _seekMode = SeekMode.precise;
  int _controlOverlayDurationSeconds = 4;
  PlayerUiPreferences _playerUiPreferences = const PlayerUiPreferences();
  PlayerUiPreferences _savedPlayerUiPreferences = const PlayerUiPreferences();
  Future<void> _playerUiWriteTail = Future<void>.value();
  Anime4kMode _anime4kMode = Anime4kMode.off;
  String _mpvCustomConfiguration = '';
  bool _mpvGpuNextEnabled = false;
  bool _mpvFastDecodeEnabled = false;
  MpvDolbyVisionMode _mpvDolbyVisionMode = MpvDolbyVisionMode.hardware;
  bool _mpvReconnectEnabled = true;
  bool _mpvStretchImageSubtitlesEnabled = false;
  TrackLanguagePreference _audioLanguage = TrackLanguagePreference.system;
  TrackLanguagePreference _subtitleLanguage = TrackLanguagePreference.system;
  SubtitleChineseConversionPreference _subtitleChineseConversion =
      SubtitleChineseConversionPreference.off;
  SubtitleChineseConversionPreference _savedSubtitleChineseConversion =
      SubtitleChineseConversionPreference.off;
  Future<void> _subtitleChineseConversionWriteQueue = Future<void>.value();
  TrackLanguagePreference _secondarySubtitleLanguage =
      TrackLanguagePreference.system;
  int _secondarySubtitlePosition = 0;
  SubtitleAssOverride _primaryAssOverride = SubtitleAssOverride.no;
  SubtitleAssOverride _secondaryAssOverride = SubtitleAssOverride.strip;
  double _subtitleScale = 1;
  double _secondarySubtitleScale = 1;
  double _subtitleBottomPadding = .08;
  double _subtitleTopPadding = .05;
  int _subtitleBackgroundColor = 0xFF000000;
  double _subtitleBackgroundOpacity = 0;
  int _subtitleDelayMilliseconds = 0;
  int _subtitleColor = 0xFFFFFFFF;
  double _subtitleOpacity = 1.0;
  double _subtitleOutlineSize = 2.5;
  double _subtitleShadowOffset = 1.0;
  String? _subtitleFontPath;
  String? _subtitleFontFamily;
  String? _subtitleFontFileName;
  int _wifiMaxBitrateMbps = 120;
  int _mobileMaxBitrateMbps = 120;
  BufferPreset _bufferPreset = BufferPreset.balanced;
  BufferPreset _mpvBufferPreset = BufferPreset.balanced;
  BufferPreset _exoBufferPreset = BufferPreset.balanced;
  int _exoStartupBufferSeconds = 0;
  bool _exoHlsPrefetchEnabled = false;
  PlayerDefaultOrientation _defaultOrientation =
      PlayerDefaultOrientation.sensorLandscape;
  bool _centerDoubleTapEnabled = true;
  bool _sideDoubleTapSeekEnabled = true;
  bool _horizontalSeekGestureEnabled = true;
  bool _brightnessGestureEnabled = true;
  bool _volumeGestureEnabled = true;
  bool _danmakuEnabled = true;
  double _danmakuFontSize = 18;
  double _danmakuArea = .82;
  double _danmakuVerticalPosition = 0;
  double _danmakuDuration = 8;
  bool _danmakuShowTop = true;
  bool _danmakuShowBottom = true;
  bool _danmakuShowScroll = true;
  int _danmakuMaxRows = 0;
  int _danmakuScrollMaxRows = 0;
  int _danmakuTopMaxRows = 0;
  int _danmakuBottomMaxRows = 0;
  bool _danmakuHeatmapEnabled = false;
  bool _danmakuConvertToSimplified = false;
  DanmakuMatchPolicy _danmakuMatchPolicy = DanmakuMatchPolicy.automatic;
  List<DanmuApiEndpoint> _danmuApiEndpoints = const [];
  DecoderPreference _decoderPreference = DecoderPreference.automatic;
  DecoderPreference _mpvDecoderPreference = DecoderPreference.automatic;
  DecoderPreference _exoVideoDecoderPreference = DecoderPreference.automatic;
  DecoderPreference _exoAudioDecoderPreference = DecoderPreference.automatic;
  ExoAssRenderMode _exoAssRenderMode = ExoAssRenderMode.openGl;
  int _exoAssMaxRenderPixels = 0;
  bool _exoLibassEnabled = true;
  BufferTimeLimit _bufferTimeLimit = BufferTimeLimit.seconds60;
  BufferByteLimit _bufferByteLimit = _defaultBufferLimit;
  BufferTimeLimit _mpvBufferTimeLimit = BufferTimeLimit.seconds60;
  BufferByteLimit _mpvBufferByteLimit = _defaultBufferLimit;
  BufferTimeLimit _exoBufferTimeLimit = BufferTimeLimit.seconds60;
  BufferByteLimit _exoBufferByteLimit = _defaultBufferLimit;
  AudioOutputMode _audioOutputMode = AudioOutputMode.automatic;
  MusicReplayGainMode _musicReplayGainMode = MusicReplayGainMode.off;
  MusicSoundPreferences _musicSoundPreferences = const MusicSoundPreferences();
  bool _musicCacheEnabled = false;
  MusicCacheSize _musicCacheSize = MusicCacheSize.mb512;
  double _danmakuOpacity = .96;
  bool _danmakuBold = false;
  double _danmakuStrokeWidth = 1.5;
  double _danmakuShadow = 0;
  bool _danmakuOnBlackBars = true;
  double _danmakuLineHeight = 1.6;
  bool _danmakuAvoidOverlap = true;
  bool _danmakuMergeDuplicates = false;
  List<DanmakuFilterRule> _danmakuFilterRules = const [];
  int _danmakuTimeOffsetMilliseconds = 0;
  Map<String, MediaDisplayPreference> _mediaDisplayPreferences = const {};
  Map<String, MediaDisplayPreference>? _savedMediaDisplayPreferences;
  Future<void> _mediaDisplayPreferencesWrite = Future.value();
  Map<String, DanmakuMatchMemory> _danmakuMatchMemories = const {};
  Future<void> _danmakuMatchWriteQueue = Future<void>.value();
  List<DanmakuSeasonOffset> _danmakuSeasonOffsets = const [];
  int _danmakuSeasonCacheRevision = 0;
  Future<void> _danmakuSeasonOffsetWriteQueue = Future<void>.value();
  Map<String, PlaybackSelectionPreference> _playbackSelectionPreferences =
      const {};
  ServerListSort _serverListSort = ServerListSort.defaultOrder;
  ServerListLayout _serverListLayout = ServerListLayout.grid;
  bool _showServerUserNames = false;
  bool _showServerLastOpened = true;
  bool _retentionReminders = true;
  String? _dismissedRetentionDay;
  bool _crowdSegments = true;
  bool _pipSeek = true;
  bool _matchDanmakuWithYear = true;
  bool _remoteThumbnails = false;
  int _cellularMb = 16;
  bool _showPrivateServers = true;
  bool _showServerStatistics = true;
  bool _showResourceSearch = true;
  bool _hideResourceFolderFilter = true;
  var _serverFolders = <String, String>{};
  bool _checkForUpdatesOnStartup = false;
  UpdateChannel updateChannel = UpdateChannel.stable;
  String? skippedUpdateVersion;
  int updateRemindAfterEpochMs = 0;
  Future<void> deferUpdate(String? version) async {
    if (version != null) {
      await _storage.write(key: 'skippedUpdateVersion', value: version);
      skippedUpdateVersion = version;
    } else {
      final until = DateTime.now()
          .add(const Duration(days: 1))
          .millisecondsSinceEpoch;
      await _storage.write(
        key: 'updateRemindAfterEpochMs',
        value: until.toString(),
      );
      updateRemindAfterEpochMs = until;
    }
  }

  bool _ignoreInvalidCertificates = false;
  Map<CoveNetworkService, CoveProxyRoute> _networkProxyRoutes = const {};
  bool _autoOpenLastLibraryOnStartup = false;
  bool _cupertinoLandscapeMenuBottom = false;
  CupertinoGlassStyle _cupertinoGlassStyle = CupertinoGlassStyle.liquid;
  CupertinoGlassIntensity _cupertinoGlassIntensity =
      CupertinoGlassIntensity.standard;
  bool _hasCupertinoGlassStylePreference = false;
  CupertinoDetailTransition _cupertinoDetailTransition =
      CupertinoDetailTransition.cardExpand;
  CupertinoBottomBarBehavior _cupertinoBottomBarBehavior =
      CupertinoBottomBarBehavior.collapse;
  CupertinoBackgroundStyle _cupertinoBackgroundStyle =
      CupertinoBackgroundStyle.artwork;
  String _cupertinoFontPath = '';
  String _cupertinoFontName = '';
  bool _impellerEnabled = true;
  bool _mediaHttp2Enabled = false;
  List<CupertinoHomePageConfiguration> _cupertinoHomePages = const [];
  Map<String, CupertinoHomePageConfiguration> _cupertinoSourceHomePages =
      const {};
  CupertinoHomePageSelection? _cupertinoHomePageSelection;
  ThemeMode get themeMode => _themeMode;
  AppVisualStyle get visualStyle => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => AppVisualStyle.cupertino,
    _ => AppVisualStyle.material3,
  };
  bool get materialDynamicColorEnabled => _materialDynamicColorEnabled;
  AppPaletteStyle get paletteStyle => _paletteStyle;
  AppColorSpec get colorSpec => _colorSpec;
  AppLocalePreference get appLocalePreference => _appLocalePreference;

  /// A null locale leaves selection to the platform.
  Locale? get appLocale => switch (_appLocalePreference) {
    AppLocalePreference.system => null,
    AppLocalePreference.chinese => const Locale('zh'),
    AppLocalePreference.english => const Locale('en'),
  };

  /// A null value follows the platform dynamic color on Material 3.
  Color? get accentColor => _accentColor == null ? null : Color(_accentColor!);

  List<Color> get accentColors =>
      List<Color>.unmodifiable(_accentColors.map(Color.new));
  AppNavigationMode get navigationMode => _navigationMode;
  AppBottomNavigationStyle get bottomNavigationStyle => _bottomNavigationStyle;
  bool get autoHideBottomNavigation => _autoHideBottomNavigation;
  bool get showFeaturedCarousel => _showFeaturedCarousel;
  String get carouselExclusionRules => _carouselExclusionRules;
  bool get showPosterRatings => _showPosterRatings;
  bool get showSeriesEpisodeCounts => _showSeriesEpisodeCounts;
  bool get hasRestoreFailure => _hasRestoreFailure;
  AppMotionPreference get motionPreference => _motionPreference;
  AppPageTransition get pageTransition => _pageTransition;
  bool get amoledDarkMode => _amoledDarkMode;
  bool get playerFollowAccent => _playerFollowAccent;
  CoveColorStyle get themeColorStyle => _themeColorStyle;
  AppFontScale get fontScale => _fontScale;
  bool get rememberLibraryTab => _rememberLibraryTab;
  bool get rememberLibraryPosition => _rememberLibraryPosition;
  bool get episodeStillBackground => _episodeStillBackground;
  bool get doubleBackToExit => _doubleBackToExit;
  DetailTitleStyle get detailTitleStyle => _detailTitleStyle;
  PosterSize get posterSize => _posterSize;
  ListDensity get listDensity => _listDensity;
  ImageQuality get imageQuality => _imageQuality;
  ImageCacheLimit get imageCacheLimit => _imageCacheLimit;
  CacheExpiry get imageCacheExpiry => _imageCacheExpiry;
  bool get mediaDataCacheEnabled => _mediaDataCacheEnabled;
  CacheExpiry get mediaDataCacheExpiry => _mediaDataCacheExpiry;
  bool get showDetailArtwork => _showDetailArtwork;
  bool get searchHistoryEnabled => _searchHistoryEnabled;
  int get aggregateMaxRows => _aggregateMaxRows;
  bool get showSearchTechnicalTags => _showSearchTechnicalTags;
  OfflineDownloadNetworkPolicy get offlineDownloadNetworkPolicy =>
      _offlineDownloadNetworkPolicy;
  OfflineDownloadStorageReserve get offlineDownloadStorageReserve =>
      _offlineDownloadStorageReserve;
  PlayerEnginePreference get playerEngine => _playerEngine;
  PreferredVideoQuality get preferredVideoQuality =>
      PreferredVideoQuality.of(_playbackVersionPreference);
  PlaybackFallbackEngine get playbackFallbackEngine =>
      _playerUiPreferences.playbackFallbackEngine;
  EpisodePanelStyle? get episodePanelStyle =>
      _playerUiPreferences.episodePanelStyle;
  Future<void> setPreferredVideoQuality(PreferredVideoQuality q) =>
      setPlaybackVersionPreference(q.version);
  PlaybackVersionPreference get playbackVersionPreference =>
      _playbackVersionPreference;
  LivePlaybackPreference get livePlaybackPreference => _livePlaybackPreference;
  bool get autoPlayNext => _autoPlayNext;
  bool get downloadNextEpisode => _downloadNextEpisode;
  bool get rememberVideoSource => _rememberVideoSource;
  bool get rememberVideoQuality => _rememberVideoQuality;
  bool get rememberAudioTrack => _rememberAudioTrack;
  bool get rememberSubtitleTrack => _rememberSubtitleTrack;
  int get calendarPastDays => _calendarPastDays;
  int get calendarFutureDays => _calendarFutureDays;
  Map<int, String> get calendarHiddenShows =>
      Map.unmodifiable(_calendarHiddenShows);
  bool get calendarHideWatched => _calendarHideWatched;
  bool get calendarBangumiEnabled => _calendarBangumiEnabled;
  String get calendarPublicTraktUsername => _calendarPublicTraktUsername;
  Set<CalendarServerSource> get calendarServerSources =>
      Set.unmodifiable(_calendarServerSources);
  String get syncCalendarSource => _syncCalendarSource;
  String get syncContinueSource => _syncContinueSource;
  String get syncFavoritesSource => _syncFavoritesSource;
  String get syncDetailHistorySource => _syncDetailHistorySource;
  TraktService? get calendarSyncService => syncServiceFor(_syncCalendarSource);
  TraktService? syncServiceFor(String source) => switch (source) {
    'trakt' => trakt,
    'ducklog' => ducklog,
    _ => null,
  };

  List<TraktService> get connectedActivitySyncServices => [
    for (final service in [trakt, ducklog])
      if (service.connected && service.syncEnabled) service,
  ];
  BackgroundPlaybackBehavior get backgroundPlaybackBehavior =>
      _backgroundPlaybackBehavior;
  bool get autoPictureInPicture => _autoPictureInPicture;
  bool get mediaSessionEnabled => _mediaSessionEnabled;
  StartupSpeedProfile get startupSpeedProfile => _startupSpeedProfile;
  bool get detailPrewarmEnabled => _detailPrewarmEnabled;
  bool get detailHeadPrefetchEnabled => _detailHeadPrefetchEnabled;
  bool get nextPreloadWifiOnly => _nextPreloadWifiOnly;
  bool get mpvPreloadNextEpisode => _mpvPreloadNextEpisode;
  StreamingCacheSize get mpvStreamingCacheSize => _mpvStreamingCacheSize;
  bool get exoPreloadNextEpisode => _exoPreloadNextEpisode;
  StreamingCacheSize get exoStreamingCacheSize => _exoStreamingCacheSize;
  bool get exoClearCacheAfterPlayback => _exoClearCacheAfterPlayback;
  SegmentSkipPolicy get introSkipPolicy => _introSkipPolicy;
  SegmentSkipPolicy get outroSkipPolicy => _outroSkipPolicy;
  double get defaultSpeed => _defaultSpeed;
  bool get longPressSpeedEnabled => _longPressSpeedEnabled;
  double get longPressSpeed => _longPressSpeed;
  String get defaultResizeMode => _defaultResizeMode;
  int get seekStepSeconds => _seekStepSeconds;
  SeekMode get seekMode => _seekMode;
  int get controlOverlayDurationSeconds => _controlOverlayDurationSeconds;
  PlayerUiPreferences get playerUiPreferences => _playerUiPreferences;
  Anime4kMode get anime4kMode => _anime4kMode;
  String get mpvCustomConfiguration => _mpvCustomConfiguration;
  bool get mpvGpuNextEnabled => _mpvGpuNextEnabled;
  bool get mpvFastDecodeEnabled => _mpvFastDecodeEnabled;
  MpvDolbyVisionMode get mpvDolbyVisionMode => _mpvDolbyVisionMode;
  bool get mpvDolbyVisionFixEnabled =>
      _mpvDolbyVisionMode != MpvDolbyVisionMode.off;
  bool get mpvReconnectEnabled => _mpvReconnectEnabled;
  bool get mpvStretchImageSubtitlesEnabled => _mpvStretchImageSubtitlesEnabled;
  TrackLanguagePreference get audioLanguage => _audioLanguage;
  TrackLanguagePreference get subtitleLanguage => _subtitleLanguage;
  SubtitleChineseConversionPreference get subtitleChineseConversion =>
      _subtitleChineseConversion;
  TrackLanguagePreference get secondarySubtitleLanguage =>
      _secondarySubtitleLanguage;
  int get secondarySubtitlePosition => _secondarySubtitlePosition;
  SubtitleAssOverride get primaryAssOverride => _primaryAssOverride;
  SubtitleAssOverride get secondaryAssOverride => _secondaryAssOverride;
  double get subtitleScale => _subtitleScale;
  double get secondarySubtitleScale => _secondarySubtitleScale;
  double get subtitleBottomPadding => _subtitleBottomPadding;
  double get subtitleTopPadding => _subtitleTopPadding;
  int get subtitleBackgroundColor => _subtitleBackgroundColor;
  double get subtitleBackgroundOpacity => _subtitleBackgroundOpacity;
  int get subtitleDelayMilliseconds => _subtitleDelayMilliseconds;
  int get subtitleColor => _subtitleColor;
  double get subtitleOpacity => _subtitleOpacity;
  double get subtitleOutlineSize => _subtitleOutlineSize;
  double get subtitleShadowOffset => _subtitleShadowOffset;
  String? get subtitleFontPath => _subtitleFontPath;
  String? get subtitleFontFamily => _subtitleFontFamily;
  String? get subtitleFontFileName => _subtitleFontFileName;
  int get wifiMaxBitrateMbps => _wifiMaxBitrateMbps;
  int get mobileMaxBitrateMbps => _mobileMaxBitrateMbps;
  BufferPreset get bufferPreset => _bufferPreset;
  BufferPreset get mpvBufferPreset => _mpvBufferPreset;
  BufferPreset get exoBufferPreset => _exoBufferPreset;
  int get exoStartupBufferSeconds => _exoStartupBufferSeconds;
  bool get exoHlsPrefetchEnabled => _exoHlsPrefetchEnabled;
  PlayerDefaultOrientation get defaultOrientation => _defaultOrientation;
  bool get centerDoubleTapEnabled => _centerDoubleTapEnabled;
  bool get sideDoubleTapSeekEnabled => _sideDoubleTapSeekEnabled;
  bool get horizontalSeekGestureEnabled => _horizontalSeekGestureEnabled;
  bool get brightnessGestureEnabled => _brightnessGestureEnabled;
  bool get volumeGestureEnabled => _volumeGestureEnabled;
  bool get danmakuEnabled => _danmakuEnabled;
  double get danmakuFontSize => _danmakuFontSize;
  double get danmakuArea => _danmakuArea;
  double get danmakuVerticalPosition => _danmakuVerticalPosition;
  double get danmakuDuration => _danmakuDuration;
  bool get danmakuShowTop => _danmakuShowTop;
  bool get danmakuShowBottom => _danmakuShowBottom;
  bool get danmakuShowScroll => _danmakuShowScroll;
  int get danmakuMaxRows => _danmakuMaxRows;
  int get danmakuScrollMaxRows => _danmakuScrollMaxRows;
  int get danmakuTopMaxRows => _danmakuTopMaxRows;
  int get danmakuBottomMaxRows => _danmakuBottomMaxRows;
  bool get danmakuHeatmapEnabled => _danmakuHeatmapEnabled;
  bool get danmakuConvertToSimplified => _danmakuConvertToSimplified;
  DanmakuMatchPolicy get danmakuMatchPolicy => _danmakuMatchPolicy;
  List<DanmuApiEndpoint> get danmuApiEndpoints =>
      List<DanmuApiEndpoint>.unmodifiable(_danmuApiEndpoints);
  DecoderPreference get decoderPreference => _decoderPreference;
  DecoderPreference get mpvDecoderPreference => _mpvDecoderPreference;
  ExoVideoDecodeMode get exoVideoDecodeMode =>
      ExoVideoDecodeMode.from(_exoVideoDecoderPreference);
  Future<void> setExoVideoDecodeMode(ExoVideoDecodeMode mode) =>
      setExoVideoDecoderPreference(mode.preference);
  DecoderPreference get exoVideoDecoderPreference => _exoVideoDecoderPreference;
  DecoderPreference get exoAudioDecoderPreference => _exoAudioDecoderPreference;
  BufferTimeLimit get bufferTimeLimit => _bufferTimeLimit;
  BufferByteLimit get bufferByteLimit => _bufferByteLimit;
  BufferTimeLimit get mpvBufferTimeLimit => _mpvBufferTimeLimit;
  BufferByteLimit get mpvBufferByteLimit =>
      defaultTargetPlatform == TargetPlatform.android &&
          _mpvBufferByteLimit == BufferByteLimit.mib256
      ? BufferByteLimit.mib128
      : _mpvBufferByteLimit;
  BufferTimeLimit get exoBufferTimeLimit => _exoBufferTimeLimit;
  BufferByteLimit get exoBufferByteLimit =>
      _exoBufferByteLimit == BufferByteLimit.mib256
      ? BufferByteLimit.mib128
      : _exoBufferByteLimit;
  AudioOutputMode get audioOutputMode => _audioOutputMode;
  MusicReplayGainMode get musicReplayGainMode => _musicReplayGainMode;
  MusicSoundPreferences get musicSoundPreferences => _musicSoundPreferences;
  bool get musicCacheEnabled => _musicCacheEnabled;
  MusicCacheSize get musicCacheSize => _musicCacheSize;
  ExoAssRenderMode get exoAssRenderMode => _exoAssRenderMode;
  int get exoAssMaxRenderPixels => _exoAssMaxRenderPixels;
  bool get exoLibassEnabled => _exoLibassEnabled;
  double get danmakuOpacity => _danmakuOpacity;
  bool get danmakuBold => _danmakuBold;
  double get danmakuStrokeWidth => _danmakuStrokeWidth;
  double get danmakuShadow => _danmakuShadow;
  bool get danmakuOnBlackBars => _danmakuOnBlackBars;
  double get danmakuLineHeight => _danmakuLineHeight;
  bool get danmakuAvoidOverlap => _danmakuAvoidOverlap;
  bool get danmakuMergeDuplicates => _danmakuMergeDuplicates;
  List<DanmakuFilterRule> get danmakuFilterRules =>
      List<DanmakuFilterRule>.unmodifiable(_danmakuFilterRules);
  int get danmakuTimeOffsetMilliseconds => _danmakuTimeOffsetMilliseconds;
  ServerListSort get serverListSort => _serverListSort;
  ServerListLayout get serverListLayout => _serverListLayout;
  bool get showServerUserNames => _showServerUserNames;
  bool get showServerLastOpened => _showServerLastOpened;
  bool get retentionReminders => _retentionReminders;
  String? get dismissedRetentionDay => _dismissedRetentionDay;
  bool get crowdSegments => _crowdSegments;
  bool get pipSeek => _pipSeek;
  bool get matchDanmakuWithYear => _matchDanmakuWithYear;
  bool get remoteThumbnails => _remoteThumbnails;
  int get cellularMb => _cellularMb;
  bool get showPrivateServers => _showPrivateServers;
  bool get showServerStatistics => _showServerStatistics;
  bool get showResourceSearch => _showResourceSearch;
  bool get hideResourceFolderFilter => _hideResourceFolderFilter;
  Map<String, String> get serverFolders => Map.unmodifiable(_serverFolders);
  String? serverFolder(String serverId) => _serverFolders[serverId.trim()];
  List<String> get serverFolderNames =>
      _serverFolders.values
          .where((folder) => folder.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  bool get checkForUpdatesOnStartup => _checkForUpdatesOnStartup;
  bool get includePrereleases => updateChannel != UpdateChannel.stable;
  bool get autoOpenLastLibraryOnStartup => _autoOpenLastLibraryOnStartup;
  List<CupertinoHomePageConfiguration> get cupertinoHomePages =>
      List.unmodifiable(_cupertinoHomePages);
  Map<String, CupertinoHomePageConfiguration> get cupertinoSourceHomePages =>
      Map.unmodifiable(_cupertinoSourceHomePages);
  CupertinoHomePageSelection? get cupertinoHomePageSelection =>
      _cupertinoHomePageSelection;
  String get tmdbReadAccessToken =>
      _tmdbUserToken.isNotEmpty ? _tmdbUserToken : _config.tmdbReadAccessToken;
  bool get hasTmdbUserToken => _tmdbUserToken.isNotEmpty;
  String get tmdbApiBaseUrl => _tmdbApiBaseUrl;
  String get tmdbImageBaseUrl => _tmdbImageBaseUrl;
  String get tmdbLanguage => _tmdbLanguage;
  String get aiSubtitleApiBaseUrl => _aiSubtitleApiBaseUrl;
  String get aiSubtitleApiKey => _aiSubtitleApiKey;
  // 仅本次运行有效，各播放会话在打开时记录此设置。
  bool _privatePlayback = false;
  bool get privatePlayback => _privatePlayback;

  void setPrivatePlayback(bool value) {
    _privatePlayback = value;
    notifyListeners();
  }

  bool get hasAiSubtitleApiKey => _aiSubtitleApiKey.isNotEmpty;
  bool get isAiSubtitleConfigured {
    final uri = Uri.tryParse(_aiSubtitleApiBaseUrl);
    return AiSubtitleEndpointPolicy.isValidApiBaseUrl(uri) &&
        _aiSubtitleModel.trim().isNotEmpty &&
        (_aiSubtitleApiKey.trim().isNotEmpty ||
            !AiSubtitleEndpointPolicy.requiresApiKey(uri!));
  }

  bool get skipAiSubtitleCostWarning => _skipAiSubtitleCostWarning;
  String get aiSubtitleModel => _aiSubtitleModel;
  String get aiSubtitleTargetLanguage => _aiSubtitleTargetLanguage;
  bool get aiSubtitleBilingual => _aiSubtitleBilingual;
  int get aiSubtitleBatchSize => _aiSubtitleBatchSize;
  String get aiSubtitleCustomPrompt => _aiSubtitleCustomPrompt;
  int get aiSubtitleUsedTokens => _aiSubtitleUsedTokens;
  String get aiSpeechApiBaseUrl => _aiSpeechApiBaseUrl;
  String get aiSpeechApiKey => _aiSpeechApiKey;
  bool get hasAiSpeechApiKey => _aiSpeechApiKey.isNotEmpty;
  String get aiSpeechModel => _aiSpeechModel;
  String get aiSpeechLanguage => _aiSpeechLanguage;
  bool get aiSpeechTranslateAfterRecognition =>
      _aiSpeechTranslateAfterRecognition;
  String get aiSpeechMode => _aiSpeechMode;

  List<_AiProfile> _aiProfiles = [];
  final _profileKeys = <String, String>{};
  List<String> get aiProfileLabels => [
    for (final profile in _aiProfiles)
      '${Uri.tryParse(profile.url)?.host ?? '未知服务'} · ${profile.model}',
  ];
  bool _savingProfiles = false;

  static String _validTmdbBaseUrl(
    String value, {
    required String defaultValue,
  }) {
    final normalized = value.trim().replaceFirst(RegExp(r'/+$'), '');
    if (normalized.isEmpty) return defaultValue;
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('请输入有效的 HTTPS 地址');
    }
    return normalized;
  }

  bool get hasRestoredFromStorage => _hasRestoredFromStorage;

  PlaybackPreferences playbackPreferences() => PlaybackPreferences(
    autoPlayNext: _autoPlayNext,
    backgroundPlaybackBehavior: _backgroundPlaybackBehavior,
    mediaSessionEnabled: _mediaSessionEnabled,
    mpvPreloadNextEpisode: _mpvPreloadNextEpisode,
    mpvStreamingCacheSize: _mpvStreamingCacheSize,
    exoPreloadNextEpisode: _exoPreloadNextEpisode,
    exoStreamingCacheSize: _exoStreamingCacheSize,
    exoClearCacheAfterPlayback: _exoClearCacheAfterPlayback,
    introSkipPolicy: _introSkipPolicy,
    outroSkipPolicy: _outroSkipPolicy,
    defaultSpeed: _defaultSpeed,
    longPressSpeedEnabled: _longPressSpeedEnabled,
    longPressSpeed: _longPressSpeed,
    defaultResizeMode: _defaultResizeMode,
    seekStepSeconds: _seekStepSeconds,
    seekMode: _seekMode,
    controlOverlayDurationSeconds: _controlOverlayDurationSeconds,
    anime4kMode: _anime4kMode,
    mpvCustomConfiguration: _mpvCustomConfiguration,
    mpvGpuNextEnabled: _mpvGpuNextEnabled,
    mpvFastDecodeEnabled: _mpvFastDecodeEnabled,
    mpvDolbyVisionFixEnabled: mpvDolbyVisionFixEnabled,
    mpvStretchImageSubtitlesEnabled: _mpvStretchImageSubtitlesEnabled,
    audioLanguage: _audioLanguage,
    subtitleLanguage: _subtitleLanguage,
    subtitleChineseConversion: _subtitleChineseConversion,
    secondarySubtitleLanguage: _secondarySubtitleLanguage,
    secondarySubtitlePosition: _secondarySubtitlePosition,
    primaryAssOverride: _primaryAssOverride,
    secondaryAssOverride: _secondaryAssOverride,
    subtitleScale: _subtitleScale,
    secondarySubtitleScale: _secondarySubtitleScale,
    subtitleBottomPadding: _subtitleBottomPadding,
    subtitleTopPadding: _subtitleTopPadding,
    subtitleBackgroundColor: _subtitleBackgroundColor,
    subtitleBackgroundOpacity: _subtitleBackgroundOpacity,
    subtitleDelayMilliseconds: _subtitleDelayMilliseconds,
    subtitleColor: _subtitleColor,
    subtitleOpacity: _subtitleOpacity,
    subtitleOutlineSize: _subtitleOutlineSize,
    subtitleShadowOffset: _subtitleShadowOffset,
    subtitleFontPath: _subtitleFontPath,
    subtitleFontFamily: _subtitleFontFamily,
    wifiMaxBitrateMbps: _wifiMaxBitrateMbps,
    mobileMaxBitrateMbps: _mobileMaxBitrateMbps,
    mpvBufferPreset: _mpvBufferPreset,
    exoBufferPreset: _exoBufferPreset,
    exoStartupBufferSeconds: _exoStartupBufferSeconds,
    exoHlsPrefetchEnabled: _exoHlsPrefetchEnabled,
    defaultOrientation: _defaultOrientation,
    centerDoubleTapEnabled: _centerDoubleTapEnabled,
    sideDoubleTapSeekEnabled: _sideDoubleTapSeekEnabled,
    horizontalSeekGestureEnabled: _horizontalSeekGestureEnabled,
    brightnessGestureEnabled: _brightnessGestureEnabled,
    volumeGestureEnabled: _volumeGestureEnabled,
    danmakuEnabled: _danmakuEnabled,
    danmakuFontSize: _danmakuFontSize,
    danmakuArea: _danmakuArea,
    danmakuVerticalPosition: _danmakuVerticalPosition,
    danmakuDuration: _danmakuDuration,
    danmakuShowTop: _danmakuShowTop,
    danmakuShowBottom: _danmakuShowBottom,
    danmakuShowScroll: _danmakuShowScroll,
    danmakuMaxRows: _danmakuMaxRows,
    danmakuScrollMaxRows: _danmakuScrollMaxRows,
    danmakuTopMaxRows: _danmakuTopMaxRows,
    danmakuBottomMaxRows: _danmakuBottomMaxRows,
    danmakuHeatmapEnabled: _danmakuHeatmapEnabled,
    danmakuConvertToSimplified: _danmakuConvertToSimplified,
    danmakuMatchPolicy: _danmakuMatchPolicy,
    mpvDecoderPreference: _mpvDecoderPreference,
    exoVideoDecoderPreference: _exoVideoDecoderPreference,
    exoAudioDecoderPreference: _exoAudioDecoderPreference,
    mpvBufferTimeLimit: _mpvBufferTimeLimit,
    mpvBufferByteLimit: mpvBufferByteLimit,
    exoBufferTimeLimit: _exoBufferTimeLimit,
    exoBufferByteLimit: exoBufferByteLimit,
    audioOutputMode: _audioOutputMode,
    danmakuOpacity: _danmakuOpacity,
    danmakuBold: _danmakuBold,
    danmakuStrokeWidth: _danmakuStrokeWidth,
    danmakuShadow: _danmakuShadow,
    danmakuOnBlackBars: _danmakuOnBlackBars,
    danmakuLineHeight: _danmakuLineHeight,
    danmakuAvoidOverlap: _danmakuAvoidOverlap,
    danmakuMergeDuplicates: _danmakuMergeDuplicates,
    danmakuFilterRules: _danmakuFilterRules,
    danmakuTimeOffsetMilliseconds: _danmakuTimeOffsetMilliseconds,
    playbackVersionPreference: _playbackVersionPreference,
    livePlaybackPreference: _livePlaybackPreference,
    exoAssRenderMode: _exoAssRenderMode,
    exoAssMaxRenderPixels: _exoAssMaxRenderPixels,
    exoLibassEnabled: _exoLibassEnabled,
  );

  MediaDisplayPreference mediaDisplayPreference(
    String serverId,
    String mediaId,
  ) =>
      _mediaDisplayPreferences[_mediaKey(serverId, mediaId)] ??
      const MediaDisplayPreference();

  DanmakuMatchMemory? danmakuMatchMemory(String serverId, String mediaId) =>
      _danmakuMatchMemories[_mediaKey(serverId, mediaId)];

  List<DanmakuMatchMemory> danmakuMatchMemoriesForServer(String serverId) {
    final normalized = serverId.trim();
    if (normalized.isEmpty) return const [];
    return _danmakuMatchMemories.entries
        .where((entry) => _keyServerId(entry.key) == normalized)
        .map((entry) => entry.value)
        .toList(growable: false);
  }

  int get danmakuSeasonCacheRevision => _danmakuSeasonCacheRevision;

  void _advanceDanmakuSeasonCacheRevision() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _danmakuSeasonCacheRevision = now > _danmakuSeasonCacheRevision
        ? now
        : _danmakuSeasonCacheRevision + 1;
  }

  List<DanmakuSeasonOffset> danmakuSeasonOffsets({
    required String serverId,
    required String userId,
    required String seriesId,
    required String seasonId,
    String? endpointUrl,
  }) => _danmakuSeasonOffsets
      .where(
        (rule) =>
            rule.serverId == serverId &&
            rule.userId == userId &&
            rule.seriesId == seriesId &&
            rule.seasonId == seasonId &&
            (endpointUrl == null || rule.endpointUrl == endpointUrl),
      )
      .toList(growable: false);

  /// Resolves account defaults first, then series and item overrides.
  PlaybackSelectionPreference playbackSelection(
    String serverId,
    String userId,
    String mediaId, {
    String? seriesId,
    String? seasonId,
  }) {
    final season =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.season,
          seasonId,
        )];
    final account =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.account,
        )];
    final series =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.series,
          seriesId,
        )];
    final item =
        _playbackSelectionPreferences[_playbackSelectionKey(
          serverId,
          userId,
          PlaybackSelectionScope.item,
          mediaId,
        )];
    return (item ?? const PlaybackSelectionPreference())
        .mergeOver(season ?? const PlaybackSelectionPreference())
        .mergeOver(
          (series ?? const PlaybackSelectionPreference()).mergeOver(
            account ?? const PlaybackSelectionPreference(),
          ),
        )
        .onlyEnabled(
          source: _rememberVideoSource,
          quality: _rememberVideoQuality,
          audio: _rememberAudioTrack,
          subtitle: _rememberSubtitleTrack,
        );
  }

  Future<void> restore() {
    final revisionAtStart = _changeRevision;
    return _serializeRestoreOperation(() => _restoreImpl(revisionAtStart))
        .whenComplete(() {
          _savedDanmakuValues.clear();
          _hasRestoredFromStorage = true;
        });
  }

  @override
  void notifyListeners() {
    _changeRevision++;
    super.notifyListeners();
  }

  /// Coalesces slider-like preference writes while keeping each setter's
  /// returned future complete after the latest value reaches secure storage.
  Future<void> _writeDebounced(String key, String value) {
    final waiter = Completer<void>();
    _debounceValues[key] = value;
    _debounceWaiters.putIfAbsent(key, () => []).add(waiter);
    _debounceTimers[key]?.cancel();
    _debounceTimers[key] = Timer(
      _highFrequencyWriteDelay,
      () => unawaited(_flushDebounced(key)),
    );
    return waiter.future;
  }

  Future<void> _flushDebounced(String key) async {
    _debounceTimers.remove(key);
    final value = _debounceValues.remove(key);
    final waiters = _debounceWaiters.remove(key) ?? const [];
    if (value == null) {
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
      return;
    }
    try {
      final previous = _debounceWriteTails[key] ?? Future<void>.value();
      final write = previous.then(
        (_) => _storage.write(key: key, value: value),
      );
      _debounceWriteTails[key] = write.catchError((Object _) {});
      await write;
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
    } on Object catch (error, stackTrace) {
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.completeError(error, stackTrace);
      }
    }
  }

  Future<void> _setDanmakuDisplayValue<T extends Object>(
    String key,
    T value,
    T Function() read,
    void Function(T) apply,
  ) async {
    final previous = read();
    if (previous == value) return;
    _savedDanmakuValues.putIfAbsent(key, () => previous);
    apply(value);
    notifyListeners();
    try {
      await _writeDebounced(key, value.toString());
      _savedDanmakuValues[key] = value;
    } on Object {
      if (read() == value) {
        apply((_savedDanmakuValues[key] ?? previous) as T);
        notifyListeners();
      }
      rethrow;
    }
  }

  @override
  void dispose() {
    trakt.dispose();
    ducklog.dispose();
    simkl.dispose();
    wetrakr.dispose();
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _debounceValues.clear();
    for (final waiters in _debounceWaiters.values) {
      for (final waiter in waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
    }
    _debounceWaiters.clear();
    super.dispose();
  }

  Future<T> _serializeRestoreOperation<T>(Future<T> Function() operation) {
    final result = _restoreOperationQueue.then<T>((_) => operation());
    _restoreOperationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> _writeAccentPreferences() async {
    await Future.wait([
      _storage.write(
        key: _accentColorKey,
        value: _accentColor?.toString() ?? 'system',
      ),
      _storage.write(key: _accentColorsKey, value: jsonEncode(_accentColors)),
    ]);
  }

  static bool _isSubtitleScale(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleScaleMinimum &&
      value <= _subtitleScaleMaximum;

  static bool _isSubtitleBottomPadding(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleBottomPaddingMinimum &&
      value <= _subtitleBottomPaddingMaximum;

  static bool _isSubtitleDelay(int? value) =>
      value != null &&
      value >= _subtitleDelayMinimum &&
      value <= _subtitleDelayMaximum;

  static bool _isSubtitleColor(int? value) =>
      value != null && value >= 0 && value <= 0xFFFFFFFF;

  static bool _isSubtitleOpacity(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleOpacityMinimum &&
      value <= _subtitleOpacityMaximum;

  static bool _isSubtitleOutlineSize(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleOutlineMinimum &&
      value <= _subtitleOutlineMaximum;

  static bool _isSubtitleShadowOffset(double? value) =>
      value != null &&
      value.isFinite &&
      value >= _subtitleShadowMinimum &&
      value <= _subtitleShadowMaximum;

  static T? _enumFor<T extends Enum>(String? name, Iterable<T> values) {
    if (name == null) return null;
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static int _opaqueArgb(Color value) => value.toARGB32() | 0xFF000000;

  static bool _isAccentArgb(int value) =>
      value >= 0xFF000000 && value <= 0xFFFFFFFF;

  static int? _accentColorFor(String? value) {
    if (value == null || value == 'system') return null;
    final parsed = int.tryParse(value);
    return parsed != null && _isAccentArgb(parsed) ? parsed : null;
  }

  static List<int>? _accentColorsFor(String? value) {
    if (value == null) return null;
    try {
      return _accentColorsFromBackup(jsonDecode(value));
    } on FormatException {
      return null;
    }
  }

  static List<int>? _accentColorsFromBackup(Object? value) {
    if (value is! List || value.length > maxAccentColors) return null;
    final colors = <int>[];
    final seen = <int>{};
    for (final raw in value) {
      if (raw is! int || !_isAccentArgb(raw) || !seen.add(raw)) {
        return null;
      }
      colors.add(raw);
    }
    return colors;
  }

  static bool _sameColors(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static String _mediaKey(String serverId, String mediaId) {
    final server = serverId.trim();
    final media = mediaId.trim();
    if (server.isEmpty ||
        media.isEmpty ||
        server.contains('\u0000') ||
        media.contains('\u0000')) {
      return '';
    }
    return '$server\u0000$media';
  }

  static String _keyServerId(String key) {
    final split = key.indexOf('\u0000');
    return split < 0 ? '' : key.substring(0, split);
  }

  static String _playbackSelectionKey(
    String serverId,
    String userId,
    PlaybackSelectionScope scope, [
    String? scopeId,
  ]) {
    final server = serverId.trim();
    final user = userId.trim();
    final id = scopeId?.trim() ?? '';
    final needsId = scope != PlaybackSelectionScope.account;
    if (server.isEmpty ||
        user.isEmpty ||
        (needsId && id.isEmpty) ||
        server.contains('\u0000') ||
        user.contains('\u0000') ||
        id.contains('\u0000')) {
      return '';
    }
    return '$server\u0000$user\u0000${scope.name}\u0000$id';
  }

  static String _playbackSelectionServerId(String key) {
    final split = key.indexOf('\u0000');
    return split < 0 ? '' : key.substring(0, split);
  }

  static Map<String, Object?> _playbackSelectionBackupEntry(
    String key,
    PlaybackSelectionPreference value,
  ) {
    final parts = key.split('\u0000');
    return {
      'serverId': parts.length == 4 ? parts[0] : '',
      'userId': parts.length == 4 ? parts[1] : '',
      'scope': parts.length == 4 ? parts[2] : '',
      'scopeId': parts.length == 4 && parts[3].isNotEmpty ? parts[3] : null,
      'selection': value.toJson(),
    };
  }

  static List<DanmakuFilterRule> _normalizeDanmakuFilterRules(
    Iterable<DanmakuFilterRule> values,
  ) {
    final seen = <String>{};
    final result = <DanmakuFilterRule>[];
    for (final rule in values) {
      final pattern = rule.pattern.trim();
      if (pattern.isEmpty || pattern.length > 80) continue;
      final normalized = DanmakuFilterRule(pattern: pattern, type: rule.type);
      if (!normalized.isValid) continue;
      final key = '${normalized.type.name}\u0000${pattern.toLowerCase()}';
      if (!seen.add(key)) continue;
      result.add(normalized);
      if (result.length == maxDanmakuFilterRules) break;
    }
    return List<DanmakuFilterRule>.unmodifiable(result);
  }

  static bool _sameFilterRules(
    List<DanmakuFilterRule> left,
    List<DanmakuFilterRule> right,
  ) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index].type != right[index].type ||
          left[index].pattern != right[index].pattern) {
        return false;
      }
    }
    return true;
  }

  static double _danmakuOpacityFor(String? value) {
    final parsed = double.tryParse(value ?? '');
    return _validDanmakuOpacity(parsed) ? parsed! : .96;
  }

  static int _danmakuTimeOffsetFor(String? value) {
    final parsed = int.tryParse(value ?? '');
    return _validDanmakuTimeOffset(parsed);
  }

  static int _validDanmakuTimeOffset(Object? value) {
    if (value is int &&
        value >= _danmakuTimeOffsetMinimum &&
        value <= _danmakuTimeOffsetMaximum) {
      return value;
    }
    return 0;
  }

  static int _danmakuMaxRowsFor(String? value) {
    final parsed = int.tryParse(value ?? '');
    return _validDanmakuMaxRows(parsed) ? parsed! : 0;
  }

  static DanmakuMatchPolicy _danmakuMatchPolicyFor(String? value) {
    for (final policy in DanmakuMatchPolicy.values) {
      if (policy.name == value) return policy;
    }
    return DanmakuMatchPolicy.automatic;
  }

  static LivePlaybackPreference _livePlaybackPreferenceFor(String? value) {
    for (final preference in LivePlaybackPreference.values) {
      if (preference.name == value) return preference;
    }
    return LivePlaybackPreference.automatic;
  }

  static List<DanmakuFilterRule> _danmakuFilterRulesFor(String? value) {
    if (value == null) return const [];
    try {
      final decoded = jsonDecode(value);
      if (decoded is! List) return const [];
      return _normalizeDanmakuFilterRules(
        decoded.map(DanmakuFilterRule.fromJson).whereType<DanmakuFilterRule>(),
      );
    } on FormatException {
      return const [];
    }
  }

  static List<DanmakuFilterRule>? _danmakuFilterRulesFromBackup(Object? value) {
    if (value is! List || value.length > maxDanmakuFilterRules) return null;
    final rules = <DanmakuFilterRule>[];
    for (final entry in value) {
      final rule = DanmakuFilterRule.fromJson(entry);
      if (rule == null) return null;
      rules.add(rule);
    }
    final normalized = _normalizeDanmakuFilterRules(rules);
    return normalized.length == value.length ? normalized : null;
  }
}
