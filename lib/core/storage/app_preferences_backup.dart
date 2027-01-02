part of 'app_preferences.dart';

extension AppPreferencesBackup on AppPreferences {
  Map<String, Object?> toBackupJson() => {
    ..._portableJson(),
    'themeMode': _themeMode.name,
    'materialDynamicColorEnabled': _materialDynamicColorEnabled,
    'miuixMonetEnabled': false,
    'miuixPaletteStyle': _paletteStyle.name,
    'colorSpec': _colorSpec.name,
    'miuixBlurEnabled': false,
    'miuixLiquidGlassEnabled': false,
    'appLocale': _appLocalePreference.name,
    'accentColor': _accentColor,
    'accentColors': List<int>.of(_accentColors),
    'navigationMode': _navigationMode.name,
    'bottomNavigationStyle': _bottomNavigationStyle.name,
    'autoHideBottomNavigation': _autoHideBottomNavigation,
    'showFeaturedCarousel': _showFeaturedCarousel,
    'carouselExclusionRules': _carouselExclusionRules,
    'showPosterRatings': _showPosterRatings,
    'showSeriesEpisodeCounts': _showSeriesEpisodeCounts,
    'autoOpenLastLibraryOnStartup': _autoOpenLastLibraryOnStartup,
    'cupertinoLandscapeMenuBottom': _cupertinoLandscapeMenuBottom,
    'cupertinoGlassStyle': _cupertinoGlassStyle.name,
    'cupertinoGlassIntensity': _cupertinoGlassIntensity.name,
    'cupertinoDetailTransition': _cupertinoDetailTransition.name,
    'cupertinoBottomBarBehavior': _cupertinoBottomBarBehavior.name,
    'cupertinoBackgroundStyle': _cupertinoBackgroundStyle.name,
    'cupertinoHomePages': _cupertinoHomePages
        .map((entry) => entry.toJson())
        .toList(),
    'cupertinoSourceHomePages': {
      for (final entry in _cupertinoSourceHomePages.entries)
        entry.key: entry.value.toJson(),
    },
    'cupertinoHomePageSelection': _cupertinoHomePageSelection?.toJson(),
    'motionPreference': _motionPreference.name,
    'pageTransition': _pageTransition.name,
    'amoledDarkMode': _amoledDarkMode,
    'playerFollowAccent': _playerFollowAccent,
    'themeColorStyle': _themeColorStyle.name,
    'fontScale': _fontScale.name,
    'rememberLibraryTab': _rememberLibraryTab,
    'rememberLibraryPosition': _rememberLibraryPosition,
    'episodeStillBackground': _episodeStillBackground,
    'doubleBackToExit': _doubleBackToExit,
    'detailTitleStyle': _detailTitleStyle.name,
    'posterSize': _posterSize.name,
    'listDensity': _listDensity.name,
    'imageQuality': _imageQuality.name,
    'imageCacheLimit': _imageCacheLimit.name,
    'imageCacheExpiry': _imageCacheExpiry.name,
    'mediaDataCacheEnabled': _mediaDataCacheEnabled,
    'mediaDataCacheExpiry': _mediaDataCacheExpiry.name,
    'showDetailArtwork': _showDetailArtwork,
    'searchHistoryEnabled': _searchHistoryEnabled,
    'aggregateMaxRows': _aggregateMaxRows,
    'showSearchTechnicalTags': _showSearchTechnicalTags,
    'offlineDownloadNetworkPolicy': _offlineDownloadNetworkPolicy.name,
    'offlineDownloadStorageReserve': _offlineDownloadStorageReserve.name,
    'playerEngine': _playerEngine.name,
    'playbackVersionPreference': _playbackVersionPreference.name,
    'livePlaybackPreference': _livePlaybackPreference.name,
    'autoPlayNext': _autoPlayNext,
    'downloadNextEpisode': _downloadNextEpisode,
    'rememberVideoSource': _rememberVideoSource,
    'rememberVideoQuality': _rememberVideoQuality,
    'rememberAudioTrack': _rememberAudioTrack,
    'rememberSubtitleTrack': _rememberSubtitleTrack,
    'calendarPastDays': _calendarPastDays,
    'calendarFutureDays': _calendarFutureDays,
    'calendarHiddenShows': _calendarHiddenShows.map(
      (id, name) => MapEntry('$id', name),
    ),
    'calendarHideWatched': _calendarHideWatched,
    'calendarBangumiEnabled': _calendarBangumiEnabled,
    'calendarPublicTraktUsername': _calendarPublicTraktUsername,
    'calendarServerSources': _calendarServerSources
        .map((source) => source.name)
        .toList(),
    'syncCalendarSource': _syncCalendarSource,
    'syncContinueSource': _syncContinueSource,
    'syncFavoritesSource': _syncFavoritesSource,
    'syncDetailHistorySource': _syncDetailHistorySource,
    'backgroundPlaybackBehavior': _backgroundPlaybackBehavior.name,
    'autoPictureInPicture': _autoPictureInPicture,
    'mediaSessionEnabled': _mediaSessionEnabled,
    'startupSpeedProfile': _startupSpeedProfile.name,
    'detailPrewarmEnabled': _detailPrewarmEnabled,
    'detailHeadPrefetchEnabled': _detailHeadPrefetchEnabled,
    'nextPreloadWifiOnly': _nextPreloadWifiOnly,
    'mpvPreloadNextEpisode': _mpvPreloadNextEpisode,
    'mpvStreamingCacheSize': _mpvStreamingCacheSize.name,
    'exoPreloadNextEpisode': _exoPreloadNextEpisode,
    'exoStreamingCacheSize': _exoStreamingCacheSize.name,
    'exoClearCacheAfterPlayback': _exoClearCacheAfterPlayback,
    'introSkipPolicy': _introSkipPolicy.name,
    'outroSkipPolicy': _outroSkipPolicy.name,
    'defaultSpeed': _defaultSpeed,
    'longPressSpeedEnabled': _longPressSpeedEnabled,
    'longPressSpeed': _longPressSpeed,
    'defaultResizeMode': _defaultResizeMode,
    'seekStepSeconds': _seekStepSeconds,
    'seekMode': _seekMode.name,
    'controlOverlayDurationSeconds': _controlOverlayDurationSeconds,
    'playerUiPreferences': _playerUiPreferences.toJson(),
    'anime4kMode': _anime4kMode.name,
    'mpvGpuNextEnabled': _mpvGpuNextEnabled,
    'mpvFastDecodeEnabled': _mpvFastDecodeEnabled,
    'mpvDolbyVisionFixEnabled': mpvDolbyVisionFixEnabled,
    'mpvDolbyVisionMode': _mpvDolbyVisionMode.name,
    'mpvReconnectEnabled': _mpvReconnectEnabled,
    'mpvStretchImageSubtitlesEnabled': _mpvStretchImageSubtitlesEnabled,
    'audioLanguage': _audioLanguage.name,
    'subtitleLanguage': _subtitleLanguage.name,
    'subtitleChineseConversion': _subtitleChineseConversion.name,
    'subtitleScale': _subtitleScale,
    'secondarySubtitleScale': _secondarySubtitleScale,
    'secondarySubtitleLanguage': _secondarySubtitleLanguage.name,
    'secondarySubtitlePosition': _secondarySubtitlePosition,
    'primaryAssOverride': _primaryAssOverride.name,
    'secondaryAssOverride': _secondaryAssOverride.name,
    'subtitleBottomPadding': _subtitleBottomPadding,
    'subtitleTopPadding': _subtitleTopPadding,
    'subtitleBackgroundColor': _subtitleBackgroundColor,
    'subtitleBackgroundOpacity': _subtitleBackgroundOpacity,
    'subtitleDelayMilliseconds': _subtitleDelayMilliseconds,
    'subtitleColor': _subtitleColor,
    'subtitleOpacity': _subtitleOpacity,
    'subtitleOutlineSize': _subtitleOutlineSize,
    'subtitleShadowOffset': _subtitleShadowOffset,
    'wifiMaxBitrateMbps': _wifiMaxBitrateMbps,
    'mobileMaxBitrateMbps': _mobileMaxBitrateMbps,
    'bufferPreset': _bufferPreset.name,
    'mpvBufferPreset': _mpvBufferPreset.name,
    'exoBufferPreset': _exoBufferPreset.name,
    'exoStartupBufferSeconds': _exoStartupBufferSeconds,
    'exoHlsPrefetchEnabled': _exoHlsPrefetchEnabled,
    'defaultOrientation': _defaultOrientation.name,
    'centerDoubleTapEnabled': _centerDoubleTapEnabled,
    'sideDoubleTapSeekEnabled': _sideDoubleTapSeekEnabled,
    'horizontalSeekGestureEnabled': _horizontalSeekGestureEnabled,
    'brightnessGestureEnabled': _brightnessGestureEnabled,
    'volumeGestureEnabled': _volumeGestureEnabled,
    'serverListSort': _serverListSort.name,
    'serverListLayout': _serverListLayout.name,
    'showServerUserNames': _showServerUserNames,
    'showServerLastOpened': _showServerLastOpened,
    'showPrivateServers': _showPrivateServers,
    'showServerStatistics': _showServerStatistics,
    'showResourceSearch': _showResourceSearch,
    'hideResourceFolderFilter': _hideResourceFolderFilter,
    'serverFolders': Map<String, String>.of(_serverFolders),
    'checkForUpdatesOnStartup': _checkForUpdatesOnStartup,
    'ignoreInvalidCertificates': _ignoreInvalidCertificates,
    'danmakuEnabled': _danmakuEnabled,
    'danmakuFontSize': _danmakuFontSize,
    'danmakuArea': _danmakuArea,
    'danmakuVerticalPosition': _danmakuVerticalPosition,
    'danmakuDuration': _danmakuDuration,
    'danmakuShowTop': _danmakuShowTop,
    'danmakuShowBottom': _danmakuShowBottom,
    'danmakuShowScroll': _danmakuShowScroll,
    'danmakuMaxRows': _danmakuMaxRows,
    'danmakuScrollMaxRows': _danmakuScrollMaxRows,
    'danmakuTopMaxRows': _danmakuTopMaxRows,
    'danmakuBottomMaxRows': _danmakuBottomMaxRows,
    'danmakuHeatmapEnabled': _danmakuHeatmapEnabled,
    'danmakuConvertToSimplified': _danmakuConvertToSimplified,
    'danmakuMatchPolicy': _danmakuMatchPolicy.name,
    'danmuApiEndpoints': _danmuApiEndpoints
        .map((endpoint) => endpoint.toJson())
        .toList(),
    'decoderPreference': _decoderPreference.name,
    'mpvDecoderPreference': _mpvDecoderPreference.name,
    'exoVideoDecoderPreference': _exoVideoDecoderPreference.name,
    'exoAudioDecoderPreference': _exoAudioDecoderPreference.name,
    'exoAssRenderMode': _exoAssRenderMode.name,
    'exoAssMaxRenderPixels': _exoAssMaxRenderPixels,
    'exoLibassEnabled': _exoLibassEnabled,
    'bufferTimeLimit': _bufferTimeLimit.name,
    'bufferByteLimit': _bufferByteLimit.name,
    'mpvBufferTimeLimit': _mpvBufferTimeLimit.name,
    'mpvBufferByteLimit': _mpvBufferByteLimit.name,
    'exoBufferTimeLimit': _exoBufferTimeLimit.name,
    'exoBufferByteLimit': _exoBufferByteLimit.name,
    'audioOutputMode': _audioOutputMode.name,
    'musicReplayGainMode': _musicReplayGainMode.name,
    'musicSoundPreferences': _musicSoundPreferences.toJson(),
    'musicCacheEnabled': _musicCacheEnabled,
    'musicCacheSize': _musicCacheSize.name,
    'danmakuOpacity': _danmakuOpacity,
    'danmakuBold': _danmakuBold,
    'danmakuStrokeWidth': _danmakuStrokeWidth,
    'danmakuShadow': _danmakuShadow,
    'danmakuOnBlackBars': _danmakuOnBlackBars,
    'danmakuLineHeight': _danmakuLineHeight,
    'danmakuAvoidOverlap': _danmakuAvoidOverlap,
    'danmakuMergeDuplicates': _danmakuMergeDuplicates,
    'danmakuFilterRules': _danmakuFilterRules
        .map((rule) => rule.toJson())
        .toList(),
    'danmakuTimeOffsetMilliseconds': _danmakuTimeOffsetMilliseconds,
    'mediaDisplayPreferences': _mediaDisplayPreferences.entries
        .map(
          (entry) => entry.value.toJson(
            serverId: AppPreferences._keyServerId(entry.key),
            mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
          ),
        )
        .toList(),
    'danmakuMatchMemories': _danmakuMatchMemories.entries
        .map(
          (entry) => entry.value.toJson(
            serverId: AppPreferences._keyServerId(entry.key),
            mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
          ),
        )
        .toList(),
    'danmakuSeasonOffsets': _danmakuSeasonOffsets
        .map((rule) => rule.toJson())
        .toList(),
    'playbackSelectionPreferences': _playbackSelectionPreferences.entries
        .map(
          (entry) => AppPreferences._playbackSelectionBackupEntry(
            entry.key,
            entry.value,
          ),
        )
        .toList(),
  };

