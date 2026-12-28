part of 'app_preferences.dart';

extension AppPreferencesMedia on AppPreferences {
  Future<void> setMediaDisplayPreference(
    String serverId,
    String mediaId,
    MediaDisplayPreference value,
  ) async {
    final key = AppPreferences._mediaKey(serverId, mediaId);
    if (key.isEmpty) return;
    final current = _mediaDisplayPreferences[key];
    if (value.isEmpty ? current == null : current == value) return;
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    final next = Map<String, MediaDisplayPreference>.of(
      _mediaDisplayPreferences,
    );
    if (value.isEmpty) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _mediaDisplayPreferences = _boundedMediaPreferences(next);
    notifyListeners();
    await _writeMediaDisplayPreferences();
  }

  Future<void> resetMediaDisplayPreference(String serverId, String mediaId) =>
      setMediaDisplayPreference(
        serverId,
        mediaId,
        const MediaDisplayPreference(),
      );

  Future<void> resetAllMediaDisplayPreferences() async {
    if (_mediaDisplayPreferences.isEmpty) return;
    final next = <String, MediaDisplayPreference>{};
    for (final entry in _mediaDisplayPreferences.entries) {
      final preference = entry.value.copyWith(
        clearResizeMode: true,
        clearBrightness: true,
        clearVideoZoom: true,
      );
      if (!preference.isEmpty) next[entry.key] = preference;
    }
    if (next.length == _mediaDisplayPreferences.length &&
        next.entries.every(
          (entry) => _mediaDisplayPreferences[entry.key] == entry.value,
        )) {
      return;
    }
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    _mediaDisplayPreferences = next;
    notifyListeners();
    await _writeMediaDisplayPreferences();
  }

  Future<void> removeServerMediaPreferences(String serverId) async {
    final normalized = serverId.trim();
    if (normalized.isEmpty) return;
    final nextDisplay = <String, MediaDisplayPreference>{};
    for (final entry in _mediaDisplayPreferences.entries) {
      if (AppPreferences._keyServerId(entry.key) != normalized) {
        nextDisplay[entry.key] = entry.value;
      }
    }
    final nextMatches = <String, DanmakuMatchMemory>{};
    for (final entry in _danmakuMatchMemories.entries) {
      if (AppPreferences._keyServerId(entry.key) != normalized) {
        nextMatches[entry.key] = entry.value;
      }
    }
    final nextSeasonOffsets = _danmakuSeasonOffsets
        .where((rule) => rule.serverId != normalized)
        .toList(growable: false);
    final nextPlaybackSelections = <String, PlaybackSelectionPreference>{};
    for (final entry in _playbackSelectionPreferences.entries) {
      if (AppPreferences._playbackSelectionServerId(entry.key) != normalized) {
        nextPlaybackSelections[entry.key] = entry.value;
      }
    }
    if (nextDisplay.length == _mediaDisplayPreferences.length &&
        nextMatches.length == _danmakuMatchMemories.length &&
        nextSeasonOffsets.length == _danmakuSeasonOffsets.length &&
        nextPlaybackSelections.length == _playbackSelectionPreferences.length) {
      return;
    }
    _savedMediaDisplayPreferences ??= _mediaDisplayPreferences;
    _mediaDisplayPreferences = nextDisplay;
    _danmakuMatchMemories = nextMatches;
    if (nextSeasonOffsets.length != _danmakuSeasonOffsets.length) {
      _danmakuSeasonOffsets = List.unmodifiable(nextSeasonOffsets);
      _advanceDanmakuSeasonCacheRevision();
    }
    _playbackSelectionPreferences = nextPlaybackSelections;
    notifyListeners();
    await Future.wait([
      _writeMediaDisplayPreferences(),
      _writeDanmakuMatchMemories(),
      _writeDanmakuSeasonOffsets(),
      _writePlaybackSelectionPreferences(),
    ]);
  }

  Future<void> setDanmakuMatchMemory(
    String serverId,
    String mediaId,
    DanmakuMatchMemory value,
  ) async {
    final key = AppPreferences._mediaKey(serverId, mediaId);
    if (key.isEmpty) return;
    if (_danmakuMatchMemories[key] == value) return;
    final next = Map<String, DanmakuMatchMemory>.of(_danmakuMatchMemories)
      ..[key] = value;
    _danmakuMatchMemories = _boundedDanmakuMatchMemories(next);
    notifyListeners();
    await _writeDanmakuMatchMemories();
  }

  Future<int> invalidateDanmakuMatchCache() async {
    _advanceDanmakuSeasonCacheRevision();
    final revision = _danmakuSeasonCacheRevision;
    notifyListeners();
    await _writeDanmakuSeasonOffsets();
    return revision;
  }

