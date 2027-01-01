part of 'player_page.dart';

typedef _DanmakuChoice = ({
  DanmuApiEndpoint endpoint,
  DanmuApiMatchCandidate candidate,
});

typedef _DanmakuLoad = ({
  DanmuApiClient client,
  MediaItem item,
  String serverId,
  String userId,
  String? versionTag,
  bool rememberSources,
  bool forceRematch,
  bool interactive,
  String Function() scopeToken,
  void Function(int) onSeasonRevisionChanged,
  bool Function() ownsLoad,
});

extension _PlayerPageDanmakuMatching on _PlayerPageState {
  Future<void> _loadDanmakuFromApi({
    bool interactive = true,
    bool forceRematch = false,
  }) async {
    final endpoints = widget.danmuApiEndpoints
        .where(
          (endpoint) =>
              endpoint.enabled &&
              (!forceRematch || endpoint.protocol != DanmuApiProtocol.fongmi),
        )
        .toList(growable: false);
    if (endpoints.isEmpty) {
      if (interactive) {
        _showDanmakuFeedback(
          context.l10n.text(
            forceRematch ? '当前启用的弹幕端点不支持重新匹配' : '请先在设置中添加并启用弹幕 API URL',
          ),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    final item = _currentItem;
    if (item == null) {
      if (interactive) {
        _showDanmakuFeedback(
          context.l10n.text('当前媒体缺少弹幕匹配信息'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    if (!mounted) return;
    await _runApiDanmakuLoad(
      item: item,
      endpoints: endpoints,
      interactive: interactive,
      forceRematch: forceRematch,
    );
  }

  Future<void> _runApiDanmakuLoad({
    required MediaItem item,
    required List<DanmuApiEndpoint> endpoints,
    required bool interactive,
    required bool forceRematch,
    _DanmakuChoice? manual,
  }) async {
    final generation = ++_danmakuLoadGeneration;
    final playback = _playbackRuns.snapshot();
    final serverId = _activeServer.id;
    final userId = _activeServer.userId;
    final sourceId = _target.mediaSourceId;
    final versionTag = _danmakuSeasonVersionTag(item);
    var seasonRevision = widget.preferences.danmakuSeasonCacheRevision;
    bool ownsLoad() =>
        mounted &&
        !_isLeaving &&
        generation == _danmakuLoadGeneration &&
        _playbackRuns.isCurrent(playback) &&
        widget.preferences.danmakuSeasonCacheRevision == seasonRevision &&
        _activeServer.id == serverId &&
        _activeServer.userId == userId &&
        _target.mediaSourceId == sourceId &&
        _currentItem?.id == item.id;

    void reportFailure(String message) {
      if (!ownsLoad()) return;
      final text = context.l10n.text(message);
      _updatePlayerState(() {
        _danmakuLoadState = _DanmakuLoadState.failed;
        _danmakuLoadError = text;
      });
      if (interactive) {
        _showDanmakuFeedback(text, severity: CoveFeedbackSeverity.error);
      }
    }

    _updatePlayerState(() {
      _loadingDanmakuFromApi = interactive;
      _danmakuLoadState = _DanmakuLoadState.loading;
      _danmakuLoadError = null;
    });
    final client = DanmuApiClient(isCurrent: ownsLoad);
    try {
      if (forceRematch) {
        late final int revision;
        try {
          revision = await widget.preferences.invalidateDanmakuMatchCache();
        } on Object {
          throw const DanmuApiException('无法更新弹幕缓存状态，请重试');
        }
        seasonRevision = revision;
        if (!mounted || !ownsLoad()) throw const _DanmakuSelectionCanceled();
      }
      final rememberSources =
          widget.preferences.playerUiPreferences.rememberDanmakuSources;
      final _DanmakuLoad load = (
        client: client,
        item: item,
        serverId: serverId,
        userId: userId,
        versionTag: versionTag,
        rememberSources: rememberSources,
        forceRematch: forceRematch,
        interactive: interactive,
        scopeToken: () => jsonEncode([
          userId,
          sourceId,
          versionTag,
          seasonRevision,
          rememberSources,
        ]),
        onSeasonRevisionChanged: (revision) => seasonRevision = revision,
        ownsLoad: ownsLoad,
      );
      final result = await _resolveDanmaku(load, endpoints, manual);
      if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
      await _applyApiDanmakuComments(
        load: load,
        comments: result.comments,
        endpoint: result.endpoint,
        overwriteCache: forceRematch || manual != null,
      );
    } on _DanmakuSelectionCanceled {
      // 手动取消和已过期的请求都由 finally 恢复原来的轨道状态。
    } on DanmuApiException catch (error) {
      reportFailure(error.message);
    } on Object {
      reportFailure('无法从弹幕 API 载入弹幕');
    } finally {
      client.close();
      if (mounted && generation == _danmakuLoadGeneration) {
        _updatePlayerState(() {
          _loadingDanmakuFromApi = false;
          if (_danmakuLoadState == _DanmakuLoadState.loading) {
            _danmakuLoadState = _danmakuCommentCount == 0
                ? _DanmakuLoadState.idle
                : _DanmakuLoadState.loaded;
            _danmakuLoadError = null;
          }
        });
      }
    }
  }

  Future<({DanmuApiEndpoint endpoint, List<DanmakuComment> comments})>
  _resolveDanmaku(
    _DanmakuLoad load,
    List<DanmuApiEndpoint> endpoints,
    _DanmakuChoice? manual,
  ) async {
    var chosen = manual;
    if (chosen == null) {
      final request = DanmuApiRequest.fromMediaItem(
        load.item,
        withYear: widget.preferences.matchDanmakuWithYear,
      );
      if (!load.forceRematch || !load.interactive || endpoints.length == 1) {
        return _matchFromEndpoints(
          load: load,
          endpoints: endpoints,
          request: request,
        );
      }
      chosen = await _pickFromEndpoints(
        load.client,
        endpoints,
        request,
        load.ownsLoad,
      );
    }
    final comments = await _loadAndPersistMatchedCandidate(
      load: load,
      endpoint: chosen.endpoint,
      selected: chosen.candidate,
      source: DanmakuMatchSource.userConfirmed,
    );
    if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
    if (comments.isEmpty) throw const DanmuApiException('未找到可用的弹幕');
    return (endpoint: chosen.endpoint, comments: comments);
  }

  Future<_DanmakuChoice> _pickFromEndpoints(
    DanmuApiClient client,
    List<DanmuApiEndpoint> endpoints,
    DanmuApiRequest request,
    bool Function() ownsLoad,
  ) async {
    final fetched = await Future.wait([
      for (final endpoint in endpoints)
        _fetchEndpointCandidatesForPicker(
          client: client,
          endpoint: endpoint,
          request: request,
        ),
    ]);
    if (!ownsLoad()) throw const _DanmakuSelectionCanceled();
    final combined = [
      for (final entry in fetched)
        for (final candidate in entry.candidates)
          (endpoint: entry.endpoint, candidate: candidate),
    ];
    if (combined.isEmpty) {
      final firstErr = fetched
          .map((entry) => entry.error)
          .whereType<DanmuApiException>()
          .firstOrNull;
      throw firstErr ?? const DanmuApiException('未匹配到对应弹幕');
    }
    final chosen = await _chooseMergedDanmakuCandidate(combined);
    if (chosen == null || !ownsLoad()) {
      throw const _DanmakuSelectionCanceled();
    }
    return chosen;
  }

  Future<({DanmuApiEndpoint endpoint, List<DanmakuComment> comments})>
  _matchFromEndpoints({
    required _DanmakuLoad load,
    required List<DanmuApiEndpoint> endpoints,
    required DanmuApiRequest request,
  }) async {
    final item = load.item;
    final seriesId = item.seriesId?.trim() ?? '';
    final seasonId = item.seasonId?.trim() ?? '';
    var resolvedMemory = load.rememberSources
        ? widget.preferences.danmakuMatchMemory(load.serverId, item.id)
        : null;
    var resolvedRules =
        load.rememberSources &&
            seriesId.isNotEmpty &&
            seasonId.isNotEmpty &&
            load.userId.isNotEmpty
        ? widget.preferences.danmakuSeasonOffsets(
            serverId: load.serverId,
            userId: load.userId,
            seriesId: seriesId,
            seasonId: seasonId,
          )
        : const <DanmakuSeasonOffset>[];
    DanmuApiException? lastError;
    var activeEndpoints = endpoints;
    if (!load.forceRematch &&
        resolvedMemory?.source == DanmakuMatchSource.userConfirmed) {
      final matched = endpoints
          .where((endpoint) => endpoint.baseUrl == resolvedMemory!.endpointUrl)
          .toList();
      if (matched.length == 1) {
        activeEndpoints = matched;
      } else {
        // Fall back to configured enabled endpoints when a remembered endpoint
        // was disabled or removed instead of locking playback out of danmaku.
        resolvedMemory = null;
      }
    } else if (!load.forceRematch && resolvedRules.isNotEmpty) {
      final sources = resolvedRules.map((rule) => rule.endpointUrl).toSet();
      final matched = sources.length == 1
          ? endpoints
                .where((endpoint) => endpoint.baseUrl == sources.single)
                .toList()
          : const <DanmuApiEndpoint>[];
      if (matched.length == 1) {
        activeEndpoints = matched;
      } else {
        resolvedRules = const <DanmakuSeasonOffset>[];
      }
    }
    for (final endpoint in activeEndpoints) {
      if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
      final endpointRules = resolvedRules
          .where((rule) => rule.endpointUrl == endpoint.baseUrl)
          .toList();
      final cached =
          load.forceRematch ||
              resolvedMemory?.source == DanmakuMatchSource.userConfirmed ||
              endpointRules.isNotEmpty
          ? null
          : await DanmakuCacheStore.shared.read(
              serverId: load.serverId,
              mediaId: item.id,
              endpointUrl: endpoint.baseUrl,
              scopeToken: load.scopeToken(),
            );
      if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
      if (cached != null) {
        return (endpoint: endpoint, comments: cached.comments);
      }
      try {
        if (endpoint.protocol == DanmuApiProtocol.fongmi &&
            const DanmakuEpisodeMatcher().isComplexMediaEpisode(item)) {
          throw const DanmuApiException('特别篇或合并集不能自动匹配该弹幕来源');
        }
        final loaded = endpoint.protocol == DanmuApiProtocol.fongmi
            ? await load.client.loadComments(
                endpoint: endpoint,
                request: request,
              )
            : await _loadMatchedDanmaku(
                load: load,
                endpoint: endpoint,
                request: request,
                memory: resolvedMemory,
                seasonRules: endpointRules,
              );
        if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
        if (loaded.isEmpty) {
          lastError = const DanmuApiException('未找到可用的弹幕');
          continue;
        }
        return (endpoint: endpoint, comments: loaded);
      } on _DanmakuSelectionCanceled {
        rethrow;
      } on DanmuApiException catch (error) {
        lastError = error;
      } on Object {
        // A third-party endpoint can return an unexpected payload or fail
        // before the protocol adapter creates a user-facing exception.
        // Keep that failure local so later configured endpoints still run.
        lastError = const DanmuApiException('服务没有返回有效的弹幕响应');
      }
    }
    throw lastError ?? const DanmuApiException('未匹配到对应弹幕');
  }

  Future<
    ({
      DanmuApiEndpoint endpoint,
      List<DanmuApiMatchCandidate> candidates,
      DanmuApiException? error,
    })
  >
  _fetchEndpointCandidatesForPicker({
    required DanmuApiClient client,
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
  }) async {
    try {
      final candidates = await client.matchCandidates(
        endpoint: endpoint,
        request: request,
      );
      return (endpoint: endpoint, candidates: candidates, error: null);
    } on DanmuApiException catch (error) {
      return (
        endpoint: endpoint,
        candidates: const <DanmuApiMatchCandidate>[],
        error: error,
      );
    } on Object {
      return (
        endpoint: endpoint,
        candidates: const <DanmuApiMatchCandidate>[],
        error: const DanmuApiException('服务没有返回有效的弹幕响应'),
      );
    }
  }

  Future<List<DanmakuComment>> _loadMatchedDanmaku({
    required _DanmakuLoad load,
    required DanmuApiEndpoint endpoint,
    required DanmuApiRequest request,
    required DanmakuMatchMemory? memory,
    required List<DanmakuSeasonOffset> seasonRules,
  }) async {
    final item = load.item;
    final remembered = memory;
    var requireSelection = load.forceRematch;
    if (!requireSelection &&
        remembered != null &&
        remembered.endpointUrl == endpoint.baseUrl &&
        remembered.source == DanmakuMatchSource.userConfirmed) {
      final stable = remembered.workEpisode;
      if (remembered.mediaSourceId == null ||
          remembered.userId != load.userId ||
          remembered.mediaSourceId != _target.mediaSourceId ||
          remembered.seasonVersionTag != load.versionTag ||
          stable == null) {
        requireSelection = true;
      } else {
        try {
          return await load.client.loadCommentsForCandidate(
            endpoint: endpoint,
            candidate: DanmuApiMatchCandidate(
              episodeId: remembered.episodeId,
              label: 'remembered',
              workEpisode: stable,
              shift: Duration(milliseconds: remembered.shiftMilliseconds),
            ),
            requireStableUrl: true,
          );
        } on DanmuApiException {
          requireSelection = true;
        }
      }
    }
    if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
    final matcher = const DanmakuEpisodeMatcher();
    requireSelection = requireSelection || matcher.isComplexMediaEpisode(item);
    if (!requireSelection && seasonRules.isNotEmpty) {
      final offsets = seasonRules.map((rule) => rule.episodeOffset).toSet();
      final desired = offsets.length == 1 && item.indexNumber != null
          ? item.indexNumber! + offsets.single
          : 0;
      final candidates = desired > 0 && desired <= 9999
          ? await load.client.searchEpisodeCandidates(
              endpoint: endpoint,
              request: request,
              episode: desired,
            )
          : const <DanmuApiMatchCandidate>[];
      if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
      final result = matcher.inferSeason(
        item: item,
        versionTag: load.versionTag,
        rules: seasonRules,
        candidates: candidates,
      );
      if (result.candidate != null && !result.requiresManual) {
        return load.client.loadCommentsForCandidate(
          endpoint: endpoint,
          candidate: result.candidate!,
          requireStableUrl: true,
        );
      }
      requireSelection = true;
    }
    if (requireSelection && !load.interactive) {
      throw const DanmuApiException('弹幕匹配存在冲突或版本不明，请手动确认');
    }
    final candidates = await load.client.matchCandidates(
      endpoint: endpoint,
      request: request,
    );
    if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
    final inferred = requireSelection
        ? (candidate: null, ambiguous: false)
        : matcher.inferAdjacentResult(
            item: item,
            endpointUrl: endpoint.baseUrl,
            memories:
                widget.preferences.playerUiPreferences.rememberDanmakuSources
                ? widget.preferences.danmakuMatchMemoriesForServer(
                    load.serverId,
                  )
                : const [],
            candidates: candidates,
            userId: load.userId,
            versionTag: load.versionTag,
          );
    late final DanmuApiMatchCandidate? selected;
    late final DanmakuMatchSource source;
    if (requireSelection || inferred.ambiguous) {
      if (!load.interactive) {
        throw const DanmuApiException('弹幕匹配存在冲突，请手动确认');
      }
      selected = await _chooseDanmakuCandidate(
        candidates,
        explicitConfirmation: true,
      );
      source = DanmakuMatchSource.userConfirmed;
    } else if (inferred.candidate != null) {
      selected = inferred.candidate;
      source = DanmakuMatchSource.adjacentInference;
    } else {
      final best = matcher.selectBestAutomaticCandidate(
        request: request,
        candidates: candidates,
      );
      if (best != null) {
        selected = best;
        source = DanmakuMatchSource.automatic;
      } else if (load.interactive) {
        selected = await _chooseDanmakuCandidate(candidates);
        source = DanmakuMatchSource.userConfirmed;
      } else {
        throw const DanmuApiException('未找到可靠的自动弹幕匹配');
      }
    }
    if (selected == null || !load.ownsLoad()) {
      throw const _DanmakuSelectionCanceled();
    }
    return _loadAndPersistMatchedCandidate(
      load: load,
      endpoint: endpoint,
      selected: selected,
      source: source,
    );
  }

  Future<List<DanmakuComment>> _loadAndPersistMatchedCandidate({
    required _DanmakuLoad load,
    required DanmuApiEndpoint endpoint,
    required DanmuApiMatchCandidate selected,
    required DanmakuMatchSource source,
  }) async {
    final item = load.item;
    final versionTag = load.versionTag;
    const matcher = DanmakuEpisodeMatcher();
    final work = selected.workEpisode;
    final candidateEpisode = matcher.candidateEpisodeNumber(selected);
    final seriesId = item.seriesId?.trim() ?? '';
    final seasonId = item.seasonId?.trim() ?? '';
    final endpointSupportsStableUrls =
        endpoint.protocol == DanmuApiProtocol.logVarV2;
    final canRememberSeason =
        source == DanmakuMatchSource.userConfirmed &&
        !matcher.isComplexMediaEpisode(item) &&
        widget.preferences.playerUiPreferences.rememberDanmakuSources &&
        endpointSupportsStableUrls &&
        work != null &&
        versionTag != null &&
        load.serverId.trim().isNotEmpty &&
        load.userId.trim().isNotEmpty &&
        seriesId.isNotEmpty &&
        seasonId.isNotEmpty &&
        (item.parentIndexNumber ?? 0) > 0 &&
        (item.indexNumber ?? 0) > 0 &&
        matcher.candidateSeasonNumber(selected) == item.parentIndexNumber &&
        candidateEpisode != null;
    final useStableUrl =
        endpointSupportsStableUrls &&
        work != null &&
        (source == DanmakuMatchSource.userConfirmed ||
            source == DanmakuMatchSource.adjacentInference);
    final comments = await load.client.loadCommentsForCandidate(
      endpoint: endpoint,
      candidate: selected,
      requireStableUrl: useStableUrl,
    );
    if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
    if (canRememberSeason) {
      final revision = await widget.preferences.setDanmakuSeasonOffset(
        DanmakuSeasonOffset(
          serverId: load.serverId,
          userId: load.userId,
          seriesId: seriesId,
          seasonId: seasonId,
          seasonNumber: item.parentIndexNumber!,
          endpointUrl: endpoint.baseUrl,
          anchorEpisodeUrl: work.episodeUrl.toString(),
          versionTag: versionTag,
          mediaEpisode: item.indexNumber!,
          providerEpisode: candidateEpisode,
        ),
      );
      load.onSeasonRevisionChanged(revision);
      if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
    }
    if (widget.preferences.playerUiPreferences.rememberDanmakuSources) {
      await widget.preferences.setDanmakuMatchMemory(
        load.serverId,
        item.id,
        DanmakuMatchMemory(
          endpointUrl: endpoint.baseUrl,
          episodeId: selected.episodeId,
          seriesId: item.seriesId?.trim(),
          seasonNumber: item.parentIndexNumber,
          episodeNumber: item.indexNumber,
          candidateLabel: selected.label,
          candidateDescription: selected.description,
          candidateAnimeTitle: selected.animeTitle,
          candidateEpisodeNumber: candidateEpisode,
          candidateEpisodeUrl: useStableUrl ? work.episodeUrl.toString() : null,
          mediaSourceId: _target.mediaSourceId.trim().isEmpty
              ? null
              : _target.mediaSourceId,
          userId: load.userId.trim().isEmpty ? null : load.userId,
          seasonId: seasonId.isEmpty ? null : seasonId,
          seasonVersionTag: versionTag,
          shiftMilliseconds: selected.shift.inMilliseconds,
          source: source,
        ),
      );
    }
    return comments;
  }

  Future<_DanmakuChoice?> _chooseMergedDanmakuCandidate(
    List<_DanmakuChoice> entries,
  ) => showCoveAdaptiveSheet<_DanmakuChoice>(
    _playerModalContext,
    interfaceStyle: _playerModalStyle(context),
    builder: (sheetContext) => _PlayerOverlayPanel(
      title: context.l10n.text('选择弹幕'),
      subtitle: context.l10n.format('找到 {count} 个匹配结果', {
        'count': entries.length,
      }),
      children: [
        for (final entry in entries)
          _PlayerOverlayPanelAction(
            icon: Icons.subtitles_outlined,
            label: entry.candidate.label,
            detail: [
              entry.endpoint.displayName,
              if (entry.candidate.description != null)
                entry.candidate.description!,
            ].join(' · '),
            onTap: () => Navigator.of(sheetContext).pop(entry),
          ),
      ],
    ),
  );

  Future<DanmuApiMatchCandidate?> _chooseDanmakuCandidate(
    List<DanmuApiMatchCandidate> candidates, {
    bool explicitConfirmation = false,
  }) => showCoveAdaptiveSheet<DanmuApiMatchCandidate>(
    _playerModalContext,
    interfaceStyle: _playerModalStyle(context),
    builder: (sheetContext) => _PlayerOverlayPanel(
      title: context.l10n.text('选择弹幕'),
      subtitle: explicitConfirmation
          ? context.l10n.text('请选择并确认当前剧集')
          : context.l10n.format('找到 {count} 个匹配结果', {
              'count': candidates.length,
            }),
      children: [
        for (final candidate in candidates)
          _PlayerOverlayPanelAction(
            icon: Icons.subtitles_outlined,
            label: candidate.label,
            detail: candidate.description,
            onTap: () => Navigator.of(sheetContext).pop(candidate),
          ),
      ],
    ),
  );

  Future<void> _applyApiDanmakuComments({
    required _DanmakuLoad load,
    required List<DanmakuComment> comments,
    required DanmuApiEndpoint endpoint,
    required bool overwriteCache,
  }) async {
    final item = load.item;
    final scopeToken = load.scopeToken();
    Future<void> updateCache() async {
      try {
        if (overwriteCache) {
          await DanmakuCacheStore.shared.remove(
            serverId: load.serverId,
            mediaId: item.id,
            endpointUrl: endpoint.baseUrl,
          );
          if (!load.ownsLoad()) return;
        }
        await DanmakuCacheStore.shared.write(
          serverId: load.serverId,
          mediaId: item.id,
          endpointUrl: endpoint.baseUrl,
          comments: comments,
          scopeToken: scopeToken,
        );
      } on Object catch (error) {
        // 缓存失败不影响已经取得的弹幕，诊断中不记录服务地址或响应内容。
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.playback,
          event: 'danmaku_cache_update_failed',
          fields: {'error_type': error.runtimeType.toString()},
        );
      }
    }

    if (overwriteCache) {
      await updateCache();
    } else {
      unawaited(updateCache());
    }
    if (!load.ownsLoad()) throw const _DanmakuSelectionCanceled();
    final previous = _danmakuTracks
        .where((track) => track.id == _apiDanmakuTrackId)
        .firstOrNull;
    _updatePlayerState(() {
      _danmakuTracks = _replaceDanmakuTrack(
        DanmakuTrack(
          id: _apiDanmakuTrackId,
          label: endpoint.displayName,
          source: DanmakuSource.provider,
          comments: comments,
          enabled:
              previous?.enabled ??
              !_rememberedDisabledDanmakuTracks.contains(_apiDanmakuTrackId),
          removable: true,
          timeOffsetMilliseconds:
              previous?.timeOffsetMilliseconds ??
              _savedDanmakuTrackOffset(_apiDanmakuTrackId),
        ),
      );
      if (load.interactive) _sessionDanmakuEnabled = true;
      _danmakuLoadState = _DanmakuLoadState.loaded;
      _danmakuLoadError = null;
    });
    if (load.interactive && mounted) {
      _showDanmakuFeedback(
        context.l10n.format('已从 {name} 载入 {count} 条弹幕', {
          'name': endpoint.displayName,
          'count': comments.length,
        }),
        severity: CoveFeedbackSeverity.success,
      );
    }
  }
}