  Map<String, Object?> toSyncJson() {
    final backup = toBackupJson();
    return <String, Object?>{
      for (final key in AppPreferences.syncPreferenceKeys) key: backup[key],
    };
  }

  Future<void> restoreBackupJson(Map<String, dynamic> value) =>
      _serializeRestoreOperation(() => _restoreBackupJsonImpl(value));

  Future<void> restoreSelectedBackupJson(Map<String, dynamic> selected) =>
      _serializeRestoreOperation(
        () => _restoreBackupJsonImpl({...toBackupJson(), ...selected}),
      );

  // 旧快照缺少服务 ID 或带有已失效的兼容开关。仅规范化这些已知字段。
  Map<String, dynamic> upgradeSyncState(Map<String, dynamic> state) {
    final next = {...state};
    if (state['aiServices'] case final Map ai) {
      next['aiServices'] = {
        ...ai,
        'profiles': [
          for (final row in ai['profiles']) _AiProfile.decode(row).toJson(),
        ],
      };
    }
    final raw = state['playerUiPreferences'];
    final ui = PlayerUiPreferences.fromJson(raw);
    if (raw is Map && ui != null) {
      next['playerUiPreferences'] = {
        ...raw,
        'autoEngine': ui.autoEngine,
        'showSeekButtons': ui.showSeekButtons,
        'leftLongPressSlowEnabled': ui.leftLongPressSlowEnabled,
      };
      if (raw.containsKey('longPressFastSpeed')) {
        next['longPressSpeed'] = ui.longPressFastSpeed;
      }
    }
    return next;
  }

