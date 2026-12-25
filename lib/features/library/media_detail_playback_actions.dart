part of 'media_detail_page.dart';

extension _MediaDetailPlaybackActions on _MediaDetailPageState {
  Future<void> _playInstantMix(MediaDetail album) async {
    if (_isResolvingPlayback || _isStartingPlayback) return;
    final generation = _detailGeneration;
    _updateState(() => _isResolvingPlayback = true);
    try {
      final tracks = await _repository.instantMix(_server, album);
      if (!mounted || generation != _detailGeneration) return;
      if (tracks.isEmpty) {
        _showError('服务器没有返回可播放的相似曲目');
        return;
      }
      await _startPlayback(
        album,
        tracks.first,
        fromBeginning: true,
        subtitleSelectionDisabled: false,
        playbackQueue: tracks,
      );
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
    } on TimeoutException {
      if (mounted) _showError('请求相似曲目超时');
    } on http.ClientException {
      if (mounted) _showError('无法连接到服务器');
    } finally {
      if (mounted) _updateState(() => _isResolvingPlayback = false);
    }
  }

  Future<void> _playEpisode(
    MediaDetail detail,
    MediaItem episode, {
    List<MediaItem>? playbackQueue,
  }) {
    return _startPlayback(
      detail,
      episode,
      playbackQueue: playbackQueue,
      fromBeginning: false,
      audioStreamIndex: null,
      subtitleStreamIndex: null,
      secondarySubtitleStreamIndex: null,
      subtitleSelectionDisabled: false,
    );
  }