  Future<int> setDanmakuSeasonOffset(DanmakuSeasonOffset value) async {
    if (_danmakuSeasonOffsetsFromBackup([value.toJson()]) == null) {
      throw ArgumentError('Invalid confirmed danmaku season offset.');
    }
    final next = _danmakuSeasonOffsets
        .where(
          (rule) =>
              rule.serverId != value.serverId ||
              rule.userId != value.userId ||
              rule.seriesId != value.seriesId ||
              rule.seasonId != value.seasonId ||
              rule.endpointUrl != value.endpointUrl,
        )
        .toList();
    if (next.length >= AppPreferences.maxDanmakuSeasonOffsets) {
      throw StateError('弹幕季级记忆已满，请先清除不需要的规则');
    }
    next.add(value);
    final previous = _danmakuSeasonOffsets;
    final snapshot = List<DanmakuSeasonOffset>.unmodifiable(next);
    _danmakuSeasonOffsets = snapshot;
    _advanceDanmakuSeasonCacheRevision();
    final revision = _danmakuSeasonCacheRevision;
    notifyListeners();
    try {
      await _writeDanmakuSeasonOffsets();
    } on Object {
      if (identical(_danmakuSeasonOffsets, snapshot)) {
        _danmakuSeasonOffsets = previous;
        notifyListeners();
      }
      rethrow;
    }
    return revision;
  }

  Future<int> clearDanmakuSeasonOffsets({
    required String serverId,
    required String userId,
    required String seriesId,
    required String seasonId,
    String? endpointUrl,
  }) async {
    final next = _danmakuSeasonOffsets
        .where(
          (rule) =>
              rule.serverId != serverId ||
              rule.userId != userId ||
              rule.seriesId != seriesId ||
              rule.seasonId != seasonId ||
              (endpointUrl != null && rule.endpointUrl != endpointUrl),
        )
        .toList();
    final removed = _danmakuSeasonOffsets.length - next.length;
    if (removed == 0) return 0;
    final previous = _danmakuSeasonOffsets;
    final snapshot = List<DanmakuSeasonOffset>.unmodifiable(next);
    _danmakuSeasonOffsets = snapshot;
    _advanceDanmakuSeasonCacheRevision();
    notifyListeners();
    try {
      await _writeDanmakuSeasonOffsets();
    } on Object {
      if (identical(_danmakuSeasonOffsets, snapshot)) {
        _danmakuSeasonOffsets = previous;
        notifyListeners();
      }
      rethrow;
    }
    return removed;
  }

  /// Replaces the record at one explicit scope. Callers should provide a
  /// partial preference when only one choice changed.
  Future<void> setPlaybackSelection(
    String serverId,
    String userId,
    PlaybackSelectionScope scope,
    PlaybackSelectionPreference value, {
    String? scopeId,
  }) async {
    final key = AppPreferences._playbackSelectionKey(
      serverId,
      userId,
      scope,
      scopeId,
    );
    if (key.isEmpty) return;
    final next = Map<String, PlaybackSelectionPreference>.of(
      _playbackSelectionPreferences,
    );
    if (value.isEmpty) {
      next.remove(key);
    } else {
      next[key] = value;
    }
    _playbackSelectionPreferences = _boundedPlaybackSelectionPreferences(next);
    notifyListeners();
    await _writePlaybackSelectionPreferences();
  }

  /// Adds the explicitly supplied fields without discarding choices already
  /// stored at the same scope.
  Future<void> updatePlaybackSelection(
    String serverId,
    String userId,
    PlaybackSelectionScope scope,
    PlaybackSelectionPreference value, {
    String? scopeId,
  }) {
    final key = AppPreferences._playbackSelectionKey(
      serverId,
      userId,
      scope,
      scopeId,
    );
    if (key.isEmpty) return Future<void>.value();
    final enabledValue = value.onlyEnabled(
      source: _rememberVideoSource && _rememberVideoQuality,
      quality: _rememberVideoQuality,
      audio: _rememberAudioTrack,
      subtitle: _rememberSubtitleTrack,
    );
    if (enabledValue.isEmpty) return Future<void>.value();
    final current = _playbackSelectionPreferences[key];
    return setPlaybackSelection(
      serverId,
      userId,
      scope,
      enabledValue.mergeOver(current ?? const PlaybackSelectionPreference()),
      scopeId: scopeId,
    );
  }

  /// Persists [preference] for [itemId] and—only when [seriesId] is present—
  /// for its enclosing series/folder scope, without polluting account defaults.
  Future<void> rememberScopedPlaybackSelection({
    required String serverId,
    required String userId,
    required String itemId,
    String? seriesId,
    String? seasonId,
    required PlaybackSelectionPreference preference,
  }) async {
    if (preference.isEmpty ||
        serverId.trim().isEmpty ||
        userId.trim().isEmpty) {
      return;
    }
    await updatePlaybackSelection(
      serverId,
      userId,
      PlaybackSelectionScope.item,
      preference,
      scopeId: itemId,
    );
    if (seasonId != null && seasonId.trim().isNotEmpty) {
      await updatePlaybackSelection(
        serverId,
        userId,
        PlaybackSelectionScope.season,
        preference,
        scopeId: seasonId,
      );
    }
    final normalizedSeriesId = seriesId?.trim();
    if (normalizedSeriesId != null && normalizedSeriesId.isNotEmpty) {
      await updatePlaybackSelection(
        serverId,
        userId,
        PlaybackSelectionScope.series,
        preference,
        scopeId: normalizedSeriesId,
      );
    }
  }