  Future<bool> restoreSyncJson(
    Map<String, dynamic> value, {
    Map<String, dynamic>? ifUnchangedFrom,
  }) {
    return _serializeRestoreOperation(() async {
      await catalogs?.refresh();
      validateSyncJson(value);
      if (ifUnchangedFrom != null &&
          canonicalJson(toSyncJson()) != canonicalJson(ifUnchangedFrom)) {
        return false;
      }
      final merged = <String, dynamic>{...toBackupJson(), ...value};
      try {
        await _restoreBackupJsonImpl(merged);
      } on CatalogChangedDuringSync {
        return false;
      }
      return true;
    });
  }

  /// Checks a backup payload without changing preferences or persistent state.
  void validateBackupJson(Map<String, dynamic> value) {
    _validateBackupJson(value);
  }

  /// Validates only the reviewed cross-device projection. Server-scoped
  /// preferences, endpoint credentials, paths, sessions and caches never enter
  /// this map and are preserved when it is restored.
  void validateSyncJson(Map<String, dynamic> value) {
    if (!value.keys.toSet().containsAll(AppPreferences._legacySyncKeys) ||
        !value.keys.every(AppPreferences.syncPreferenceKeys.contains)) {
      _invalidBackupValue('syncPreferences');
    }
    _validateBackupJson(<String, dynamic>{...toBackupJson(), ...value});
  }

  /// Validates the versioned, preference-only local transfer envelope.
  ///
  /// Local clipboard transfer has an explicit version and rejects unexpected
  /// preference keys instead of silently carrying data that this client did
  /// not review.
  void validateLocalConfigurationJson(
    Map<String, dynamic> value, {
    required int version,
  }) {
    if (version != AppPreferences._localConfigurationVersion) {
      _invalidBackupValue('preferences');
    }
    _validateBackupJson(value);
  }

  String _danmakuCacheState() => jsonEncode([
    for (final entry in _danmakuMatchMemories.entries)
      [
        entry.key,
        entry.value.toJson(
          serverId: AppPreferences._keyServerId(entry.key),
          mediaId: entry.key.substring(entry.key.indexOf('\u0000') + 1),
        ),
      ],
    for (final rule in _danmakuSeasonOffsets) rule.toJson(),
  ]);