  void _openChild(MediaItem item, {List<MediaItem>? playbackQueue}) {
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: _server,
        item: item,
        playbackQueue: playbackQueue ?? const [],
      ),
    );
  }

  void _selectEpisodeInPlace(
    MediaItem episode, {
    required List<MediaItem> playbackQueue,
  }) {
    if (episode.id == _activeItem.id) return;
    final generation = ++_detailGeneration;
    _similarItems?.dispose();
    _otherSourceSearchKey = null;
    _otherSourceSearchResult = null;
    _otherSourceSearchError = null;
    unawaited(_otherSourceSearchSubscription?.cancel());
    _otherSourceSearchSubscription = null;
    _updateState(() {
      _activeItem = episode;
      _episodeQueue = playbackQueue;
      _baseDetail = null;
      _hierarchy = null;
      _hierarchyDetail = null;
      _seriesContextRequest = null;
      _seriesContextDetail = null;
      _seriesContinueEpisodes = null;
      _seriesContinueEpisodesKey = null;
      _similarItems = null;
      _ancestors = null;
      _localExtras = null;
      _selectedMediaSourceId = null;
      _selectedAudioStreamIndex = null;
      _selectedSubtitleStreamIndex = null;
      _selectedSecondarySubtitleStreamIndex = null;
      _subtitleSelectionDisabled = false;
      _audioSelectionOverridden = false;
      _subtitleSelectionOverridden = false;
      _subtitleSelectionUsesServerDefault = false;
      _secondarySubtitleSelectionOverridden = false;
      _isFavorite = episode.isFavorite;
      _playedOverride = null;
      _resumeHidden = false;
      _offlineDownload = null;
      _detail = _loadDetail(generation: generation);
    });
    unawaited(_loadOfflineDownload());
  }

  void _openPerson(MediaPerson person) {
    if (!person.hasId) return;
    Navigator.of(context).push(
      CoveRoute<void>(
        settings: const RouteSettings(name: '/person'),
        preference: widget.preferences.motionPreference,
        pageTransition: widget.preferences.pageTransition,
        builder: (_) => PersonPage(
          server: _server,
          person: person,
          repository: _repository,
          tmdbClient: _tmdbClient,
          onOpen: (item) => _openChild(item),
        ),
      ),
    );
  }

  Future<void> _play(MediaDetail detail, {required bool fromBeginning}) async {
    if (_isStartingPlayback || _isResolvingPlayback) return;
    _updateState(() => _isResolvingPlayback = true);
    try {
      final item = await _resolvePlaybackItem(detail);
      if (!mounted) return;
      if (item == null) {
        _showError('此剧集没有可播放的单集');
        return;
      }
      final savedSelection = widget.preferences.playbackSelection(
        _server.id,
        _server.userId,
        item.id,
        seriesId: item.seriesId ?? detail.seriesId,
      );
      final savedSource = savedSelection.sourceDefault == true
          ? null
          : _sourceForFingerprint(detail.mediaVersions, savedSelection.source);
      final selectedSource =
          detail.mediaVersions
              .where((source) => source.id == _selectedMediaSourceId)
              .firstOrNull ??
          savedSource ??
          detail.mediaVersions.firstOrNull;
      final savedAudio = _trackForFingerprint(
        selectedSource?.audioTracks ?? const [],
        savedSelection.audio,
      );
      final savedSubtitle = _trackForFingerprint(
        selectedSource?.subtitleTracks ?? const [],
        _subtitleSelectionOverridden ? null : savedSelection.primarySubtitle,
      );
      final savedSecondarySubtitle = _trackForFingerprint(
        selectedSource?.subtitleTracks ?? const [],
        _subtitleSelectionOverridden ? null : savedSelection.secondarySubtitle,
      );
      final subtitleDisabled =
          _subtitleSelectionDisabled ||
          (!_subtitleSelectionOverridden &&
              savedSelection.subtitlesDisabled == true);
      await _startPlayback(
        detail,
        item,
        fromBeginning: fromBeginning,
        mediaSourceId: _selectedMediaSourceId,
        audioStreamIndex:
            _audioSelectionOverridden && _selectedAudioStreamIndex == null
            ? null
            : _selectedAudioStreamIndex ??
                  (savedSelection.audioDefault == true
                      ? null
                      : savedAudio?.index ??
                            selectedSource?.audioTracks
                                .where((track) => track.isDefault)
                                .firstOrNull
                                ?.index),
        subtitleStreamIndex: subtitleDisabled
            ? null
            : (!_subtitleSelectionOverridden &&
                  savedSelection.primarySubtitleDefault == true)
            ? null
            : _selectedSubtitleStreamIndex ??
                  savedSubtitle?.index ??
                  selectedSource?.subtitleTracks
                      .where((track) => track.isDefault)
                      .firstOrNull
                      ?.index,
        secondarySubtitleStreamIndex:
            _secondarySubtitleSelectionOverridden &&
                _selectedSecondarySubtitleStreamIndex == null
            ? null
            : _selectedSecondarySubtitleStreamIndex ??
                  (savedSelection.secondarySubtitleDisabled == true
                      ? null
                      : savedSecondarySubtitle?.index),
        subtitleSelectionDisabled: subtitleDisabled,
        savedMaxBitrateMbps: savedSelection.maxStreamingBitrateMbps,
      );
    } on MediaServerException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) _updateState(() => _isResolvingPlayback = false);
    }
  }

  Future<MediaItem?> _resolvePlaybackItem(MediaDetail detail) async {
    if (detail.isPlayable) return detail;
    final existing = detail.playableChildren;
    if (existing.isNotEmpty) {
      return MediaDetail.lastWatchedEpisodeFor(existing) ?? existing.first;
    }
    if (!detail.isSeries && !detail.isSeason) return detail.playableItem;

    final episodes = await _repository.playableEpisodesFor(_server, detail);
    if (episodes.isEmpty) return null;
    if (mounted) {
      _updateState(() {
        _episodeQueue = episodes;
        final hierarchy = _hierarchyDetail;
        if (hierarchy?.id == detail.id) {
          _hierarchyDetail = hierarchy!.withHierarchy(
            children: episodes,
            seasons: hierarchy.seasons,
          );
        }
      });
    }
    return MediaDetail.lastWatchedEpisodeFor(episodes) ?? episodes.first;
  }

  void _recordServerPlayback(Server server) {
    final controller = widget.sessionController;
    if (controller == null) return;
    unawaited(controller.markOpened(server).catchError((_) {}));
  }

  Future<void> _searchOtherSources(MediaDetail detail) async {
    await _showOtherSources(detail, refreshOnOpen: true);
  }

  Future<void> _openCupertinoSources(MediaDetail detail) async {
    await _showOtherSources(detail, refreshOnOpen: false);
  }

  Future<void> _showOtherSources(
    MediaDetail detail, {
    required bool refreshOnOpen,
  }) async {
    if (_isStartingPlayback) return;
    final servers = _otherSourceServers();
    final item = detail.playableItem ?? detail;
    final terms = _otherSourceTerms(detail, item);
    final canRefresh = servers.isNotEmpty && terms.isNotEmpty;
    final selection =
        await showCoveAdaptiveSheet<_OtherPlaybackSourceSelection>(
          context,
          barrierLabel: context.l10n.text('关闭其他播放源'),
          builder: (context) => _OtherPlaybackSourceSheet(
            showBadges: widget.preferences.playerUiPreferences.resourceBadges,
            useCupertinoStyle:
                CoveDesignSystemScope.of(this.context) ==
                CoveInterfaceStyle.cupertino,
            selectedServerId: _server.id,
            selectedMediaSourceId:
                _selectedMediaSourceId ?? detail.mediaVersions.firstOrNull?.id,
            initialResult: _otherSourceSearchResult,
            pinnedSources: [
              OtherPlaybackSource(
                server: _server,
                item: item,
                mediaSources: detail.mediaVersions,
              ),
            ],
            refreshOnOpen: refreshOnOpen && canRefresh,
            onRefresh: canRefresh
                ? () => _repository.searchOtherPlaybackSources(
                    servers,
                    reference: item,
                    titleTerms: terms,
                  )
                : null,
          ),
        );
    if (!mounted || selection == null) return;
    if (selection.entry.server.id == _server.id &&
        selection.entry.item.id == item.id &&
        selection.mediaSource != null) {
      _selectVersion(selection.mediaSource!);
      return;
    }
    await _openOtherSource(selection);
  }

  void _clearOtherSourceSearch() {
    _otherSourceSearchGeneration++;
    _otherSourceSearchKey = null;
    _otherSourceSearchResult = null;
    _otherSourceSearchError = null;
    final subscription = _otherSourceSearchSubscription;
    _otherSourceSearchSubscription = null;
    unawaited(subscription?.cancel());
  }

  void _startOtherSourceSearch(MediaDetail detail) {
    final item = detail.playableItem ?? detail;
    if (!item.isPlayable) {
      _clearOtherSourceSearch();
      return;
    }
    final servers = _otherSourceServers();
    final terms = _otherSourceTerms(detail, item);
    if (servers.isEmpty || terms.isEmpty) {
      _clearOtherSourceSearch();
      return;
    }
    final key = [
      _server.id,
      item.id,
      item.parentIndexNumber,
      item.indexNumber,
      ...servers.map((server) => server.id),
      ...terms,
    ].join('\u0000');
    if (_otherSourceSearchKey == key) return;
    _clearOtherSourceSearch();
    _otherSourceSearchKey = key;
    final generation = _otherSourceSearchGeneration;
    final stream = _repository.searchOtherPlaybackSources(
      servers,
      reference: item,
      titleTerms: terms,
    );
    _otherSourceSearchSubscription = stream.listen(
      (result) {
        if (!mounted ||
            _otherSourceSearchKey != key ||
            _otherSourceSearchGeneration != generation) {
          return;
        }
        _updateState(() {
          _otherSourceSearchResult = result;
          _otherSourceSearchError = null;
        });
      },
      onError: (Object error) {
        if (!mounted ||
            _otherSourceSearchKey != key ||
            _otherSourceSearchGeneration != generation) {
          return;
        }
        _updateState(() => _otherSourceSearchError = error);
      },
    );
  }

  List<Server> _otherSourceServers() {
    final servers = <String, Server>{};
    for (final server in [
      _server,
      ...widget.sessionController?.servers ?? const <Server>[],
    ]) {
      if (server.id.trim().isNotEmpty && server.token.trim().isNotEmpty) {
        servers[server.id] = server;
      }
    }
    return servers.values.toList(growable: false);
  }

  Set<String> _otherSourceTerms(MediaDetail detail, MediaItem item) =>
      item.type == 'Episode'
      ? <String>{
          if (item.seriesName?.trim().isNotEmpty == true) item.seriesName!,
        }
      : <String>{
          item.name,
          if (detail.originalTitle?.trim().isNotEmpty == true)
            detail.originalTitle!,
        };

  Future<void> _openOtherSource(_OtherPlaybackSourceSelection selection) async {
    if (!mounted) return;
    await Navigator.of(context).pushReplacementNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: selection.entry.server,
        item: selection.entry.item,
        initialMediaSourceId: selection.mediaSource?.id,
      ),
    );
  }

  void _selectVersion(PlaybackMediaSource version) => _updateState(() {
    _selectedMediaSourceId = version.id;
    _selectedAudioStreamIndex = null;
    _selectedSubtitleStreamIndex = null;
    _selectedSecondarySubtitleStreamIndex = null;
    _subtitleSelectionDisabled = false;
    _audioSelectionOverridden = false;
    _subtitleSelectionOverridden = false;
    _subtitleSelectionUsesServerDefault = false;
    _secondarySubtitleSelectionOverridden = false;
  });

  void _selectAudioTrack(PlaybackMediaStream? track) => _updateState(() {
    _selectedAudioStreamIndex = track?.index;
    _audioSelectionOverridden = true;
  });

  void _selectSubtitleTrack(PlaybackMediaStream? track) => _updateState(() {
    _selectedSubtitleStreamIndex = track?.index;
    _subtitleSelectionDisabled = false;
    _subtitleSelectionOverridden = true;
    _subtitleSelectionUsesServerDefault = false;
    if (track != null && track.index == _selectedSecondarySubtitleStreamIndex) {
      _selectedSecondarySubtitleStreamIndex = null;
    }
  });

  void _useServerDefaultSubtitle() => _updateState(() {
    _selectedSubtitleStreamIndex = null;
    _selectedSecondarySubtitleStreamIndex = null;
    _subtitleSelectionDisabled = false;
    _subtitleSelectionOverridden = true;
    _subtitleSelectionUsesServerDefault = true;
    _secondarySubtitleSelectionOverridden = true;
  });

  void _disableSubtitle() => _updateState(() {
    _selectedSubtitleStreamIndex = null;
    _selectedSecondarySubtitleStreamIndex = null;
    _subtitleSelectionDisabled = true;
    _subtitleSelectionOverridden = true;
    _subtitleSelectionUsesServerDefault = false;
    _secondarySubtitleSelectionOverridden = true;
  });

  void _selectSecondarySubtitleTrack(PlaybackMediaStream? track) =>
      _updateState(() {
        _selectedSecondarySubtitleStreamIndex = track?.index;
        _secondarySubtitleSelectionOverridden = true;
      });

  Future<void> _startPlayback(
    MediaDetail detail,
    MediaItem item, {
    Server? playbackServer,
    required bool fromBeginning,
    String? mediaSourceId,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    int? secondarySubtitleStreamIndex,
    required bool subtitleSelectionDisabled,
    int? savedMaxBitrateMbps,
    List<MediaItem>? playbackQueue,
  }) async {
    if (_isStartingPlayback) return;
    final targetServer = playbackServer ?? _server;
    _updateState(() => _isStartingPlayback = true);
    try {
      final explicitQueue = playbackQueue
          ?.where((entry) => entry.isPlayable)
          .toList(growable: false);
      var opened = false;
      await startServerMediaPlayback(
        context,
        repository: _repository,
        preferences: widget.preferences,
        targetServer: targetServer,
        item: item,
        series: targetServer.id == _server.id
            ? (detail.isSeries ? detail : _seriesContextDetail)
            : null,
        fromBeginning: fromBeginning,
        mediaSourceId: mediaSourceId,
        audioStreamIndex: audioStreamIndex,
        subtitleStreamIndex: subtitleStreamIndex,
        secondarySubtitleStreamIndex: secondarySubtitleStreamIndex,
        subtitleSelectionDisabled: subtitleSelectionDisabled,
        savedMaxBitrateMbps: savedMaxBitrateMbps,
        resolveQueue: () async => targetServer.id == _server.id
            ? explicitQueue != null &&
                      explicitQueue.any((entry) => entry.id == item.id)
                  ? explicitQueue
                  : _playbackQueueFor(detail, item)
            : [item],
        onError: _showError,
        onNegotiated: (target) {
          opened = true;
          _rememberExplicitPlaybackSelection(
            item,
            target,
            server: targetServer,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex,
            secondarySubtitleStreamIndex: secondarySubtitleStreamIndex,
            subtitleSelectionDisabled: subtitleSelectionDisabled,
          );
          _recordServerPlayback(targetServer);
        },
      );
      if (opened && mounted && targetServer.id == _server.id && item.id == _activeItem.id) {
        if (_activeItem.externalProgress) {
          try {
            final items = await _repository.resumeItems(_server);
            if (!mounted || _activeItem.id != item.id) return;
            _activeItem = items.where((entry) => entry.id == item.id).firstOrNull ?? _baseDetail ?? detail;
          } on Object {
            if (mounted) _showError('无法刷新外部续播位置');
            return;
          }
        }
        _reload();
      }
    } finally {
      if (mounted) _updateState(() => _isStartingPlayback = false);
    }
  }

  void _rememberExplicitPlaybackSelection(
    MediaItem item,
    PlaybackTarget target, {
    Server? server,
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
    required int? secondarySubtitleStreamIndex,
    required bool subtitleSelectionDisabled,
  }) {
    final targetServer = server ?? _server;
    if (targetServer.id != _server.id) return;
    if (_audioSelectionOverridden) {
      final stream = target.audioStreams
          .where((candidate) => candidate.index == audioStreamIndex)
          .firstOrNull;
      unawaited(
        _rememberPlaybackSelection(
          item,
          stream == null
              ? const PlaybackSelectionPreference(audioDefault: true)
              : PlaybackSelectionPreference(audio: _trackFingerprint(stream)),
          server: targetServer,
        ),
      );
    }
    if (_subtitleSelectionOverridden) {
      final primary = target.subtitleStreams
          .where((candidate) => candidate.index == subtitleStreamIndex)
          .firstOrNull;
      final preference = _subtitleSelectionUsesServerDefault
          ? const PlaybackSelectionPreference(primarySubtitleDefault: true)
          : subtitleSelectionDisabled
          ? const PlaybackSelectionPreference(subtitlesDisabled: true)
          : PlaybackSelectionPreference(
              primarySubtitle: primary == null
                  ? null
                  : _trackFingerprint(primary),
            );
      if (!preference.isEmpty) {
        unawaited(
          _rememberPlaybackSelection(item, preference, server: targetServer),
        );
      }
    }
    if (_secondarySubtitleSelectionOverridden) {
      final secondary = target.subtitleStreams
          .where((candidate) => candidate.index == secondarySubtitleStreamIndex)
          .firstOrNull;
      unawaited(
        _rememberPlaybackSelection(
          item,
          secondary == null
              ? const PlaybackSelectionPreference(
                  secondarySubtitleDisabled: true,
                )
              : PlaybackSelectionPreference(
                  secondarySubtitle: _trackFingerprint(secondary),
                ),
          server: targetServer,
        ),
      );
    }
  }

  Future<void> _rememberPlaybackSelection(
    MediaItem item,
    PlaybackSelectionPreference preference, {
    Server? server,
  }) async {
    final targetServer = server ?? _server;
    if (preference.isEmpty ||
        targetServer.id.trim().isEmpty ||
        targetServer.userId.trim().isEmpty) {
      return;
    }
    await widget.preferences.updatePlaybackSelection(
      targetServer.id,
      targetServer.userId,
      PlaybackSelectionScope.item,
      preference,
      scopeId: item.id,
    );
    final seriesId = item.seriesId?.trim();
    await widget.preferences.updatePlaybackSelection(
      targetServer.id,
      targetServer.userId,
      seriesId == null || seriesId.isEmpty
          ? PlaybackSelectionScope.account
          : PlaybackSelectionScope.series,
      preference,
      scopeId: seriesId == null || seriesId.isEmpty ? null : seriesId,
    );
  }

  PlaybackTrackFingerprint _trackFingerprint(MediaStream stream) =>
      PlaybackTrackFingerprint(
        type: stream.type.toLowerCase() == 'audio' ? 'audio' : 'subtitle',
        label: stream.label,
        language: stream.language,
        codec: stream.codec,
        channelLayout: stream.channelLayout,
        isExternal: stream.isExternal,
        isForced: stream.isForced,
      );

  List<MediaItem> _playbackQueueFor(MediaDetail detail, MediaItem item) {
    final routedQueue = _episodeQueue
        .where((entry) => entry.isPlayable)
        .toList(growable: false);
    if (routedQueue.any((entry) => entry.id == item.id)) {
      return routedQueue;
    }
    final detailQueue = detail.playableChildren;
    if (detailQueue.any((entry) => entry.id == item.id)) return detailQueue;
    return [item];
  }
}

