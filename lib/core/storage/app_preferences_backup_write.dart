part of 'app_preferences.dart';

extension _BackupWrite on AppPreferences {
  Future<void> _persistBackup(Map<String, dynamic> value) async {
    await Future.wait([
      _storage.write(key: AppPreferences._themeModeKey, value: _themeMode.name),
      _storage.write(
        key: AppPreferences._materialDynamicColorEnabledKey,
        value: _materialDynamicColorEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._paletteStyleKey,
        value: _paletteStyle.name,
      ),
      _storage.write(key: AppPreferences._colorSpecKey, value: _colorSpec.name),
      _storage.write(
        key: AppPreferences._appLocaleKey,
        value: _appLocalePreference.name,
      ),
      _storage.write(
        key: AppPreferences._accentColorKey,
        value: _accentColor?.toString() ?? 'system',
      ),
      _storage.write(
        key: AppPreferences._accentColorsKey,
        value: jsonEncode(_accentColors),
      ),
      _storage.write(
        key: AppPreferences._navigationModeKey,
        value: _navigationMode.name,
      ),
      _storage.write(
        key: AppPreferences._bottomNavigationStyleKey,
        value: _bottomNavigationStyle.name,
      ),
      _storage.write(
        key: AppPreferences._autoHideBottomNavigationKey,
        value: _autoHideBottomNavigation.toString(),
      ),
      _storage.write(
        key: AppPreferences._showFeaturedCarouselKey,
        value: _showFeaturedCarousel.toString(),
      ),
      _storage.write(
        key: AppPreferences._carouselExclusionRulesKey,
        value: _carouselExclusionRules,
      ),
      _storage.write(
        key: AppPreferences._showPosterRatingsKey,
        value: _showPosterRatings.toString(),
      ),
      _storage.write(
        key: AppPreferences._showSeriesEpisodeCountsKey,
        value: _showSeriesEpisodeCounts.toString(),
      ),
      _storage.write(
        key: AppPreferences._autoOpenLastLibraryOnStartupKey,
        value: _autoOpenLastLibraryOnStartup.toString(),
      ),
      if (value.containsKey('cupertinoLandscapeMenuBottom'))
        _storage.write(
          key: AppPreferences._cupertinoLandscapeMenuBottomKey,
          value: _cupertinoLandscapeMenuBottom.toString(),
        ),
      if (value.containsKey('cupertinoGlassStyle'))
        _storage.write(
          key: AppPreferences._cupertinoGlassStyleKey,
          value: _cupertinoGlassStyle.name,
        ),
      if (value.containsKey('cupertinoGlassIntensity'))
        _storage.write(
          key: AppPreferences._cupertinoGlassIntensityKey,
          value: _cupertinoGlassIntensity.name,
        ),
      if (value.containsKey('cupertinoDetailTransition'))
        _storage.write(
          key: AppPreferences._cupertinoDetailTransitionKey,
          value: _cupertinoDetailTransition.name,
        ),
      if (value.containsKey('cupertinoBottomBarBehavior'))
        _storage.write(
          key: AppPreferences._cupertinoBottomBarBehaviorKey,
          value: _cupertinoBottomBarBehavior.name,
        ),
      if (value.containsKey('cupertinoBackgroundStyle'))
        _storage.write(
          key: AppPreferences._cupertinoBackgroundStyleKey,
          value: _cupertinoBackgroundStyle.name,
        ),
      _storage.write(
        key: AppPreferences._cupertinoHomePagesKey,
        value: jsonEncode(
          _cupertinoHomePages.map((entry) => entry.toJson()).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._cupertinoSourceHomePagesKey,
        value: jsonEncode({
          for (final entry in _cupertinoSourceHomePages.entries)
            entry.key: entry.value.toJson(),
        }),
      ),
      if (_cupertinoHomePageSelection == null)
        _storage.delete(key: AppPreferences._cupertinoHomePageSelectionKey)
      else
        _storage.write(
          key: AppPreferences._cupertinoHomePageSelectionKey,
          value: jsonEncode(_cupertinoHomePageSelection!.toJson()),
        ),
      _storage.write(
        key: AppPreferences._motionPreferenceKey,
        value: _motionPreference.name,
      ),
      _storage.write(
        key: AppPreferences._pageTransitionKey,
        value: _pageTransition.name,
      ),
      _storage.write(
        key: AppPreferences._amoledDarkModeKey,
        value: _amoledDarkMode.toString(),
      ),
      _storage.write(
        key: AppPreferences._playerFollowAccentKey,
        value: _playerFollowAccent.toString(),
      ),
      _storage.write(
        key: AppPreferences._themeColorStyleKey,
        value: _themeColorStyle.name,
      ),
      _storage.write(key: AppPreferences._fontScaleKey, value: _fontScale.name),
      _storage.write(
        key: AppPreferences._rememberLibraryTabKey,
        value: _rememberLibraryTab.toString(),
      ),
      _storage.write(
        key: AppPreferences._rememberLibraryPositionKey,
        value: _rememberLibraryPosition.toString(),
      ),
      _storage.write(
        key: AppPreferences._episodeStillBackgroundKey,
        value: _episodeStillBackground.toString(),
      ),
      _storage.write(
        key: AppPreferences._doubleBackToExitKey,
        value: _doubleBackToExit.toString(),
      ),
      _storage.write(
        key: AppPreferences._detailTitleStyleKey,
        value: _detailTitleStyle.name,
      ),
      _storage.write(
        key: AppPreferences._posterSizeKey,
        value: _posterSize.name,
      ),
      _storage.write(
        key: AppPreferences._listDensityKey,
        value: _listDensity.name,
      ),
      _storage.write(
        key: AppPreferences._imageQualityKey,
        value: _imageQuality.name,
      ),
      _storage.write(
        key: AppPreferences._imageCacheLimitKey,
        value: _imageCacheLimit.name,
      ),
      _storage.write(
        key: AppPreferences._imageCacheExpiryKey,
        value: _imageCacheExpiry.name,
      ),
      _storage.write(
        key: AppPreferences._mediaDataCacheEnabledKey,
        value: _mediaDataCacheEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mediaDataCacheExpiryKey,
        value: _mediaDataCacheExpiry.name,
      ),
      _storage.write(
        key: AppPreferences._showDetailArtworkKey,
        value: _showDetailArtwork.toString(),
      ),
      _storage.write(
        key: AppPreferences._searchHistoryEnabledKey,
        value: _searchHistoryEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._aggregateMaxRowsKey,
        value: _aggregateMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._showSearchTechnicalTagsKey,
        value: _showSearchTechnicalTags.toString(),
      ),
      _storage.write(
        key: AppPreferences._offlineDownloadNetworkPolicyKey,
        value: _offlineDownloadNetworkPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._offlineDownloadStorageReserveKey,
        value: _offlineDownloadStorageReserve.name,
      ),
      _storage.write(
        key: AppPreferences._playerEngineKey,
        value: _playerEngine.name,
      ),
      _storage.write(
        key: AppPreferences._playbackVersionPreferenceKey,
        value: _playbackVersionPreference.name,
      ),
      _storage.write(
        key: AppPreferences._livePlaybackPreferenceKey,
        value: _livePlaybackPreference.name,
      ),
      _storage.write(
        key: AppPreferences._downloadNextEpisodeKey,
        value: _downloadNextEpisode.toString(),
      ),
      _storage.write(
        key: AppPreferences._autoPlayNextKey,
        value: _autoPlayNext.toString(),
      ),
      _storage.write(
        key: AppPreferences._rememberVideoSourceKey,
        value: '$_rememberVideoSource',
      ),
      _storage.write(
        key: AppPreferences._rememberVideoQualityKey,
        value: '$_rememberVideoQuality',
      ),
      _storage.write(
        key: AppPreferences._rememberAudioTrackKey,
        value: '$_rememberAudioTrack',
      ),
      _storage.write(
        key: AppPreferences._rememberSubtitleTrackKey,
        value: '$_rememberSubtitleTrack',
      ),
      _storage.write(
        key: AppPreferences._calendarPastDaysKey,
        value: '$_calendarPastDays',
      ),
      _storage.write(
        key: AppPreferences._calendarFutureDaysKey,
        value: '$_calendarFutureDays',
      ),
      _storage.write(
        key: AppPreferences._calendarHiddenShowsKey,
        value: jsonEncode(
          _calendarHiddenShows.map((id, name) => MapEntry('$id', name)),
        ),
      ),
      _storage.write(
        key: AppPreferences._calendarHideWatchedKey,
        value: '$_calendarHideWatched',
      ),
      _storage.write(
        key: AppPreferences._calendarBangumiEnabledKey,
        value: '$_calendarBangumiEnabled',
      ),
      _storage.write(
        key: AppPreferences._calendarPublicTraktUsernameKey,
        value: _calendarPublicTraktUsername,
      ),
      _storage.write(
        key: AppPreferences._syncCalendarSourceKey,
        value: _syncCalendarSource,
      ),
      _storage.write(
        key: AppPreferences._syncContinueSourceKey,
        value: _syncContinueSource,
      ),
      _storage.write(
        key: AppPreferences._syncFavoritesSourceKey,
        value: _syncFavoritesSource,
      ),
      _storage.write(
        key: AppPreferences._syncDetailHistorySourceKey,
        value: _syncDetailHistorySource,
      ),
      _storage.write(
        key: AppPreferences._calendarServerSourcesKey,
        value: jsonEncode(
          _calendarServerSources.map((source) => source.name).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._backgroundPlaybackBehaviorKey,
        value: _backgroundPlaybackBehavior.name,
      ),
      _storage.write(
        key: AppPreferences._autoPictureInPictureKey,
        value: '$_autoPictureInPicture',
      ),
      _storage.write(
        key: AppPreferences._mediaSessionEnabledKey,
        value: '$_mediaSessionEnabled',
      ),
      _storage.write(
        key: AppPreferences._startupSpeedProfileKey,
        value: _startupSpeedProfile.name,
      ),
      _storage.write(
        key: AppPreferences._detailPrewarmEnabledKey,
        value: '$_detailPrewarmEnabled',
      ),
      _storage.write(
        key: AppPreferences._detailHeadPrefetchEnabledKey,
        value: '$_detailHeadPrefetchEnabled',
      ),
      _storage.write(
        key: AppPreferences._nextPreloadWifiOnlyKey,
        value: '$_nextPreloadWifiOnly',
      ),
      _storage.write(
        key: AppPreferences._mpvPreloadNextEpisodeKey,
        value: '$_mpvPreloadNextEpisode',
      ),
      _storage.write(
        key: AppPreferences._mpvStreamingCacheSizeKey,
        value: _mpvStreamingCacheSize.name,
      ),
      _storage.write(
        key: AppPreferences._exoPreloadNextEpisodeKey,
        value: '$_exoPreloadNextEpisode',
      ),
      _storage.write(
        key: AppPreferences._exoStreamingCacheSizeKey,
        value: _exoStreamingCacheSize.name,
      ),
      _storage.write(
        key: AppPreferences._exoClearCacheAfterPlaybackKey,
        value: '$_exoClearCacheAfterPlayback',
      ),
      _storage.write(
        key: AppPreferences._introSkipPolicyKey,
        value: _introSkipPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._outroSkipPolicyKey,
        value: _outroSkipPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._defaultSpeedKey,
        value: _defaultSpeed.toString(),
      ),
      _storage.write(
        key: AppPreferences._longPressSpeedEnabledKey,
        value: _longPressSpeedEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._longPressSpeedKey,
        value: _longPressSpeed.toString(),
      ),
      _storage.write(
        key: AppPreferences._defaultResizeModeKey,
        value: _defaultResizeMode,
      ),
      _storage.write(
        key: AppPreferences._seekStepSecondsKey,
        value: _seekStepSeconds.toString(),
      ),
      _storage.write(key: AppPreferences._seekModeKey, value: _seekMode.name),
      _storage.write(
        key: AppPreferences._controlOverlayDurationSecondsKey,
        value: _controlOverlayDurationSeconds.toString(),
      ),
      _storage.write(
        key: AppPreferences._playerUiPreferencesKey,
        value: jsonEncode(_playerUiPreferences.toJson()),
      ),
      _storage.write(
        key: AppPreferences._anime4kModeKey,
        value: _anime4kMode.name,
      ),
      _storage.write(
        key: AppPreferences._mpvGpuNextEnabledKey,
        value: _mpvGpuNextEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mpvFastDecodeEnabledKey,
        value: _mpvFastDecodeEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mpvDolbyVisionFixEnabledKey,
        value: _mpvDolbyVisionMode.name,
      ),
      _storage.write(
        key: AppPreferences._mpvReconnectKey,
        value: _mpvReconnectEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._mpvStretchImageSubtitlesEnabledKey,
        value: _mpvStretchImageSubtitlesEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._audioLanguageKey,
        value: _audioLanguage.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleLanguageKey,
        value: _subtitleLanguage.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleChineseConversionKey,
        value: _subtitleChineseConversion.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleScaleKey,
        value: _subtitleScale.toString(),
      ),
      _storage.write(
        key: AppPreferences._secondarySubtitleScaleKey,
        value: _secondarySubtitleScale.toString(),
      ),
      _storage.write(
        key: AppPreferences._secondarySubtitleLanguageKey,
        value: _secondarySubtitleLanguage.name,
      ),
      _storage.write(
        key: AppPreferences._secondarySubtitlePositionKey,
        value: '$_secondarySubtitlePosition',
      ),
      _storage.write(
        key: AppPreferences._primaryAssOverrideKey,
        value: _primaryAssOverride.name,
      ),
      _storage.write(
        key: AppPreferences._secondaryAssOverrideKey,
        value: _secondaryAssOverride.name,
      ),
      _storage.write(
        key: AppPreferences._subtitleBottomPaddingKey,
        value: _subtitleBottomPadding.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleTopPaddingKey,
        value: '$_subtitleTopPadding',
      ),
      _storage.write(
        key: AppPreferences._subtitleBackgroundColorKey,
        value: '$_subtitleBackgroundColor',
      ),
      _storage.write(
        key: AppPreferences._subtitleBackgroundOpacityKey,
        value: '$_subtitleBackgroundOpacity',
      ),
      _storage.write(
        key: AppPreferences._subtitleDelayKey,
        value: _subtitleDelayMilliseconds.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleColorKey,
        value: _subtitleColor.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleOpacityKey,
        value: _subtitleOpacity.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleOutlineSizeKey,
        value: _subtitleOutlineSize.toString(),
      ),
      _storage.write(
        key: AppPreferences._subtitleShadowOffsetKey,
        value: _subtitleShadowOffset.toString(),
      ),
      _storage.write(
        key: AppPreferences._wifiMaxBitrateMbpsKey,
        value: _wifiMaxBitrateMbps.toString(),
      ),
      _storage.write(
        key: AppPreferences._mobileMaxBitrateMbpsKey,
        value: _mobileMaxBitrateMbps.toString(),
      ),
      _storage.write(
        key: AppPreferences._bufferPresetKey,
        value: _bufferPreset.name,
      ),
      _storage.write(
        key: AppPreferences._mpvBufferPresetKey,
        value: _mpvBufferPreset.name,
      ),
      _storage.write(
        key: AppPreferences._exoBufferPresetKey,
        value: _exoBufferPreset.name,
      ),
      _storage.write(
        key: AppPreferences._exoStartupBufferSecondsKey,
        value: '$_exoStartupBufferSeconds',
      ),
      _storage.write(key: AppPreferences._exoAssModeKey, value: _exoAssRenderMode.name),
      _storage.write(key: AppPreferences._exoAssPixelsKey, value: '$_exoAssMaxRenderPixels'),
      _storage.write(
        key: AppPreferences._exoLibassEnabledKey,
        value: '$_exoLibassEnabled',
      ),
      _storage.write(
        key: AppPreferences._exoHlsPrefetchEnabledKey,
        value: '$_exoHlsPrefetchEnabled',
      ),
      _storage.write(
        key: AppPreferences._defaultOrientationKey,
        value: _defaultOrientation.name,
      ),
      _storage.write(
        key: AppPreferences._centerDoubleTapEnabledKey,
        value: _centerDoubleTapEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._sideDoubleTapSeekEnabledKey,
        value: _sideDoubleTapSeekEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._horizontalSeekGestureEnabledKey,
        value: _horizontalSeekGestureEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._brightnessGestureEnabledKey,
        value: _brightnessGestureEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._volumeGestureEnabledKey,
        value: _volumeGestureEnabled.toString(),
      ),
      _storage.write(
        key: AppPreferences._serverListSortKey,
        value: _serverListSort.name,
      ),
      _storage.write(
        key: AppPreferences._serverListLayoutKey,
        value: _serverListLayout.name,
      ),
      _storage.write(
        key: AppPreferences._showServerUserNamesKey,
        value: '$_showServerUserNames',
      ),
      _storage.write(
        key: AppPreferences._showServerLastOpenedKey,
        value: '$_showServerLastOpened',
      ),
      _storage.write(
        key: AppPreferences._showPrivateServersKey,
        value: '$_showPrivateServers',
      ),
      _storage.write(
        key: AppPreferences._showServerStatisticsKey,
        value: '$_showServerStatistics',
      ),
      _storage.write(
        key: AppPreferences._showResourceSearchKey,
        value: '$_showResourceSearch',
      ),
      _storage.write(
        key: AppPreferences._hideResourceFolderFilterKey,
        value: '$_hideResourceFolderFilter',
      ),
      _storage.write(
        key: AppPreferences._serverFoldersKey,
        value: jsonEncode(_serverFolders),
      ),
      _storage.write(
        key: AppPreferences._checkForUpdatesOnStartupKey,
        value: '$_checkForUpdatesOnStartup',
      ),
      _storage.write(
        key: _ignoreInvalidCertificatesKey,
        value: '$_ignoreInvalidCertificates',
      ),
      _storage.write(
        key: AppPreferences._danmakuEnabledKey,
        value: '$_danmakuEnabled',
      ),
      _storage.write(
        key: AppPreferences._danmakuFontSizeKey,
        value: _danmakuFontSize.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuAreaKey,
        value: _danmakuArea.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuVerticalPositionKey,
        value: _danmakuVerticalPosition.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuDurationKey,
        value: _danmakuDuration.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuShowTopKey,
        value: '$_danmakuShowTop',
      ),
      _storage.write(
        key: AppPreferences._danmakuShowBottomKey,
        value: '$_danmakuShowBottom',
      ),
      _storage.write(
        key: AppPreferences._danmakuShowScrollKey,
        value: '$_danmakuShowScroll',
      ),
      _storage.write(
        key: AppPreferences._danmakuMaxRowsKey,
        value: _danmakuMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuScrollMaxRowsKey,
        value: _danmakuScrollMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuTopMaxRowsKey,
        value: _danmakuTopMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuBottomMaxRowsKey,
        value: _danmakuBottomMaxRows.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuHeatmapEnabledKey,
        value: '$_danmakuHeatmapEnabled',
      ),
      _storage.write(
        key: AppPreferences._danmakuConvertToSimplifiedKey,
        value: '$_danmakuConvertToSimplified',
      ),
      _storage.write(
        key: AppPreferences._danmakuMatchPolicyKey,
        value: _danmakuMatchPolicy.name,
      ),
      _storage.write(
        key: AppPreferences._danmuApiEndpointsKey,
        value: jsonEncode(
          _danmuApiEndpoints.map((endpoint) => endpoint.toJson()).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._decoderPreferenceKey,
        value: _decoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._mpvDecoderPreferenceKey,
        value: _mpvDecoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._exoVideoDecoderPreferenceKey,
        value: _exoVideoDecoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._exoAudioDecoderPreferenceKey,
        value: _exoAudioDecoderPreference.name,
      ),
      _storage.write(
        key: AppPreferences._bufferTimeLimitKey,
        value: _bufferTimeLimit.name,
      ),
      _storage.write(
        key: AppPreferences._bufferByteLimitKey,
        value: _bufferByteLimit.name,
      ),
      _storage.write(
        key: AppPreferences._mpvBufferTimeLimitKey,
        value: _mpvBufferTimeLimit.name,
      ),
      _storage.write(
        key: AppPreferences._mpvBufferByteLimitKey,
        value: _mpvBufferByteLimit.name,
      ),
      _storage.write(
        key: AppPreferences._exoBufferTimeLimitKey,
        value: _exoBufferTimeLimit.name,
      ),
      _storage.write(
        key: AppPreferences._exoBufferByteLimitKey,
        value: _exoBufferByteLimit.name,
      ),
      _storage.write(
        key: AppPreferences._audioOutputModeKey,
        value: _audioOutputMode.name,
      ),
      _storage.write(
        key: AppPreferences._musicReplayGainModeKey,
        value: _musicReplayGainMode.name,
      ),
      _storage.write(
        key: AppPreferences._musicSoundPreferencesKey,
        value: jsonEncode(_musicSoundPreferences.toJson()),
      ),
      _storage.write(
        key: AppPreferences._musicCacheEnabledKey,
        value: '$_musicCacheEnabled',
      ),
      _storage.write(
        key: AppPreferences._musicCacheSizeKey,
        value: _musicCacheSize.name,
      ),
      _storage.write(
        key: AppPreferences._danmakuOpacityKey,
        value: _danmakuOpacity.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuBoldKey,
        value: _danmakuBold.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuStrokeWidthKey,
        value: '$_danmakuStrokeWidth',
      ),
      _storage.write(
        key: AppPreferences._danmakuShadowKey,
        value: '$_danmakuShadow',
      ),
      _storage.write(
        key: AppPreferences._danmakuOnBlackBarsKey,
        value: '$_danmakuOnBlackBars',
      ),
      _storage.write(
        key: AppPreferences._danmakuLineHeightKey,
        value: '$_danmakuLineHeight',
      ),
      _storage.write(
        key: AppPreferences._danmakuAvoidOverlapKey,
        value: '$_danmakuAvoidOverlap',
      ),
      _storage.write(
        key: AppPreferences._danmakuMergeDuplicatesKey,
        value: _danmakuMergeDuplicates.toString(),
      ),
      _storage.write(
        key: AppPreferences._danmakuFilterRulesKey,
        value: jsonEncode(
          _danmakuFilterRules.map((rule) => rule.toJson()).toList(),
        ),
      ),
      _storage.write(
        key: AppPreferences._danmakuTimeOffsetKey,
        value: _danmakuTimeOffsetMilliseconds.toString(),
      ),
      _writeMediaDisplayPreferences(),
      _writeDanmakuMatchMemories(),
      _writeDanmakuSeasonOffsets(),
      _writePlaybackSelectionPreferences(),
    ]);
  }
}
