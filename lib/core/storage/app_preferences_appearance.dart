part of 'app_preferences.dart';

enum DesktopNavigation { islands, frameless, sidebar }

const _desktopNavKey = 'desktop_navigation';
const _collapseRowsKey = 'desktop_collapse_rows';

extension AppPreferencesAppearance on AppPreferences {
  DesktopNavigation get desktopNavigation => _desktopNavigation;
  bool get collapseEmptyRows => _collapseEmptyRows;

  Future<void> setDesktopNavigation(DesktopNavigation mode) async {
    await _storage.write(key: _desktopNavKey, value: mode.name);
    _desktopNavigation = mode;
    notifyListeners();
  }

  Future<void> setCollapseEmptyRows(bool enabled) async {
    await _storage.write(key: _collapseRowsKey, value: enabled.toString());
    _collapseEmptyRows = enabled;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode value) async {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._themeModeKey, value: value.name);
  }

  Future<void> setMaterialDynamicColorEnabled(bool value) async {
    if (_materialDynamicColorEnabled == value) return;
    _materialDynamicColorEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._materialDynamicColorEnabledKey,
      value: '$value',
    );
  }

  Future<void> setAppPaletteStyle(AppPaletteStyle value) async {
    await setPaletteStyle(value);
  }

  Future<void> setPaletteStyle(AppPaletteStyle value) async {
    if (_paletteStyle == value) return;
    _paletteStyle = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._paletteStyleKey,
      value: value.name,
    );
  }

  Future<void> setColorSpec(AppColorSpec value) async {
    if (_colorSpec == value) return;
    _colorSpec = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._colorSpecKey, value: value.name);
  }

  Future<void> setAppLocalePreference(AppLocalePreference value) async {
    if (_appLocalePreference == value) return;
    _appLocalePreference = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._appLocaleKey, value: value.name);
  }

  Future<void> setAccentColor(Color? value) async {
    final nextColor = value == null ? null : AppPreferences._opaqueArgb(value);
    if (_accentColor == nextColor) return;
    final nextColors = List<int>.of(_accentColors);
    if (nextColor != null && !nextColors.contains(nextColor)) {
      if (nextColors.length >= AppPreferences.maxAccentColors) return;
      nextColors.add(nextColor);
    }
    _accentColor = nextColor;
    _accentColors = nextColors;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> replaceAccentColor(Color original, Color value) async {
    final previous = AppPreferences._opaqueArgb(original);
    final next = AppPreferences._opaqueArgb(value);
    if (!_accentColors.contains(previous)) return;
    _accentColors = {
      for (final color in _accentColors) color == previous ? next : color,
    }.toList();
    _accentColor = next;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> setPlayerFollowAccent(bool value) async {
    if (_playerFollowAccent == value) return;
    _playerFollowAccent = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._playerFollowAccentKey,
      value: value.toString(),
    );
  }

  Future<void> setThemeColorStyle(CoveColorStyle value) async {
    if (_themeColorStyle == value) return;
    _themeColorStyle = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._themeColorStyleKey,
      value: value.name,
    );
  }

  Future<void> addAccentColor(Color value) async {
    final nextColor = AppPreferences._opaqueArgb(value);
    if (_accentColors.contains(nextColor)) {
      await setAccentColor(Color(nextColor));
      return;
    }
    if (_accentColors.length >= AppPreferences.maxAccentColors) return;
    _accentColors = [..._accentColors, nextColor];
    _accentColor = nextColor;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> removeAccentColor(Color value) async {
    final target = AppPreferences._opaqueArgb(value);
    if (!_accentColors.contains(target)) return;
    _accentColors = _accentColors.where((color) => color != target).toList();
    if (_accentColor == target) _accentColor = null;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> resetAccentColors() async {
    final defaults = List<int>.of(AppPreferences.defaultAccentColors);
    if (_accentColor == defaults.first &&
        AppPreferences._sameColors(_accentColors, defaults)) {
      return;
    }
    _accentColor = defaults.first;
    _accentColors = defaults;
    notifyListeners();
    await _writeAccentPreferences();
  }

  Future<void> setNavigationMode(AppNavigationMode value) async {
    if (_navigationMode == value) return;
    _navigationMode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._navigationModeKey,
      value: value.name,
    );
  }

  Future<void> setBottomNavigationStyle(AppBottomNavigationStyle value) async {
    if (_bottomNavigationStyle == value) return;
    _bottomNavigationStyle = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._bottomNavigationStyleKey,
      value: value.name,
    );
  }

  Future<void> setAutoHideBottomNavigation(bool value) async {
    if (_autoHideBottomNavigation == value) return;
    _autoHideBottomNavigation = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._autoHideBottomNavigationKey,
      value: value.toString(),
    );
  }

  Future<void> setShowFeaturedCarousel(bool value) async {
    if (_showFeaturedCarousel == value) return;
    _showFeaturedCarousel = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showFeaturedCarouselKey,
      value: value.toString(),
    );
  }

  Future<void> setShowPosterRatings(bool value) async {
    if (_showPosterRatings == value) return;
    _showPosterRatings = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showPosterRatingsKey,
      value: value.toString(),
    );
  }

  Future<void> setShowSeriesEpisodeCounts(bool value) async {
    if (_showSeriesEpisodeCounts == value) return;
    _showSeriesEpisodeCounts = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showSeriesEpisodeCountsKey,
      value: value.toString(),
    );
  }

  Future<void> setAutoOpenLastLibraryOnStartup(bool value) async {
    if (_autoOpenLastLibraryOnStartup == value) return;
    _autoOpenLastLibraryOnStartup = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._autoOpenLastLibraryOnStartupKey,
      value: value.toString(),
    );
  }

  // 空数组表示用户已删除页面，只有从未保存过布局时才初始化。
  Future<void> initializeCupertinoHomePage(
    CupertinoHomePageConfiguration page,
  ) async {
    final previous = _cupertinoHomePages;
    if (previous.isNotEmpty) return;
    final stored = await _storage.read(
      key: AppPreferences._cupertinoHomePagesKey,
    );
    if (stored != null || !identical(previous, _cupertinoHomePages)) return;
    final pages = CupertinoHomePageConfiguration.listFromJson([page.toJson()]);
    if (pages == null) {
      throw const FormatException('Invalid Cupertino home page.');
    }
    await _storage.write(
      key: AppPreferences._cupertinoHomePagesKey,
      value: jsonEncode([pages.single.toJson()]),
    );
    if (!identical(previous, _cupertinoHomePages)) return;
    _cupertinoHomePages = pages;
    notifyListeners();
  }

  Future<void> saveCupertinoHomeLayout(
    CupertinoHomePageConfiguration page, {
    String? sourceServerId,
  }) {
    if (sourceServerId != null) {
      return setCupertinoSourceHomePage(sourceServerId, page);
    }
    final pages = [...cupertinoHomePages];
    final index = pages.indexWhere((entry) => entry.id == page.id);
    if (index < 0) {
      pages.add(page);
    } else {
      pages[index] = page;
    }
    return setCupertinoHomePages(pages);
  }

  Future<void> cleanupRemovedServerHomeReferences(
    String serverId, {
    required Iterable<String> remainingServerIds,
  }) =>
      reconcileHomeReferences(remainingServerIds.where((id) => id != serverId));

  List<CupertinoHomePageConfiguration> availableHomePages(Set<String> valid) =>
      [
        for (final page in cupertinoHomePages)
          ?_cleanHomePage(page, valid, custom: true),
      ];

  CupertinoHomePageConfiguration? _cleanHomePage(
    CupertinoHomePageConfiguration page,
    Set<String> valid, {
    required bool custom,
  }) {
    bool missing(CupertinoHomeDataSourceConfiguration source) =>
        source.provider == CupertinoHomeDataProvider.server &&
        source.serverId?.isNotEmpty == true &&
        !valid.contains(source.serverId);
    final lostCarousel = missing(page.carouselSource);
    final components = <CupertinoHomeComponentConfiguration>[];
    for (final component in page.components) {
      if (missing(component.dataSource)) continue;
      if (component.view.isCategory &&
          component.categories.any((c) => missing(c.source))) {
        final remaining = component.categories
            .where((c) => !missing(c.source))
            .toList();
        if (remaining.isNotEmpty) {
          components.add(component.copyWith(categories: remaining));
        }
      } else if (component.aggregateServerIds.any(
        (id) => !valid.contains(id),
      )) {
        final remaining = component.aggregateServerIds
            .where(valid.contains)
            .toList();
        // 指定的来源全部删除时，不能把空列表解释为自动订阅所有服务器。
        if (remaining.isNotEmpty) {
          components.add(component.copyWith(aggregateServerIds: remaining));
        }
      } else {
        components.add(component);
      }
    }
    if (!lostCarousel && listEquals(components, page.components)) return page;
    final keepCarousel = page.carouselEnabled && !lostCarousel;
    // 已有空白页与仍有独立轮播的页面都要保留。
    if (custom &&
        components.isEmpty &&
        !keepCarousel &&
        (page.components.isNotEmpty || page.carouselEnabled)) {
      return null;
    }
    return page.copyWith(
      components: components,
      carouselEnabled: keepCarousel,
      carouselSource: lostCarousel
          ? page.carouselSource.copyWith(clearServerId: true)
          : page.carouselSource,
    );
  }

  Future<void> reconcileHomeReferences(Iterable<String> serverIds) async {
    final valid = serverIds.toSet();
    final ids = playerUiPreferences.retainedSearchServers(valid);
    if (!listEquals(ids, playerUiPreferences.externalSearchServerIds)) {
      await setPlayerUiPreferences(
        playerUiPreferences.copyWith(externalSearchServerIds: ids),
      );
    }
    final pages = availableHomePages(valid);
    if (!listEquals(pages, cupertinoHomePages)) {
      await setCupertinoHomePages(pages);
    }
    for (final entry in cupertinoSourceHomePages.entries) {
      final page = valid.contains(entry.key)
          ? _cleanHomePage(entry.value, valid, custom: false)
          : null;
      if (page != entry.value) {
        await setCupertinoSourceHomePage(entry.key, page);
      }
    }
    final selected = cupertinoHomePageSelection;
    if (selected == null) return;
    if (selected.type == CupertinoHomePageSelectionType.server
        ? valid.contains(selected.id)
        : pages.any((page) => page.id == selected.id)) {
      return;
    }
    await setCupertinoHomePageSelection(
      pages.isNotEmpty
          ? CupertinoHomePageSelection(
              type: CupertinoHomePageSelectionType.custom,
              id: pages.first.id,
            )
          : valid.isEmpty
          ? null
          : CupertinoHomePageSelection(
              type: CupertinoHomePageSelectionType.server,
              id: valid.first,
            ),
    );
  }

  Future<void> setCupertinoHomePages(
    List<CupertinoHomePageConfiguration> value,
  ) async {
    final normalized = CupertinoHomePageConfiguration.listFromJson(
      value.map((entry) => entry.toJson()).toList(),
    );
    if (normalized == null) {
      throw const FormatException('Invalid Cupertino home pages.');
    }
    final previous = _cupertinoHomePages;
    _cupertinoHomePages = normalized;
    notifyListeners();
    try {
      await _storage.write(
        key: AppPreferences._cupertinoHomePagesKey,
        value: jsonEncode(normalized.map((entry) => entry.toJson()).toList()),
      );
    } on Object {
      _cupertinoHomePages = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setCupertinoSourceHomePage(
    String serverId,
    CupertinoHomePageConfiguration? page,
  ) async {
    final normalizedServerId = serverId.trim();
    if (normalizedServerId.isEmpty || normalizedServerId.length > 128) {
      throw const FormatException('Invalid Cupertino source page server.');
    }
    final next = Map<String, CupertinoHomePageConfiguration>.of(
      _cupertinoSourceHomePages,
    );
    if (page == null) {
      next.remove(normalizedServerId);
    } else {
      next[normalizedServerId] = page;
    }
    final normalized = CupertinoHomePageConfiguration.sourceMapFromJson({
      for (final entry in next.entries) entry.key: entry.value.toJson(),
    });
    if (normalized == null) {
      throw const FormatException('Invalid Cupertino source home pages.');
    }
    final previous = _cupertinoSourceHomePages;
    _cupertinoSourceHomePages = normalized;
    notifyListeners();
    try {
      await _storage.write(
        key: AppPreferences._cupertinoSourceHomePagesKey,
        value: jsonEncode({
          for (final entry in normalized.entries)
            entry.key: entry.value.toJson(),
        }),
      );
    } on Object {
      _cupertinoSourceHomePages = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setCupertinoHomePageSelection(
    CupertinoHomePageSelection? value,
  ) async {
    final normalized = value == null
        ? null
        : CupertinoHomePageSelection.fromJson(value.toJson());
    if (value != null && normalized == null) {
      throw const FormatException('Invalid Cupertino home page selection.');
    }
    final previous = _cupertinoHomePageSelection;
    _cupertinoHomePageSelection = normalized;
    notifyListeners();
    try {
      if (normalized == null) {
        await _storage.delete(
          key: AppPreferences._cupertinoHomePageSelectionKey,
        );
      } else {
        await _storage.write(
          key: AppPreferences._cupertinoHomePageSelectionKey,
          value: jsonEncode(normalized.toJson()),
        );
      }
    } on Object {
      _cupertinoHomePageSelection = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setMotionPreference(AppMotionPreference value) async {
    if (_motionPreference == value) return;
    _motionPreference = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._motionPreferenceKey,
      value: value.name,
    );
  }

  Future<void> setPageTransition(AppPageTransition value) async {
    if (_pageTransition == value) return;
    _pageTransition = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._pageTransitionKey,
      value: value.name,
    );
  }

  Future<void> setAmoledDarkMode(bool value) async {
    if (_amoledDarkMode == value) return;
    _amoledDarkMode = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._amoledDarkModeKey,
      value: value.toString(),
    );
  }

  Future<void> setFontScale(AppFontScale value) async {
    if (_fontScale == value) return;
    _fontScale = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._fontScaleKey, value: value.name);
  }

  Future<void> setRememberLibraryTab(bool value) async {
    if (_rememberLibraryTab == value) return;
    _rememberLibraryTab = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._rememberLibraryTabKey,
      value: value.toString(),
    );
  }

  Future<void> setRememberLibraryPosition(bool value) async {
    if (_rememberLibraryPosition == value) return;
    _rememberLibraryPosition = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._rememberLibraryPositionKey,
      value: value.toString(),
    );
  }

  Future<void> setEpisodeStillBackground(bool value) async {
    if (_episodeStillBackground == value) return;
    _episodeStillBackground = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._episodeStillBackgroundKey,
      value: value.toString(),
    );
  }

  Future<void> setDoubleBackToExit(bool value) async {
    if (_doubleBackToExit == value) return;
    _doubleBackToExit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._doubleBackToExitKey,
      value: value.toString(),
    );
  }

  Future<void> setDetailTitleStyle(DetailTitleStyle value) async {
    if (_detailTitleStyle == value) return;
    _detailTitleStyle = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._detailTitleStyleKey,
      value: value.name,
    );
  }

  Future<void> setPosterSize(PosterSize value) async {
    if (_posterSize == value) return;
    _posterSize = value;
    notifyListeners();
    await _storage.write(key: AppPreferences._posterSizeKey, value: value.name);
  }

  Future<void> setListDensity(ListDensity value) async {
    if (_listDensity == value) return;
    _listDensity = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._listDensityKey,
      value: value.name,
    );
  }

  Future<void> setImageQuality(ImageQuality value) async {
    if (_imageQuality == value) return;
    _imageQuality = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._imageQualityKey,
      value: value.name,
    );
  }

  Future<void> setImageCacheLimit(ImageCacheLimit value) async {
    if (_imageCacheLimit == value) return;
    _imageCacheLimit = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._imageCacheLimitKey,
      value: value.name,
    );
  }

  Future<void> setImageCacheExpiry(CacheExpiry value) async {
    if (_imageCacheExpiry == value) return;
    _imageCacheExpiry = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._imageCacheExpiryKey,
      value: value.name,
    );
  }

  Future<void> setMediaDataCacheEnabled(bool value) async {
    if (_mediaDataCacheEnabled == value) return;
    _mediaDataCacheEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mediaDataCacheEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setMediaDataCacheExpiry(CacheExpiry value) async {
    if (_mediaDataCacheExpiry == value) return;
    _mediaDataCacheExpiry = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._mediaDataCacheExpiryKey,
      value: value.name,
    );
  }

  Future<void> setShowDetailArtwork(bool value) async {
    if (_showDetailArtwork == value) return;
    _showDetailArtwork = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showDetailArtworkKey,
      value: value.toString(),
    );
  }

  Future<void> setSearchHistoryEnabled(bool value) async {
    if (_searchHistoryEnabled == value) return;
    _searchHistoryEnabled = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._searchHistoryEnabledKey,
      value: value.toString(),
    );
  }

  Future<void> setAggregateMaxRows(int value) async {
    if (!AppPreferences._aggregateMaxRowsValues.contains(value)) {
      throw ArgumentError.value(value, 'value');
    }
    if (_aggregateMaxRows == value) return;
    _aggregateMaxRows = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._aggregateMaxRowsKey,
      value: value.toString(),
    );
  }

  Future<void> setShowSearchTechnicalTags(bool value) async {
    if (_showSearchTechnicalTags == value) return;
    _showSearchTechnicalTags = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showSearchTechnicalTagsKey,
      value: value.toString(),
    );
  }
}