PlaybackMediaSource? _sourceForFingerprint(
  Iterable<PlaybackMediaSource> sources,
  PlaybackSourceFingerprint? fingerprint,
) {
  if (fingerprint == null || fingerprint.isEmpty) return null;
  PlaybackMediaSource? result;
  var score = 0;
  for (final source in sources) {
    final candidateScore = fingerprint.matchScore(
      source.selectionFingerprint,
    );
    if (candidateScore > score) {
      result = source;
      score = candidateScore;
    }
  }
  return result;
}

PlaybackMediaStream? _trackForFingerprint(
  Iterable<PlaybackMediaStream> tracks,
  PlaybackTrackFingerprint? fingerprint,
) {
  if (fingerprint == null || fingerprint.isEmpty) return null;
  PlaybackMediaStream? result;
  var score = 0;
  for (final track in tracks) {
    final candidateScore = fingerprint.matchScore(track.selectionFingerprint);
    if (candidateScore > score) {
      result = track;
      score = candidateScore;
    }
  }
  return result;
}

Future<void> resumeServerMedia(
  BuildContext context, {
  required AppPreferences preferences,
  required SessionController session,
  required Server server,
  required MediaItem item,
}) async {
  final repository = MediaServerRepository();
  void report(String message) {
    if (!context.mounted) return;
    showCoveFeedback(context, context.l10n.text(message), severity: CoveFeedbackSeverity.error);
  }

  try {
    // 部分 Emby 服务器的续播列表缺少进度和版本信息。
    final detail = await repository.detail(
      server,
      item.id,
      versionPreference: preferences.playbackVersionPreference,
    );
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;
    final saved = preferences.playbackSelection(
      server.id,
      server.userId,
      item.id,
      seriesId: detail.seriesId ?? item.seriesId,
    );
    final version = saved.sourceDefault == true
        ? null
        : _sourceForFingerprint(detail.mediaVersions, saved.source);
    final source = version ?? detail.mediaVersions.firstOrNull;
    final subtitles = source?.subtitleTracks ?? const <PlaybackMediaStream>[];
    await startServerMediaPlayback(
      context,
      repository: repository,
      preferences: preferences,
      targetServer: server,
      item: (item.externalProgress || detail.resumeTicks == null) &&
              incomingWins(detail, item.lastPlayedAt) &&
              (detail.runtimeTicks == null || item.runtimeTicks == null || compatibleRuntime(detail.runtimeTicks, item.runtimeTicks))
          ? item : detail,
      mediaSourceId: null,
      audioStreamIndex: saved.audioDefault == true
          ? null
          : _trackForFingerprint(source?.audioTracks ?? const [], saved.audio)?.index,
      subtitleStreamIndex: saved.primarySubtitleDefault == true || saved.subtitlesDisabled == true
          ? null
          : _trackForFingerprint(subtitles, saved.primarySubtitle)?.index,
      secondarySubtitleStreamIndex: saved.secondarySubtitleDisabled == true
          ? null
          : _trackForFingerprint(subtitles, saved.secondarySubtitle)?.index,
      subtitleSelectionDisabled: saved.subtitlesDisabled == true,
      savedMaxBitrateMbps: saved.maxStreamingBitrateMbps,
      resolveQueue: () async {
        try {
          final queue = await repository.episodeQueue(server, detail);
          if (queue.any((entry) => entry.id == item.id)) return queue;
        } on MediaServerException {
          // 分集列表不可用时仍可播放已协商成功的本集。
          report('无法加载分集列表，仅播放当前集');
        }
        return [detail];
      },
      onNegotiated: (_) => unawaited(session.markOpened(server)),
      onError: report,
    );
  } on MediaServerException catch (error) {
    report(error.message);
  } on http.ClientException {
    report('无法连接到服务器');
  } on TimeoutException {
    report('连接服务器超时，请重试。');
  } finally {
    repository.dispose();
  }
}