  Future<void> _restoreBackupJsonImpl(Map<String, dynamic> value) async {
    validateBackupJson(value);
    await _restorePortable(value);
    final previousDanmakuCacheState = _danmakuCacheState();
    final theme = value['themeMode'] as String?;
    final materialDynamicColorEnabled =
        value['materialDynamicColorEnabled'] as bool?;
    final miuixPaletteStyle = value['miuixPaletteStyle'] as String?;
    final colorSpec = value['colorSpec'] as String?;
    final appLocale = value['appLocale'] as String?;
    final navigationMode = value['navigationMode'] as String?;
    final bottomNavigationStyle = value['bottomNavigationStyle'] as String?;
    final autoHideBottomNavigation = value['autoHideBottomNavigation'] as bool?;
    final autoOpenLastLibraryOnStartup =
        value['autoOpenLastLibraryOnStartup'] as bool?;
    final motionPreference = value['motionPreference'] as String?;
    final pageTransition = value['pageTransition'] as String?;
    final engine = value['playerEngine'] as String?;
    _themeMode = _themeModeFor(theme) ?? _themeMode;
    _materialDynamicColorEnabled =
        materialDynamicColorEnabled ?? _materialDynamicColorEnabled;
    _paletteStyle = _paletteStyleFor(miuixPaletteStyle) ?? _paletteStyle;
    _colorSpec = _colorSpecFor(colorSpec) ?? _colorSpec;
    _appLocalePreference = _appLocaleFor(appLocale) ?? _appLocalePreference;
    final hasAccentColors = value.containsKey('accentColors');
    final hasAccentColor = value.containsKey('accentColor');
    final backupAccentColors = hasAccentColors
        ? AppPreferences._accentColorsFromBackup(value['accentColors'])!
        : null;
    final backupAccentColor = hasAccentColor
        ? value['accentColor'] as int?
        : null;
    if (backupAccentColors != null) {
      _accentColors = AppPreferences._upgradePalette(
        backupAccentColors,
        hasAccentColor ? backupAccentColor : _accentColor,
      );
    }
    if (hasAccentColor) {
      _accentColor = backupAccentColor;
      if (backupAccentColor != null &&
          !_accentColors.contains(backupAccentColor)) {
        _accentColors = [..._accentColors, backupAccentColor];
      }
    }
    _navigationMode = _navigationModeFor(navigationMode) ?? _navigationMode;
    _bottomNavigationStyle =
        _bottomNavigationStyleFor(bottomNavigationStyle) ??
        _bottomNavigationStyle;
    _autoHideBottomNavigation =
        autoHideBottomNavigation ?? _autoHideBottomNavigation;
    _showFeaturedCarousel =
        value['showFeaturedCarousel'] as bool? ?? _showFeaturedCarousel;
    _carouselExclusionRules =
        value['carouselExclusionRules'] as String? ?? _carouselExclusionRules;
    _showPosterRatings =
        value['showPosterRatings'] as bool? ?? _showPosterRatings;
    _showSeriesEpisodeCounts =
        value['showSeriesEpisodeCounts'] as bool? ?? _showSeriesEpisodeCounts;
    _autoOpenLastLibraryOnStartup =
        autoOpenLastLibraryOnStartup ?? _autoOpenLastLibraryOnStartup;
    _cupertinoLandscapeMenuBottom =
        value['cupertinoLandscapeMenuBottom'] as bool? ??
        _cupertinoLandscapeMenuBottom;
    if (value.containsKey('cupertinoGlassStyle')) {
      _cupertinoGlassStyle =
          AppPreferences._enumFor(
            value['cupertinoGlassStyle'] as String?,
            CupertinoGlassStyle.values,
          ) ??
          _cupertinoGlassStyle;
      _hasCupertinoGlassStylePreference = true;
    }
    _cupertinoGlassIntensity =
        AppPreferences._enumFor(
          value['cupertinoGlassIntensity'] as String?,
          CupertinoGlassIntensity.values,
        ) ??
        _cupertinoGlassIntensity;
    _cupertinoDetailTransition =
        AppPreferences._enumFor(
          value['cupertinoDetailTransition'] as String?,
          CupertinoDetailTransition.values,
        ) ??
        _cupertinoDetailTransition;
    _cupertinoBottomBarBehavior =
        AppPreferences._enumFor(
          value['cupertinoBottomBarBehavior'] as String?,
          CupertinoBottomBarBehavior.values,
        ) ??
        _cupertinoBottomBarBehavior;
    _cupertinoBackgroundStyle =
        AppPreferences._enumFor(
          value['cupertinoBackgroundStyle'] as String?,
          CupertinoBackgroundStyle.values,
        ) ??
        _cupertinoBackgroundStyle;
    _cupertinoHomePages =
        CupertinoHomePageConfiguration.listFromJson(
          value['cupertinoHomePages'],
        ) ??
        _cupertinoHomePages;
    _cupertinoSourceHomePages =
        CupertinoHomePageConfiguration.sourceMapFromJson(
          value['cupertinoSourceHomePages'],
        ) ??
        _cupertinoSourceHomePages;
    if (value.containsKey('cupertinoHomePageSelection')) {
      _cupertinoHomePageSelection = CupertinoHomePageSelection.fromJson(
        value['cupertinoHomePageSelection'],
      );
    }
    _motionPreference =
        _motionPreferenceFor(motionPreference) ?? _motionPreference;
    _pageTransition = _pageTransitionFor(pageTransition) ?? _pageTransition;
    _amoledDarkMode = value['amoledDarkMode'] as bool? ?? _amoledDarkMode;
    _playerFollowAccent =
        value['playerFollowAccent'] as bool? ?? _playerFollowAccent;
    _themeColorStyle =
        AppPreferences._enumFor(
          value['themeColorStyle'] as String?,
          CoveColorStyle.values,
        ) ??
        _themeColorStyle;
    _fontScale = _fontScaleFor(value['fontScale'] as String?) ?? _fontScale;
    _rememberLibraryTab =
        value['rememberLibraryTab'] as bool? ?? _rememberLibraryTab;
    _rememberLibraryPosition =
        value['rememberLibraryPosition'] as bool? ?? _rememberLibraryPosition;
    _episodeStillBackground =
        value['episodeStillBackground'] as bool? ?? _episodeStillBackground;
    _doubleBackToExit = value['doubleBackToExit'] as bool? ?? _doubleBackToExit;
    _detailTitleStyle =
        AppPreferences._enumFor(
          value['detailTitleStyle'] as String?,
          DetailTitleStyle.values,
        ) ??
        _detailTitleStyle;
    _posterSize = _posterSizeFor(value['posterSize'] as String?) ?? _posterSize;
    _listDensity =
        _listDensityFor(value['listDensity'] as String?) ?? _listDensity;
    _imageQuality =
        _imageQualityFor(value['imageQuality'] as String?) ?? _imageQuality;
    _imageCacheLimit =
        _imageCacheLimitFor(value['imageCacheLimit'] as String?) ??
        _imageCacheLimit;
    _imageCacheExpiry =
        _cacheExpiryFor(value['imageCacheExpiry'] as String?) ??
        _imageCacheExpiry;
    _mediaDataCacheEnabled =
        value['mediaDataCacheEnabled'] as bool? ?? _mediaDataCacheEnabled;
    _mediaDataCacheExpiry =
        _cacheExpiryFor(value['mediaDataCacheExpiry'] as String?) ??
        _mediaDataCacheExpiry;
    _showDetailArtwork =
        value['showDetailArtwork'] as bool? ?? _showDetailArtwork;
    _searchHistoryEnabled =
        value['searchHistoryEnabled'] as bool? ?? _searchHistoryEnabled;
    final aggregateMaxRows = value['aggregateMaxRows'] as int?;
    _aggregateMaxRows =
        AppPreferences._aggregateMaxRowsValues.contains(aggregateMaxRows)
        ? aggregateMaxRows!
        : _aggregateMaxRows;
    _showSearchTechnicalTags =
        value['showSearchTechnicalTags'] as bool? ?? _showSearchTechnicalTags;
    _offlineDownloadNetworkPolicy =
        _offlineDownloadNetworkPolicyFor(
          value['offlineDownloadNetworkPolicy'] as String?,
        ) ??
        _offlineDownloadNetworkPolicy;
    _offlineDownloadStorageReserve =
        _offlineDownloadStorageReserveFor(
          value['offlineDownloadStorageReserve'] as String?,
        ) ??
        _offlineDownloadStorageReserve;
    _playerEngine = _engineFor(engine) ?? _playerEngine;
    _downloadNextEpisode =
        value['downloadNextEpisode'] as bool? ?? _downloadNextEpisode;
    _playbackVersionPreference = _playbackVersionPreferenceFor(
      value['playbackVersionPreference'] as String?,
    );
    _livePlaybackPreference = AppPreferences._livePlaybackPreferenceFor(
      value['livePlaybackPreference'] as String?,
    );
    _autoPlayNext = value['autoPlayNext'] as bool? ?? _autoPlayNext;
    _rememberVideoSource =
        value['rememberVideoSource'] as bool? ?? _rememberVideoSource;
    _rememberVideoQuality = value['rememberVideoQuality'] as bool? ?? false;
    _rememberAudioTrack =
        value['rememberAudioTrack'] as bool? ?? _rememberAudioTrack;
    _rememberSubtitleTrack =
        value['rememberSubtitleTrack'] as bool? ?? _rememberSubtitleTrack;
    _calendarPastDays = value['calendarPastDays'] as int? ?? _calendarPastDays;
    _calendarFutureDays =
        value['calendarFutureDays'] as int? ?? _calendarFutureDays;
    final hiddenShows = value['calendarHiddenShows'];
    if (hiddenShows is Map) {
      _calendarHiddenShows = {
        for (final entry in hiddenShows.entries)
          int.parse(entry.key as String): entry.value as String,
      };
    }
    _calendarHideWatched =
        value['calendarHideWatched'] as bool? ?? _calendarHideWatched;
    _calendarBangumiEnabled =
        value['calendarBangumiEnabled'] as bool? ?? _calendarBangumiEnabled;
    _calendarPublicTraktUsername =
        value['calendarPublicTraktUsername'] as String? ??
        _calendarPublicTraktUsername;
    final serverSources = value['calendarServerSources'];
    if (serverSources is List) {
      _calendarServerSources = Set.unmodifiable(
        serverSources.cast<String>().map(CalendarServerSource.values.byName),
      );
    }
    const syncSources = {'mediaServer', 'trakt', 'ducklog'};
    final syncCalendarSource = value['syncCalendarSource'];
    if (syncCalendarSource is String &&
        syncSources.contains(syncCalendarSource)) {
      _syncCalendarSource = syncCalendarSource;
    }
    final syncContinueSource = value['syncContinueSource'];
    if (syncContinueSource is String &&
        syncSources.contains(syncContinueSource)) {
      _syncContinueSource = syncContinueSource;
    }
    final syncFavoritesSource = value['syncFavoritesSource'];
    if (syncFavoritesSource is String &&
        syncSources.contains(syncFavoritesSource)) {
      _syncFavoritesSource = syncFavoritesSource;
    }
    final syncDetailHistorySource = value['syncDetailHistorySource'];
    if (syncDetailHistorySource is String &&
        syncSources.contains(syncDetailHistorySource)) {
      _syncDetailHistorySource = syncDetailHistorySource;
    }
    _backgroundPlaybackBehavior =
        _backgroundPlaybackBehaviorFor(
          value['backgroundPlaybackBehavior'] as String?,
        ) ??
        _backgroundPlaybackBehavior;
    _autoPictureInPicture =
        value['autoPictureInPicture'] as bool? ?? _autoPictureInPicture;
    _mediaSessionEnabled =
        value['mediaSessionEnabled'] as bool? ?? _mediaSessionEnabled;
    _startupSpeedProfile =
        StartupSpeedProfile.values
            .where((v) => v.name == value['startupSpeedProfile'])
            .firstOrNull ??
        _startupSpeedProfile;
    _detailPrewarmEnabled =
        value['detailPrewarmEnabled'] as bool? ?? _detailPrewarmEnabled;
    _detailHeadPrefetchEnabled =
        value['detailHeadPrefetchEnabled'] as bool? ??
        _detailHeadPrefetchEnabled;
    _nextPreloadWifiOnly =
        value['nextPreloadWifiOnly'] as bool? ?? _nextPreloadWifiOnly;
    _mpvPreloadNextEpisode =
        value['mpvPreloadNextEpisode'] as bool? ?? _mpvPreloadNextEpisode;
    _mpvStreamingCacheSize =
        _streamingCacheSizeFor(value['mpvStreamingCacheSize'] as String?) ??
        _mpvStreamingCacheSize;
    _exoPreloadNextEpisode =
        value['exoPreloadNextEpisode'] as bool? ?? _exoPreloadNextEpisode;
    _exoStreamingCacheSize =
        _streamingCacheSizeFor(value['exoStreamingCacheSize'] as String?) ??
        _exoStreamingCacheSize;
    _exoClearCacheAfterPlayback =
        value['exoClearCacheAfterPlayback'] as bool? ??
        _exoClearCacheAfterPlayback;
    _introSkipPolicy =
        _segmentSkipPolicyFor(value['introSkipPolicy'] as String?) ??
        SegmentSkipPolicy.off;
    _outroSkipPolicy =
        _segmentSkipPolicyFor(value['outroSkipPolicy'] as String?) ??
        SegmentSkipPolicy.off;
    final defaultSpeed = value['defaultSpeed'];
    if (defaultSpeed is num) {
      _defaultSpeed = _defaultSpeedFor(defaultSpeed.toDouble());
    }
    _longPressSpeedEnabled =
        value['longPressSpeedEnabled'] as bool? ?? _longPressSpeedEnabled;
    final legacySpeed = (value['longPressSpeed'] as num?)?.toDouble();
    _defaultResizeMode =
        value['defaultResizeMode'] as String? ?? _defaultResizeMode;
    _seekStepSeconds = value['seekStepSeconds'] as int? ?? _seekStepSeconds;
    _seekMode = _seekModeFor(value['seekMode'] as String?) ?? SeekMode.precise;
    _anime4kMode =
        _anime4kModeFor(value['anime4kMode'] as String?) ?? _anime4kMode;
    _mpvGpuNextEnabled =
        value['mpvGpuNextEnabled'] as bool? ?? _mpvGpuNextEnabled;
    _mpvFastDecodeEnabled =
        value['mpvFastDecodeEnabled'] as bool? ?? _mpvFastDecodeEnabled;
    _mpvDolbyVisionMode = MpvDolbyVisionMode.parse(
      (value['mpvDolbyVisionMode'] ??
              value['mpvDolbyVisionFixEnabled'] ??
              _mpvDolbyVisionMode.name)
          .toString(),
    );
    _mpvReconnectEnabled =
        value['mpvReconnectEnabled'] as bool? ?? _mpvReconnectEnabled;
    _mpvStretchImageSubtitlesEnabled =
        value['mpvStretchImageSubtitlesEnabled'] as bool? ??
        _mpvStretchImageSubtitlesEnabled;
    _audioLanguage =
        _trackLanguageFor(value['audioLanguage'] as String?) ?? _audioLanguage;
    _subtitleLanguage =
        _trackLanguageFor(value['subtitleLanguage'] as String?) ??
        _subtitleLanguage;
    _subtitleChineseConversion =
        SubtitleChineseConversionPreference.values
            .where((entry) => entry.name == value['subtitleChineseConversion'])
            .firstOrNull ??
        SubtitleChineseConversionPreference.off;
    _savedSubtitleChineseConversion = _subtitleChineseConversion;
    final subtitleScale = (value['subtitleScale'] as num?)?.toDouble();
    if (AppPreferences._isSubtitleScale(subtitleScale)) {
      _subtitleScale = subtitleScale!;
    }
    final secondarySubtitleScale = (value['secondarySubtitleScale'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleScale(secondarySubtitleScale)) {
      _secondarySubtitleScale = secondarySubtitleScale!;
    }
    _secondarySubtitleLanguage =
        _trackLanguageFor(value['secondarySubtitleLanguage'] as String?) ??
        TrackLanguagePreference.system;
    _secondarySubtitlePosition =
        value['secondarySubtitlePosition'] as int? ?? 0;
    _primaryAssOverride =
        SubtitleAssOverride.values
            .where((entry) => entry.name == value['primaryAssOverride'])
            .firstOrNull ??
        SubtitleAssOverride.no;
    _secondaryAssOverride =
        SubtitleAssOverride.values
            .where((entry) => entry.name == value['secondaryAssOverride'])
            .firstOrNull ??
        SubtitleAssOverride.strip;
    final subtitleBottomPadding = (value['subtitleBottomPadding'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleBottomPadding(subtitleBottomPadding)) {
      _subtitleBottomPadding = subtitleBottomPadding!;
    }
    final topPadding = (value['subtitleTopPadding'] as num?)?.toDouble();
    if (topPadding != null && topPadding >= 0 && topPadding <= .3) {
      _subtitleTopPadding = topPadding;
    }
    final backgroundColor = value['subtitleBackgroundColor'];
    if (backgroundColor is int &&
        AppPreferences._isSubtitleColor(backgroundColor)) {
      _subtitleBackgroundColor = backgroundColor;
    }
    final backgroundOpacity = (value['subtitleBackgroundOpacity'] as num?)
        ?.toDouble();
    if (backgroundOpacity != null &&
        backgroundOpacity >= 0 &&
        backgroundOpacity <= 1) {
      _subtitleBackgroundOpacity = backgroundOpacity;
    }
    final subtitleDelay = value['subtitleDelayMilliseconds'];
    if (subtitleDelay is int &&
        AppPreferences._isSubtitleDelay(subtitleDelay)) {
      _subtitleDelayMilliseconds = subtitleDelay;
    }
    final subtitleColor = value['subtitleColor'];
    if (subtitleColor is int &&
        AppPreferences._isSubtitleColor(subtitleColor)) {
      _subtitleColor = subtitleColor;
    }
    final subtitleOpacity = (value['subtitleOpacity'] as num?)?.toDouble();
    if (AppPreferences._isSubtitleOpacity(subtitleOpacity)) {
      _subtitleOpacity = subtitleOpacity!;
    }
    final subtitleOutlineSize = (value['subtitleOutlineSize'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleOutlineSize(subtitleOutlineSize)) {
      _subtitleOutlineSize = subtitleOutlineSize!;
    }
    final subtitleShadowOffset = (value['subtitleShadowOffset'] as num?)
        ?.toDouble();
    if (AppPreferences._isSubtitleShadowOffset(subtitleShadowOffset)) {
      _subtitleShadowOffset = subtitleShadowOffset!;
    }
    final wifiMaxBitrateMbps = value['wifiMaxBitrateMbps'];
    if (wifiMaxBitrateMbps is int &&
        AppPreferences._maxBitrateMbpsValues.contains(wifiMaxBitrateMbps)) {
      _wifiMaxBitrateMbps = wifiMaxBitrateMbps;
    }
    final mobileMaxBitrateMbps = value['mobileMaxBitrateMbps'];
    if (mobileMaxBitrateMbps is int &&
        AppPreferences._maxBitrateMbpsValues.contains(mobileMaxBitrateMbps)) {
      _mobileMaxBitrateMbps = mobileMaxBitrateMbps;
    }
    final controlOverlayDurationSeconds =
        value['controlOverlayDurationSeconds'];
    _controlOverlayDurationSeconds =
        controlOverlayDurationSeconds is int &&
            AppPreferences._controlOverlayDurationSecondsValues.contains(
              controlOverlayDurationSeconds,
            )
        ? controlOverlayDurationSeconds
        : 4;
    _playerUiPreferences =
        PlayerUiPreferences.fromJson(switch (value['playerUiPreferences']) {
          final Map ui => {
            ...ui,
            if (!ui.containsKey('longPressFastSpeed') &&
                !ui.containsKey('longPressSpeed'))
              'longPressFastSpeed': legacySpeed ?? _longPressSpeed,
          },
          _ => null,
        }) ??
        _playerUiPreferences.copyWith(longPressFastSpeed: legacySpeed);
    _bufferPreset =
        _bufferPresetFor(value['bufferPreset'] as String?) ?? _bufferPreset;
    _mpvBufferPreset =
        _bufferPresetFor(value['mpvBufferPreset'] as String?) ?? _bufferPreset;
    _exoBufferPreset =
        _bufferPresetFor(value['exoBufferPreset'] as String?) ?? _bufferPreset;
    final exoStartupBufferSeconds = value['exoStartupBufferSeconds'] as int?;
    _exoStartupBufferSeconds =
        AppPreferences._exoStartupBufferSecondsValues.contains(
          exoStartupBufferSeconds,
        )
        ? exoStartupBufferSeconds!
        : 0;
    _exoHlsPrefetchEnabled = value['exoHlsPrefetchEnabled'] as bool? ?? false;
    _defaultOrientation =
        _playerDefaultOrientationFor(value['defaultOrientation'] as String?) ??
        PlayerDefaultOrientation.sensorLandscape;
    _centerDoubleTapEnabled =
        value['centerDoubleTapEnabled'] as bool? ?? _centerDoubleTapEnabled;
    _sideDoubleTapSeekEnabled =
        value['sideDoubleTapSeekEnabled'] as bool? ?? _sideDoubleTapSeekEnabled;
    _horizontalSeekGestureEnabled =
        value['horizontalSeekGestureEnabled'] as bool? ??
        _horizontalSeekGestureEnabled;
    _brightnessGestureEnabled =
        value['brightnessGestureEnabled'] as bool? ?? _brightnessGestureEnabled;
    _volumeGestureEnabled =
        value['volumeGestureEnabled'] as bool? ?? _volumeGestureEnabled;
    _serverListSort =
        _serverListSortFor(value['serverListSort'] as String?) ??
        _serverListSort;
    _serverListLayout =
        _serverListLayoutFor(value['serverListLayout'] as String?) ??
        _serverListLayout;
    _showServerUserNames =
        value['showServerUserNames'] as bool? ?? _showServerUserNames;
    _showServerLastOpened =
        value['showServerLastOpened'] as bool? ?? _showServerLastOpened;
    _showPrivateServers =
        value['showPrivateServers'] as bool? ?? _showPrivateServers;
    _showServerStatistics =
        value['showServerStatistics'] as bool? ?? _showServerStatistics;
    _showResourceSearch =
        value['showResourceSearch'] as bool? ?? _showResourceSearch;
    _hideResourceFolderFilter =
        value['hideResourceFolderFilter'] as bool? ?? _hideResourceFolderFilter;
    final serverFolders = _serverFoldersFromBackup(value['serverFolders']);
    if (serverFolders != null) _serverFolders = serverFolders;
    _checkForUpdatesOnStartup =
        value['checkForUpdatesOnStartup'] as bool? ?? _checkForUpdatesOnStartup;
    _ignoreInvalidCertificates =
        value['ignoreInvalidCertificates'] as bool? ??
        _ignoreInvalidCertificates;
    _danmakuEnabled = value['danmakuEnabled'] as bool? ?? _danmakuEnabled;
    final danmakuFontSize = (value['danmakuFontSize'] as num?)?.toDouble();
    if (AppPreferences._validDanmakuFontSize(danmakuFontSize)) {
      _danmakuFontSize = danmakuFontSize!;
    }
    final danmakuArea = (value['danmakuArea'] as num?)?.toDouble();
    if (AppPreferences._danmakuAreaValues.contains(danmakuArea)) {
      _danmakuArea = danmakuArea!;
    }
    final verticalPosition = (value['danmakuVerticalPosition'] as num?)
        ?.toDouble();
    _danmakuVerticalPosition =
        verticalPosition != null &&
            verticalPosition.isFinite &&
            verticalPosition >= 0 &&
            verticalPosition <= .2
        ? verticalPosition
        : 0;
    final danmakuDuration = (value['danmakuDuration'] as num?)?.toDouble();
    if (AppPreferences._validDanmakuDuration(danmakuDuration)) {
      _danmakuDuration = danmakuDuration!;
    }
    _danmakuShowTop = value['danmakuShowTop'] as bool? ?? _danmakuShowTop;
    _danmakuShowBottom =
        value['danmakuShowBottom'] as bool? ?? _danmakuShowBottom;
    _danmakuShowScroll =
        value['danmakuShowScroll'] as bool? ?? _danmakuShowScroll;
    final danmakuMaxRows = value['danmakuMaxRows'] as int?;
    _danmakuMaxRows = AppPreferences._validDanmakuMaxRows(danmakuMaxRows)
        ? danmakuMaxRows!
        : 0;
    final danmakuScrollMaxRows = value['danmakuScrollMaxRows'] as int?;
    final danmakuTopMaxRows = value['danmakuTopMaxRows'] as int?;
    final danmakuBottomMaxRows = value['danmakuBottomMaxRows'] as int?;
    _danmakuScrollMaxRows =
        AppPreferences._validDanmakuMaxRows(danmakuScrollMaxRows)
        ? danmakuScrollMaxRows!
        : _danmakuMaxRows;
    _danmakuTopMaxRows = AppPreferences._validDanmakuMaxRows(danmakuTopMaxRows)
        ? danmakuTopMaxRows!
        : _danmakuMaxRows;
    _danmakuBottomMaxRows =
        AppPreferences._validDanmakuMaxRows(danmakuBottomMaxRows)
        ? danmakuBottomMaxRows!
        : _danmakuMaxRows;
    _danmakuHeatmapEnabled = value['danmakuHeatmapEnabled'] as bool? ?? false;
    _danmakuConvertToSimplified =
        value['danmakuConvertToSimplified'] as bool? ?? false;
    _danmakuMatchPolicy = AppPreferences._danmakuMatchPolicyFor(
      value['danmakuMatchPolicy'] as String?,
    );
    if (value.containsKey('danmuApiEndpoints')) {
      _danmuApiEndpoints = _danmuApiEndpointsFromBackup(
        value['danmuApiEndpoints'],
      )!;
    }
    _decoderPreference =
        _decoderPreferenceFor(value['decoderPreference'] as String?) ??
        DecoderPreference.automatic;
    _mpvDecoderPreference =
        _decoderPreferenceFor(value['mpvDecoderPreference'] as String?) ??
        _decoderPreference;
    _exoVideoDecoderPreference =
        _decoderPreferenceFor(value['exoVideoDecoderPreference'] as String?) ??
        _decoderPreference;
    _exoAudioDecoderPreference =
        _decoderPreferenceFor(value['exoAudioDecoderPreference'] as String?) ??
        _decoderPreference;
    _exoAssRenderMode = value['exoAssRenderMode'] == 'canvas' ? ExoAssRenderMode.canvas : ExoAssRenderMode.openGl;
    _exoAssMaxRenderPixels = value['exoAssMaxRenderPixels'] as int? ?? 0;
    _exoLibassEnabled = value['exoLibassEnabled'] as bool? ?? true;
    _bufferTimeLimit =
        _bufferTimeLimitFor(value['bufferTimeLimit'] as String?) ??
        BufferTimeLimit.seconds60;
    _bufferByteLimit =
        _bufferByteLimitFor(value['bufferByteLimit'] as String?) ??
        AppPreferences._defaultBufferLimit;
    _mpvBufferTimeLimit =
        _bufferTimeLimitFor(value['mpvBufferTimeLimit'] as String?) ??
        _bufferTimeLimit;
    _mpvBufferByteLimit =
        _bufferByteLimitFor(value['mpvBufferByteLimit'] as String?) ??
        _bufferByteLimit;
    _exoBufferTimeLimit =
        _bufferTimeLimitFor(value['exoBufferTimeLimit'] as String?) ??
        _bufferTimeLimit;
    _exoBufferByteLimit =
        _bufferByteLimitFor(value['exoBufferByteLimit'] as String?) ??
        _bufferByteLimit;
    _audioOutputMode =
        _audioOutputModeFor(value['audioOutputMode'] as String?) ??
        AudioOutputMode.automatic;
    _musicReplayGainMode =
        AppPreferences._enumFor(
          value['musicReplayGainMode'] as String?,
          MusicReplayGainMode.values,
        ) ??
        MusicReplayGainMode.off;
    _musicSoundPreferences =
        MusicSoundPreferences.fromJson(value['musicSoundPreferences']) ??
        const MusicSoundPreferences();
    _musicCacheEnabled = value['musicCacheEnabled'] as bool? ?? false;
    _musicCacheSize =
        AppPreferences._enumFor(
          value['musicCacheSize'] as String?,
          MusicCacheSize.values,
        ) ??
        MusicCacheSize.mb512;
    final danmakuOpacity = (value['danmakuOpacity'] as num?)?.toDouble();
    _danmakuOpacity = AppPreferences._validDanmakuOpacity(danmakuOpacity)
        ? danmakuOpacity!
        : .96;
    _danmakuBold = value['danmakuBold'] as bool? ?? false;
    final danmakuStrokeWidth = (value['danmakuStrokeWidth'] as num?)
        ?.toDouble();
    _danmakuStrokeWidth =
        AppPreferences._danmakuStrokeWidthValues.contains(danmakuStrokeWidth)
        ? danmakuStrokeWidth!
        : 1.5;
    final danmakuShadow = (value['danmakuShadow'] as num?)?.toDouble();
    _danmakuShadow = AppPreferences._danmakuShadowValues.contains(danmakuShadow)
        ? danmakuShadow!
        : 0;
    _danmakuOnBlackBars = value['danmakuOnBlackBars'] as bool? ?? true;
    final danmakuLineHeight = (value['danmakuLineHeight'] as num?)?.toDouble();
    _danmakuLineHeight =
        AppPreferences._validDanmakuLineHeight(danmakuLineHeight)
        ? danmakuLineHeight!
        : 1.6;
    _danmakuAvoidOverlap = value['danmakuAvoidOverlap'] as bool? ?? true;
    _danmakuMergeDuplicates = value['danmakuMergeDuplicates'] as bool? ?? false;
    _danmakuFilterRules = AppPreferences._danmakuFilterRulesFromBackup(
      value['danmakuFilterRules'],
    )!;
    _danmakuTimeOffsetMilliseconds = AppPreferences._validDanmakuTimeOffset(
      value['danmakuTimeOffsetMilliseconds'],
    );
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    _mediaDisplayPreferences = _mediaDisplayPreferencesFromBackup(
      value['mediaDisplayPreferences'],
    )!;
    if (value.containsKey('danmakuMatchMemories')) {
      _danmakuMatchMemories = _danmakuMatchMemoriesFromBackup(
        value['danmakuMatchMemories'],
      )!;
    }
    final restoredSeasonOffsets =
        _danmakuSeasonOffsetsFromBackup(value['danmakuSeasonOffsets']) ??
        const [];
    _danmakuSeasonOffsets = restoredSeasonOffsets;
    if (_danmakuCacheState() != previousDanmakuCacheState) {
      _advanceDanmakuSeasonCacheRevision();
    }
    _playbackSelectionPreferences =
        _playbackSelectionPreferencesFromBackup(
          value['playbackSelectionPreferences'],
        ) ??
        const {};
    await _persistBackup(value);
    _savedPlayerUiPreferences = _playerUiPreferences;
    _savedDanmakuValues.clear();
    notifyListeners();
  }
}
