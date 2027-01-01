part of 'app_preferences.dart';

extension AppPreferencesPlayback on AppPreferences {
  Future<void> setDownloadNextEpisode(bool value) async {
    if (_downloadNextEpisode == value) return;
    await _storage.write(
      key: AppPreferences._downloadNextEpisodeKey,
      value: value.toString(),
    );
    _downloadNextEpisode = value;
    notifyListeners();
  }

  Future<void> setOfflineDownloadNetworkPolicy(
    OfflineDownloadNetworkPolicy value,
  ) async {
    if (_offlineDownloadNetworkPolicy == value) return;
    _offlineDownloadNetworkPolicy = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._offlineDownloadNetworkPolicyKey,
      value: value.name,
    );
  }

  Future<void> setOfflineDownloadStorageReserve(
    OfflineDownloadStorageReserve value,
  ) async {
    if (_offlineDownloadStorageReserve == value) return;
    _offlineDownloadStorageReserve = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._offlineDownloadStorageReserveKey,
      value: value.name,
    );
  }

  Future<void> setPlayerEngine(PlayerEnginePreference value) async {
    if (_playerEngine == value) return;
    _playerEngine = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._playerEngineKey,
      value: value.name,
    );
  }

  Future<void> setPlaybackVersionPreference(
    PlaybackVersionPreference value,
  ) async {
    if (_playbackVersionPreference == value) return;
    _playbackVersionPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._playbackVersionPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setLivePlaybackPreference(LivePlaybackPreference value) async {
    if (_livePlaybackPreference == value) return;
    _livePlaybackPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._livePlaybackPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setAutoPlayNext(bool value) async {
    if (_autoPlayNext == value) return;
    _autoPlayNext = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._autoPlayNextKey,
      value: value.toString(),
    );
  }

  Future<void> setRememberVideoSource(bool value) async {
    if (_rememberVideoSource == value) return;
    _rememberVideoSource = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._rememberVideoSourceKey,
      value: '$value',
    );
  }

  Future<void> setRememberVideoQuality(bool value) async {
    if (_rememberVideoQuality == value) return;
    _rememberVideoQuality = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._rememberVideoQualityKey,
      value: '$value',
    );
  }

  Future<void> setRememberAudioTrack(bool value) async {
    if (_rememberAudioTrack == value) return;
    _rememberAudioTrack = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._rememberAudioTrackKey,
      value: '$value',
    );
  }

  Future<void> setRememberSubtitleTrack(bool value) async {
    if (_rememberSubtitleTrack == value) return;
    _rememberSubtitleTrack = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._rememberSubtitleTrackKey,
      value: '$value',
    );
  }

  Future<void> setCalendarPastDays(int value) async {
    if (value < 0 || value > 90 || _calendarPastDays == value) return;
    _calendarPastDays = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._calendarPastDaysKey,
      value: '$value',
    );
  }

  Future<void> setCalendarFutureDays(int value) async {
    if (value < 7 || value > 90 || _calendarFutureDays == value) return;
    _calendarFutureDays = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._calendarFutureDaysKey,
      value: '$value',
    );
  }

  Future<void> hideCalendarShow(int traktId, String title) async {
    if (traktId <= 0 || title.trim().isEmpty) return;
    final updated = {..._calendarHiddenShows, traktId: title.trim()};
    await _storage.write(
      key: AppPreferences._calendarHiddenShowsKey,
      value: jsonEncode(updated.map((id, name) => MapEntry('$id', name))),
    );
    _calendarHiddenShows = updated;
    notifyListeners();
  }

  Future<void> setCalendarHideWatched(bool value) async {
    if (_calendarHideWatched == value) return;
    await _storage.write(
      key: AppPreferences._calendarHideWatchedKey,
      value: '$value',
    );
    _calendarHideWatched = value;
    notifyListeners();
  }

  Future<void> setCarouselExclusionRules(String value) async {
    final rules = value.trim();
    if (rules.length > 1024) throw const FormatException('轮播排除规则过长');
    if (_carouselExclusionRules == rules) return;
    await _storage.write(
      key: AppPreferences._carouselExclusionRulesKey,
      value: rules,
    );
    _carouselExclusionRules = rules;
    notifyListeners();
  }

  Future<void> setCalendarBangumiEnabled(bool value) async {
    if (_calendarBangumiEnabled == value) return;
    await _storage.write(
      key: AppPreferences._calendarBangumiEnabledKey,
      value: '$value',
    );
    _calendarBangumiEnabled = value;
    notifyListeners();
  }

  Future<void> setCalendarPublicTraktUsername(String value) async {
    final username = value.trim();
    if (username.length > 64 || username.contains('/')) {
      throw const FormatException('Trakt 用户名无效');
    }
    if (_calendarPublicTraktUsername == username) return;
    await _storage.write(
      key: AppPreferences._calendarPublicTraktUsernameKey,
      value: username,
    );
    _calendarPublicTraktUsername = username;
    notifyListeners();
  }

  Future<void> setCalendarServerSources(Set<CalendarServerSource> value) async {
    if (setEquals(_calendarServerSources, value)) return;
    await _storage.write(
      key: AppPreferences._calendarServerSourcesKey,
      value: jsonEncode(value.map((source) => source.name).toList()),
    );
    _calendarServerSources = Set.unmodifiable(value);
    notifyListeners();
  }

  Future<void> setSyncDataSource(String scope, String source) async {
    const allowed = {'mediaServer', 'trakt', 'ducklog'};
    if (!allowed.contains(source)) return;
    final (key, current) = switch (scope) {
      'calendar' => (
        AppPreferences._syncCalendarSourceKey,
        _syncCalendarSource,
      ),
      'continueWatching' => (
        AppPreferences._syncContinueSourceKey,
        _syncContinueSource,
      ),
      'favorites' => (
        AppPreferences._syncFavoritesSourceKey,
        _syncFavoritesSource,
      ),
      'detailHistory' => (
        AppPreferences._syncDetailHistorySourceKey,
        _syncDetailHistorySource,
      ),
      _ => throw ArgumentError.value(scope, 'scope'),
    };
    if (current == source) return;
    await _storage.write(key: key, value: source);
    switch (scope) {
      case 'calendar':
        _syncCalendarSource = source;
      case 'continueWatching':
        _syncContinueSource = source;
      case 'favorites':
        _syncFavoritesSource = source;
      case 'detailHistory':
        _syncDetailHistorySource = source;
    }
    notifyListeners();
  }

  Future<void> showCalendarShow(int traktId) async {
    if (!_calendarHiddenShows.containsKey(traktId)) return;
    final updated = {..._calendarHiddenShows}..remove(traktId);
    await _storage.write(
      key: AppPreferences._calendarHiddenShowsKey,
      value: jsonEncode(updated.map((id, name) => MapEntry('$id', name))),
    );
    _calendarHiddenShows = updated;
    notifyListeners();
  }

  Future<void> setBackgroundPlaybackBehavior(
    BackgroundPlaybackBehavior value,
  ) async {
    if (_backgroundPlaybackBehavior == value) return;
    _backgroundPlaybackBehavior = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._backgroundPlaybackBehaviorKey,
      value: value.name,
    );
  }

  Future<void> setRetentionReminders(bool enabled) async {
    await _storage.write(
      key: AppPreferences._retentionRemindersKey,
      value: '$enabled',
    );
    _retentionReminders = enabled;
    notifyListeners();
  }

  Future<void> setDismissedRetentionDay(String value) async {
    if (_dismissedRetentionDay == value) return;
    _dismissedRetentionDay = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._dismissedRetentionDayKey,
      value: value,
    );
  }

  Future<void> setCrowdSegments(bool value) async {
    if (_crowdSegments == value) return;
    _crowdSegments = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._crowdSegmentsKey,
      value: '$value',
    );
  }

  Future<void> setPipSeek(bool value) async {
    if (_pipSeek == value) return;
    _pipSeek = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._pipSeekKey, value: '$value');
  }

  Future<void> setMatchDanmakuWithYear(bool value) async {
    if (_matchDanmakuWithYear == value) return;
    _matchDanmakuWithYear = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._matchDanmakuWithYearKey,
      value: '$value',
    );
  }

  Future<void> setRemoteThumbnails(bool value) async {
    if (_remoteThumbnails == value) return;
    _remoteThumbnails = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._remoteThumbnailsKey,
      value: '$value',
    );
  }

  Future<void> setCellularMb(int value) async {
    if (_cellularMb == value) return;
    _cellularMb = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._cellularMbKey, value: '$value');
  }

  Future<void> setAutoPictureInPicture(bool value) async {
    if (_autoPictureInPicture == value) return;
    _autoPictureInPicture = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._autoPictureInPictureKey,
      value: '$value',
    );
  }

  Future<void> setMediaSessionEnabled(bool value) async {
    if (_mediaSessionEnabled == value) return;
    _mediaSessionEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mediaSessionEnabledKey,
      value: '$value',
    );
  }

  Future<void> setStartupSpeedProfile(StartupSpeedProfile value) async {
    if (_startupSpeedProfile == value) return;
    _startupSpeedProfile = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._startupSpeedProfileKey,
      value: _startupSpeedProfile.name,
    );
  }

  Future<void> setDetailPrewarmEnabled(bool value) async {
    if (_detailPrewarmEnabled == value) return;
    _detailPrewarmEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._detailPrewarmEnabledKey,
      value: '$_detailPrewarmEnabled',
    );
  }

  Future<void> setDetailHeadPrefetchEnabled(bool value) async {
    if (_detailHeadPrefetchEnabled == value) return;
    _detailHeadPrefetchEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._detailHeadPrefetchEnabledKey,
      value: '$_detailHeadPrefetchEnabled',
    );
  }

  Future<void> setNextPreloadWifiOnly(bool value) async {
    if (_nextPreloadWifiOnly == value) return;
    _nextPreloadWifiOnly = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._nextPreloadWifiOnlyKey,
      value: '$_nextPreloadWifiOnly',
    );
  }

  Future<void> setMpvPreloadNextEpisode(bool value) async {
    if (_mpvPreloadNextEpisode == value) return;
    _mpvPreloadNextEpisode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mpvPreloadNextEpisodeKey,
      value: '$value',
    );
  }

  Future<void> setMpvStreamingCacheSize(StreamingCacheSize value) async {
    if (_mpvStreamingCacheSize == value) return;
    _mpvStreamingCacheSize = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mpvStreamingCacheSizeKey,
      value: value.name,
    );
  }

  Future<void> setExoPreloadNextEpisode(bool value) async {
    if (_exoPreloadNextEpisode == value) return;
    _exoPreloadNextEpisode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoPreloadNextEpisodeKey,
      value: '$value',
    );
  }

  Future<void> setExoStreamingCacheSize(StreamingCacheSize value) async {
    if (_exoStreamingCacheSize == value) return;
    _exoStreamingCacheSize = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoStreamingCacheSizeKey,
      value: value.name,
    );
  }

  Future<void> setExoClearCacheAfterPlayback(bool value) async {
    if (_exoClearCacheAfterPlayback == value) return;
    _exoClearCacheAfterPlayback = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._exoClearCacheAfterPlaybackKey,
      value: '$value',
    );
  }

  Future<void> setIntroSkipPolicy(SegmentSkipPolicy value) async {
    if (_introSkipPolicy == value) return;
    _introSkipPolicy = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._introSkipPolicyKey,
      value: value.name,
    );
  }

  Future<({int? introStartMs, int? introEndMs, int? outroStartMs})>
  manualSkipMarkers(String serverId, String itemId) async {
    final raw = await _storage.read(
      key: 'manual_skip_markers_v1_${serverId}_$itemId',
    );
    if (raw == null) {
      return (introStartMs: null, introEndMs: null, outroStartMs: null);
    }
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return (
      introStartMs: data['introStartMs'] as int?,
      introEndMs: data['introEndMs'] as int?,
      outroStartMs: data['outroStartMs'] as int?,
    );
  }

  Future<void> setManualSkipMarker(
    String serverId,
    String itemId, {
    int? introStartMs,
    int? introEndMs,
    int? outroStartMs,
  }) async {
    final current = await manualSkipMarkers(serverId, itemId);
    await _writeMarker(
      key: 'manual_skip_markers_v1_${serverId}_$itemId',
      value: jsonEncode({
        'introStartMs': introStartMs ?? current.introStartMs,
        'introEndMs': introEndMs ?? current.introEndMs,
        'outroStartMs': outroStartMs ?? current.outroStartMs,
      }),
    );
  }

  Future<void> clearManualSkipMarkers(String serverId, String itemId) =>
      _writeMarker(key: 'manual_skip_markers_v1_${serverId}_$itemId');

  Future<void> clearManualSkipMarker(
    String serverId,
    String itemId, {
    required bool intro,
  }) async {
    final current = await manualSkipMarkers(serverId, itemId);
    await _writeMarker(
      key: 'manual_skip_markers_v1_${serverId}_$itemId',
      value: jsonEncode({
        'introStartMs': intro ? null : current.introStartMs,
        'introEndMs': intro ? null : current.introEndMs,
        'outroStartMs': intro ? current.outroStartMs : null,
      }),
    );
  }

  Future<void> setOutroSkipPolicy(SegmentSkipPolicy value) async {
    if (_outroSkipPolicy == value) return;
    _outroSkipPolicy = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._outroSkipPolicyKey,
      value: value.name,
    );
  }

  Future<void> setDefaultOrientation(PlayerDefaultOrientation value) async {
    if (_defaultOrientation == value) return;
    _defaultOrientation = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._defaultOrientationKey,
      value: value.name,
    );
  }

  Future<void> setCenterDoubleTapEnabled(bool value) async {
    if (_centerDoubleTapEnabled == value) return;
    _centerDoubleTapEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._centerDoubleTapEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setSideDoubleTapSeekEnabled(bool value) async {
    if (_sideDoubleTapSeekEnabled == value) return;
    _sideDoubleTapSeekEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._sideDoubleTapSeekEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setHorizontalSeekGestureEnabled(bool value) async {
    if (_horizontalSeekGestureEnabled == value) return;
    _horizontalSeekGestureEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._horizontalSeekGestureEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setBrightnessGestureEnabled(bool value) async {
    if (_brightnessGestureEnabled == value) return;
    _brightnessGestureEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._brightnessGestureEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setVolumeGestureEnabled(bool value) async {
    if (_volumeGestureEnabled == value) return;
    _volumeGestureEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._volumeGestureEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setDefaultSpeed(double value) async {
    if (!AppPreferences._defaultSpeedValues.contains(value) ||
        _defaultSpeed == value) {
      return;
    }
    _defaultSpeed = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._defaultSpeedKey, value.toString());
  }

  Future<void> setDefaultResizeMode(String value) async {
    if (_defaultResizeMode == value) return;
    _defaultResizeMode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._defaultResizeModeKey,
      value: value,
    );
  }

  Future<void> setLongPressSpeedEnabled(bool value) async {
    if (_longPressSpeedEnabled == value) return;
    _longPressSpeedEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._longPressSpeedEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setLongPressSpeed(double value) async {
    if (value != 0 && !AppPreferences._longPressSpeedValues.contains(value)) {
      return;
    }
    await setPlayerUiPreferences(
      _playerUiPreferences.copyWith(
        longPressAutoSpeed: value == 0,
        longPressFastSpeed: value == 0 ? null : value,
      ),
    );
  }

  Future<void> setSeekMode(SeekMode value) async {
    if (_seekMode == value) return;
    _seekMode = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._seekModeKey, value: value.name);
  }

  Future<void> setSeekStepSeconds(int value) async {
    if (_seekStepSeconds == value) return;
    _seekStepSeconds = value;
    notifyListeners();
    await _writeDebounced(AppPreferences._seekStepSecondsKey, value.toString());
  }

  Future<void> setControlOverlayDurationSeconds(int value) async {
    if (!AppPreferences._controlOverlayDurationSecondsValues.contains(value) ||
        _controlOverlayDurationSeconds == value) {
      return;
    }
    _controlOverlayDurationSeconds = value;
    notifyListeners();
    await _writeDebounced(
      AppPreferences._controlOverlayDurationSecondsKey,
      value.toString(),
    );
  }

  Future<void> setPlayerUiPreferences(PlayerUiPreferences value) async {
    if (value.rewindSeconds < 1 ||
        value.rewindSeconds > 60 ||
        value.forwardSeconds < 1 ||
        value.forwardSeconds > 60) {
      return;
    }
    _playerUiPreferences = value;
    notifyListeners();
    final write = _playerUiWriteTail.then((_) async {
      await _storage.write(
        key: AppPreferences._playerUiPreferencesKey,
        value: jsonEncode(value.toJson()),
      );
      _savedPlayerUiPreferences = value;
    });
    _playerUiWriteTail = write.catchError((Object _) {});
    try {
      await write;
    } on Object {
      if (identical(_playerUiPreferences, value)) {
        _playerUiPreferences = _savedPlayerUiPreferences;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setAnime4kMode(Anime4kMode value) async {
    if (_anime4kMode == value) return;
    _anime4kMode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._anime4kModeKey,
      value: value.name,
    );
  }

  Future<void> setMpvCustomConfiguration(String value) async {
    if (value.length > 256 * 1024) {
      throw const FormatException('mpv.conf 不能超过 256 KB');
    }
    final normalized = value.replaceAll('\r\n', '\n');
    for (final entry in normalized.split('\n').indexed) {
      final line = entry.$2.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final separator = line.indexOf('=');
      if (separator <= 0) {
        throw FormatException('mpv.conf 第 ${entry.$1 + 1} 行需要 name=value');
      }
    }
    MpvCustomConfiguration.parse(normalized);
    if (_mpvCustomConfiguration == normalized) return;
    final previous = _mpvCustomConfiguration;
    _mpvCustomConfiguration = normalized;
    notifyListeners();
    try {
      await _storage.write(
        key: AppPreferences._mpvCustomConfigurationKey,
        value: normalized,
      );
    } on Object {
      if (_mpvCustomConfiguration == normalized) {
        _mpvCustomConfiguration = previous;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> setMpvGpuNextEnabled(bool value) => _setMpvBooleanPreference(
    value,
    current: _mpvGpuNextEnabled,
    key: AppPreferences._mpvGpuNextEnabledKey,
    update: (next) => _mpvGpuNextEnabled = next,
  );

  Future<void> setMpvFastDecodeEnabled(bool value) => _setMpvBooleanPreference(
    value,
    current: _mpvFastDecodeEnabled,
    key: AppPreferences._mpvFastDecodeEnabledKey,
    update: (next) => _mpvFastDecodeEnabled = next,
  );

  Future<void> setMpvDolbyVisionFixEnabled(bool value) => setMpvDolbyVisionMode(
    value ? MpvDolbyVisionMode.hardware : MpvDolbyVisionMode.off,
  );

  Future<void> setMpvDolbyVisionMode(MpvDolbyVisionMode value) async {
    if (_mpvDolbyVisionMode == value) return;
    await _storage.write(
      key: AppPreferences._mpvDolbyVisionFixEnabledKey,
      value: value.name,
    );
    _mpvDolbyVisionMode = value;
    notifyListeners();
  }

  Future<void> setMpvReconnectEnabled(bool value) => _setMpvBooleanPreference(
    value,
    current: _mpvReconnectEnabled,
    key: AppPreferences._mpvReconnectKey,
    update: (next) => _mpvReconnectEnabled = next,
  );

  Future<void> setMpvStretchImageSubtitlesEnabled(bool value) =>
      _setMpvBooleanPreference(
        value,
        current: _mpvStretchImageSubtitlesEnabled,
        key: AppPreferences._mpvStretchImageSubtitlesEnabledKey,
        update: (next) => _mpvStretchImageSubtitlesEnabled = next,
      );

  Future<void> _setMpvBooleanPreference(
    bool value, {
    required bool current,
    required String key,
    required ValueChanged<bool> update,
  }) async {
    if (current == value) return;
    update(value);
    notifyListeners();
    await _storage.write(key: key, value: value.toString());
  }
}