Future<void> startServerMediaPlayback(
  BuildContext context, {
  required MediaServerRepository repository,
  required AppPreferences preferences,
  required Server targetServer,
  required MediaItem item,
  required Future<List<MediaItem>> Function() resolveQueue,
  required ValueChanged<String> onError,
  ValueChanged<PlaybackTarget>? onNegotiated,
  MediaDetail? series,
  bool fromBeginning = false,
  String? mediaSourceId,
  int? audioStreamIndex,
  int? subtitleStreamIndex,
  int? secondarySubtitleStreamIndex,
  bool subtitleSelectionDisabled = false,
  int? savedMaxBitrateMbps,
}) async {
  try {
    final remembered = preferences.playbackSelection(targetServer.id,targetServer.userId,
        item.id,seriesId:item.seriesId);
    savedMaxBitrateMbps ??= remembered.maxStreamingBitrateMbps;
    if (subtitleStreamIndex == null && remembered.subtitlesDisabled == true) {
      subtitleSelectionDisabled = true;
    }
    final preferredVersion = mediaSourceId == null && remembered.sourceDefault != true
        ? remembered.source : null;
    final simklPlayback = await resolveSimklPlayback(
      context: context,
      simkl: preferences.simkl,
      repository: repository,
      server: targetServer,
      item: item,
      series: series,
      serverPosition: fromBeginning ? Duration.zero : _resumePositionFor(item),
      fromBeginning: fromBeginning,
    );
    if (!context.mounted || simklPlayback == null) return;
    final offlineDownloadId = OfflineDownloads.idFor(targetServer.id, item.id);
    var offlineCacheId = offlineDownloadId;
    late final PlaybackTarget target;
    int? sessionMaxBitrateMbps = savedMaxBitrateMbps == 0
        ? null
        : savedMaxBitrateMbps;
    var isOfflineFallback = false;
    final requestedEngine = preferences.playerEngine;
    String? initialEngineReason;
    var playbackEngine = requestedEngine;
    Future<PlaybackTarget> negotiate(
      PlayerEnginePreference engine, {
      int? maxBitrateMbps,
    }) => repository.playbackTarget(
      targetServer,
      item.id,
      preferences: preferences.playbackPreferences(),
      runtime: resolveCurrentPlaybackRuntime(engine).runtime,
      mediaSourceFingerprint: preferredVersion,
      maxStreamingBitrateMbps: maxBitrateMbps,
      mediaSourceId: mediaSourceId,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
      startPosition: simklPlayback.position,
    );
    try {
      try {
        target = await negotiate(
          playbackEngine,
          maxBitrateMbps: sessionMaxBitrateMbps,
        );
      } on PlaybackBitrateLimitException catch (error) {
        if (!context.mounted) return;
        final sourceMbps = (error.sourceBitrate / 1000000).toStringAsFixed(1);
        final limitMbps = (error.limit / 1000000).toStringAsFixed(0);
        final confirmed = await showCoveConfirmationDialog(
          context,
          title: context.l10n.text('以原码率播放？'),
          message: context.l10n
              .text(
                '媒体码率约 {source} Mbps，超过当前 {limit} Mbps 上限。服务器没有提供转码流；继续播放可能增加移动流量消耗。',
              )
              .replaceAll('{source}', sourceMbps)
              .replaceAll('{limit}', limitMbps),
          confirmLabel: context.l10n.text('仅本次直流播放'),
        );
        if (!confirmed || !context.mounted) return;
        sessionMaxBitrateMbps = (error.sourceBitrate / 1000000).ceil() + 1;
        target = await negotiate(
          playbackEngine,
          maxBitrateMbps: sessionMaxBitrateMbps,
        );
      } on PlaybackException catch (error) {
        if (playbackEngine == PlayerEnginePreference.mpv ||
            (defaultTargetPlatform != TargetPlatform.android &&
                defaultTargetPlatform != TargetPlatform.windows) ||
            kIsWeb ||
            error.message != '当前媒体格式不受支持，服务器也没有提供转码流') {
          rethrow;
        }
        playbackEngine = PlayerEnginePreference.mpv;
        initialEngineReason = 'negotiation_fallback';
        target = await negotiate(
          playbackEngine,
          maxBitrateMbps: sessionMaxBitrateMbps,
        );
      }
    } on http.RequestAbortedException {
      if (context.mounted) onError('播放请求已取消，请重试。');
      return;
    } on Object catch (error) {
      final isTransportFailure =
          error is http.ClientException ||
          error is TimeoutException ||
          (error is MediaServerException && error.isTransportFailure);
      if (!isTransportFailure) rethrow;
      if (item.isChannel || !OfflinePlaybackFallback.canUse(
        platform: defaultTargetPlatform,
        mediaSourceId: mediaSourceId,
      )) {
        rethrow;
      }
      var source = await OfflineDownloads.completedSource(offlineCacheId);
      if (source == null && item.isAudio) {
        offlineCacheId = OfflineDownloads.musicCacheIdFor(
          targetServer.id,
          item.id,
        );
        source = await OfflineDownloads.completedSource(offlineCacheId);
      }
      if (source == null) rethrow;
      isOfflineFallback = true;
      target = PlaybackTarget(
        itemId: item.id,
        mediaSourceId: '',
        playSessionId: 'offline-$offlineCacheId',
        playMethod: 'DirectPlay',
        source: source,
        headers: const {},
        externalSubtitles: const [],
        resumePosition:
            await OfflinePlaybackProgress.shared.resumePosition(targetServer, item) ??
            simklPlayback.position ??
            _resumePositionFor(item),
      );
    }
    if (!context.mounted) return;
    if (!isOfflineFallback) {
      final selected = target.mediaSources.where((source) => source.id == target.mediaSourceId).firstOrNull;
      if (selected != null) {
        audioStreamIndex ??= _trackForFingerprint(selected.audioTracks,remembered.audio)?.index;
        subtitleStreamIndex ??= _trackForFingerprint(selected.subtitleTracks,remembered.primarySubtitle)?.index;
        secondarySubtitleStreamIndex ??= _trackForFingerprint(selected.subtitleTracks,remembered.secondarySubtitle)?.index;
      }
    }
    final resolvedTarget = item.isChannel
        ? target.copyWith(isLive: true, resumePosition: Duration.zero)
        : fromBeginning
        ? target.copyWith(resumePosition: Duration.zero)
        : target;
    final effectiveSubtitleStreamIndex = subtitleSelectionDisabled
        ? null
        : subtitleStreamIndex ??
              resolvedTarget.subtitleStreams
                  .where((stream) => stream.isDefault)
                  .map((stream) => stream.index)
                  .firstOrNull;
    final burnedSubtitleStreamIndex = resolvedTarget.burnedSubtitleStreamIndex(
      effectiveSubtitleStreamIndex,
      PlaybackSubtitleMode.automatic,
      subtitlesDisabled: subtitleSelectionDisabled,
    );
    final artworkServer = resolvedTarget.reportServerUrl.trim().isEmpty
        ? targetServer
        : targetServer.copyWith(url: resolvedTarget.reportServerUrl);
    final queue = isOfflineFallback ? [item] : await resolveQueue();
    if (!context.mounted) return;
    onNegotiated?.call(resolvedTarget);
    await Navigator.of(context, rootNavigator: true).pushNamed(
      AppRoutes.player,
      arguments: PlayerRouteArguments(
        source: PlayerSource(
          url: resolvedTarget.source,
          title: item.title,
          subtitle: _episodeSubtitle(context, item, queue),
          artworkUri: MediaImageRequest.primary(
            artworkServer,
            item,
            role: MediaImageRole.detailHero,
            quality: ImageQuality.standard,
          ).uri,
          headers: resolvedTarget.headers,
          mediaHeaders: resolvedTarget.mediaHeaders,
          offlineCacheKey: isOfflineFallback ? offlineCacheId : null,
          offlineOnly: isOfflineFallback,
          externalSubtitles: resolvedTarget.externalSubtitles
              .followedBy([
                if (effectiveSubtitleStreamIndex != null &&
                    resolvedTarget.subtitleStreams.any(
                      (stream) =>
                          stream.index == effectiveSubtitleStreamIndex &&
                          isTextSubtitleCodec(
                            resolvedTarget
                                .subtitleDeliveryUrls[effectiveSubtitleStreamIndex]
                                ?.codec,
                          ),
                    ))
                  ?resolvedTarget
                      .subtitleDeliveryUrls[effectiveSubtitleStreamIndex],
                if (secondarySubtitleStreamIndex != null)
                  ?resolvedTarget
                      .subtitleDeliveryUrls[secondarySubtitleStreamIndex],
              ])
              .whereType<ExternalSubtitle>()
              .where(
                (subtitle) => subtitle.streamIndex != burnedSubtitleStreamIndex,
              )
              .fold(<String, PlayerSubtitle>{}, (subtitles, subtitle) {
                subtitles[subtitle.url.toString()] = PlayerSubtitle(
                  url: subtitle.url,
                  label: subtitle.label,
                  codec: subtitle.codec,
                  selectedByDefault:
                      !subtitleSelectionDisabled &&
                      subtitle.streamIndex == effectiveSubtitleStreamIndex,
                );
                return subtitles;
              })
              .values
              .toList(growable: false),
        ),
        server: targetServer,
        target: resolvedTarget,
        engine: isOfflineFallback
            ? OfflinePlaybackFallback.engine
            : playbackEngine,
        requestedEngine: requestedEngine,
        initialEngineReason: isOfflineFallback
            ? 'offline_playback'
            : initialEngineReason,
        playbackPreferences: preferences.playbackPreferences(),
        initialMaxStreamingBitrateMbps: sessionMaxBitrateMbps,
        queue: queue,
        queueIndex: queue.indexWhere((child) => child.id == item.id),
        initialAudioStreamIndex: audioStreamIndex,
        initialSubtitleStreamIndex: subtitleStreamIndex,
        subtitleInitiallyDisabled: subtitleSelectionDisabled,
        mediaSourceLocked: mediaSourceId != null,
        mediaItem: item,
        simklPlayback: isOfflineFallback ? null : simklPlayback,
        danmuApiEndpoints: preferences.danmuApiEndpoints,
      ),
    );
    if (!isOfflineFallback && !item.isChannel) {
      MediaChange(targetServer, libraryChanged: false).publish();
    }
  } on MediaServerException catch (error) {
    if (context.mounted) onError(error.message);
  } on PlaybackException catch (error) {
    if (context.mounted) onError(error.message);
  } on http.ClientException {
    if (context.mounted) onError('无法连接到服务器');
  } on TimeoutException {
    if (context.mounted) onError('连接服务器超时，请重试。');
  }
}