  Future<void> setDanmuApiEndpoints(List<DanmuApiEndpoint> value) async {
    if (value.length > AppPreferences.maxDanmuApiEndpoints) {
      throw ArgumentError.value(value, 'value', 'Too many danmu_api endpoints');
    }
    final normalized = <DanmuApiEndpoint>[];
    final urls = <String>{};
    for (final endpoint in value) {
      final parsed = DanmuApiEndpoint.tryParse(
        name: endpoint.name,
        baseUrl: endpoint.baseUrl,
        enabled: endpoint.enabled,
        appId: endpoint.appId,
        appSecret: endpoint.appSecret,
      );
      if (parsed == null || !urls.add(parsed.baseUrl)) {
        throw ArgumentError.value(value, 'value', 'Invalid danmu_api endpoint');
      }
      normalized.add(parsed);
    }
    if (_sameDanmuApiEndpoints(_danmuApiEndpoints, normalized)) return;
    _danmuApiEndpoints = List<DanmuApiEndpoint>.unmodifiable(normalized);
    notifyListeners();
    await _storage.write(
      key: AppPreferences._danmuApiEndpointsKey,
      value: jsonEncode(
        normalized.map((endpoint) => endpoint.toJson()).toList(),
      ),
    );
  }

  Future<void> setServerListSort(ServerListSort value) async {
    if (_serverListSort == value) return;
    _serverListSort = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._serverListSortKey,
      value: value.name,
    );
  }

  Future<void> setServerListLayout(ServerListLayout value) async {
    if (_serverListLayout == value) return;
    _serverListLayout = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._serverListLayoutKey,
      value: value.name,
    );
  }

  Future<void> setShowServerUserNames(bool value) async {
    if (_showServerUserNames == value) return;
    _showServerUserNames = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showServerUserNamesKey,
      value: '$value',
    );
  }

  Future<void> setShowServerLastOpened(bool value) async {
    if (_showServerLastOpened == value) return;
    _showServerLastOpened = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showServerLastOpenedKey,
      value: '$value',
    );
  }

  Future<void> setShowPrivateServers(bool value) async {
    if (_showPrivateServers == value) return;
    _showPrivateServers = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showPrivateServersKey,
      value: '$value',
    );
  }

  Future<void> setShowServerStatistics(bool value) async {
    if (_showServerStatistics == value) return;
    _showServerStatistics = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showServerStatisticsKey,
      value: '$value',
    );
  }

  Future<void> setShowResourceSearch(bool value) async {
    if (_showResourceSearch == value) return;
    _showResourceSearch = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._showResourceSearchKey,
      value: '$value',
    );
  }

  Future<void> setHideResourceFolderFilter(bool value) async {
    if (_hideResourceFolderFilter == value) return;
    _hideResourceFolderFilter = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._hideResourceFolderFilterKey,
      value: '$value',
    );
  }

  Future<void> setServerFolder(String serverId, String? folder) async {
    final normalizedServerId = serverId.trim();
    if (normalizedServerId.isEmpty) return;
    final normalized = folder?.trim() ?? '';
    if (normalized.isEmpty) {
      if (_serverFolders.remove(normalizedServerId) == null) return;
    } else if (_serverFolders[normalizedServerId] == normalized) {
      return;
    } else {
      _serverFolders[normalizedServerId] = normalized;
    }
    notifyListeners();
    await _writeDebounced(
      AppPreferences._serverFoldersKey,
      jsonEncode(_serverFolders),
    );
  }

  Future<void> setIncludePrereleases(bool value) =>
      setUpdateChannel(value ? UpdateChannel.preview : UpdateChannel.stable);
  Future<void> setUpdateChannel(UpdateChannel value) =>
      _serializeRestoreOperation(() async {
        if (updateChannel == value) return;
        await _storage.write(
          key: AppPreferences._includePrereleasesKey,
          value: value.name,
        );
        updateChannel = value;
        notifyListeners();
      });

  Future<void> setCheckForUpdatesOnStartup(bool value) async {
    if (_checkForUpdatesOnStartup == value) return;
    _checkForUpdatesOnStartup = value;
    notifyListeners();
    await _storage.write(
      key: AppPreferences._checkForUpdatesOnStartupKey,
      value: '$value',
    );
  }
}
