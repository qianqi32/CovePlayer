part of 'media_detail_page.dart';

extension _MediaDetailEpisodes on _DetailContentState {
  Widget _cupertinoDetailSectionTitle(BuildContext context, String title) =>
      Text(
        context.l10n.text(title),
        style: CoveCupertinoTypography.sectionTitle(context),
      );

  Widget _cupertinoEpisodeSection(BuildContext context, MediaDetail detail) {
    final seasons = detail.seasons;
    if (seasons.isEmpty) {
      if (detail.children.isEmpty) return const SizedBox.shrink();
      return _cupertinoEpisodeBrowser(
        context,
        title: detail.name,
        episodes: detail.children,
      );
    }
    final selectedSeason = seasons
        .where((season) => season.id == _cupertinoSelectedSeasonId)
        .firstOrNull;
    final request = _cupertinoSeasonEpisodes;
    if (selectedSeason == null || request == null) {
      return const CupertinoEpisodeSkeleton(includeHeader: true);
    }
    return FutureBuilder<List<MediaItem>>(
      future: request,
      builder: (context, snapshot) {
        final episodes = snapshot.data ?? const <MediaItem>[];
        return _cupertinoEpisodeBrowser(
          context,
          title: selectedSeason.name,
          seasons: seasons,
          episodes: episodes,
          loading: snapshot.connectionState != ConnectionState.done,
          failed: snapshot.hasError,
          onRetry: () =>
              _setCupertinoSeason(selectedSeason, rebuild: true, refresh: true),
        );
      },
    );
  }

  Widget _cupertinoEpisodeBrowser(
    BuildContext context, {
    required String title,
    required List<MediaItem> episodes,
    List<MediaItem> seasons = const [],
    String? selectedItemId,
    bool autoSelect = true,
    bool loading = false,
    bool failed = false,
    VoidCallback? onRetry,
  }) {
    if (autoSelect) _ensureCupertinoEpisodeSelection(episodes);
    final activeItemId =
        selectedItemId ??
        _cupertinoSelectedEpisode?.id ??
        (widget.detail?.type == 'Episode' ? widget.detail?.id : null);
    final groupSize = cupertinoAdaptiveEpisodeGroupSize(episodes.length);
    final scopeId =
        '${_cupertinoSelectedSeasonId ?? widget.detail?.id ?? title}:${episodes.length}';
    final selectedIndex = episodes.indexWhere(
      (item) => item.id == activeItemId,
    );
    final groupCount = episodes.isEmpty
        ? 0
        : (episodes.length / groupSize).ceil();
    final initialGroupIndex = selectedIndex < 0
        ? 0
        : selectedIndex ~/ groupSize;
    final groupIndex =
        (_cupertinoEpisodeGroupScopeId == scopeId
                ? _cupertinoEpisodeGroupIndex
                : initialGroupIndex)
            .clamp(0, (groupCount - 1).clamp(0, groupCount));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CupertinoEpisodeBrowser(
          title: title,
          episodeCount: episodes.length,
          groupSize: groupSize,
          groupIndex: groupIndex,
          selectedEpisodeIndex: selectedIndex >= 0 ? selectedIndex : null,
          onGroupChanged: (index) => _refreshView(() {
            _cupertinoEpisodeGroupScopeId = scopeId;
            _cupertinoEpisodeGroupIndex = index;
          }),
          onJumpToEpisodeIndex: (epIndex) {
            if (epIndex >= 0 && epIndex < episodes.length) {
              _selectCupertinoEpisode(episodes[epIndex]);
            }
          },
          seasons: {
            for (final season in seasons)
              season.id:
                  season.recursiveItemCount != null &&
                      season.recursiveItemCount! > 0
                  ? '${season.name} (${season.recursiveItemCount}集)'
                  : season.name,
          },
          selectedSeasonId: _cupertinoSelectedSeasonId,
          onSelectSeason: (id) => _setCupertinoSeason(
            seasons.firstWhere((season) => season.id == id),
            rebuild: true,
          ),
          loading: loading,
          failed: failed,
          onRetry: onRetry,
          onViewAll: () => unawaited(
            _openCupertinoAllEpisodes(
              context,
              title: title,
              episodes: episodes,
              season: seasons
                  .where((season) => season.id == _cupertinoSelectedSeasonId)
                  .firstOrNull,
              selectedItemId: activeItemId,
              scopeId: scopeId,
            ),
          ),
          itemBuilder: (context, index, width) => _cupertinoMediaCard(
            context,
            episodes[index],
            landscape: true,
            cardWidth: width,
            selected: episodes[index].id == activeItemId,
            playedOverride: _cupertinoPlayedOverrides[episodes[index].id],
            onTap: () => _selectCupertinoEpisode(episodes[index]),
          ),
        ),
        if (_cupertinoEpisodeDetailFailed &&
            _cupertinoSelectedEpisode != null) ...[
          const SizedBox(height: 8),
          CoveCupertinoStatus(
            message: '无法读取所选分集的音轨和字幕',
            onRetry: () => _selectCupertinoEpisode(_cupertinoSelectedEpisode!),
          ),
        ],
      ],
    );
  }

  Future<void> _openCupertinoAllEpisodes(
    BuildContext context, {
    required String title,
    required List<MediaItem> episodes,
    MediaItem? season,
    required String? selectedItemId,
    required String scopeId,
  }) async {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final backgroundStyle =
        preferences?.cupertinoBackgroundStyle ??
        CupertinoBackgroundStyle.defaultColor;
    final useCinemaImmersion =
        Theme.of(context).brightness == Brightness.dark &&
        backgroundStyle != CupertinoBackgroundStyle.artwork;
    final cinemaBg = _cupertinoCinemaBackground(context, backgroundStyle);
    final capturedTheme = Theme.of(context);
    final capturedCupertinoTheme = cupertino.CupertinoTheme.of(context);
    final artworkImage = _cupertinoArtworkImage;
    final artworkColor = _artworkSurfaceColor;
    final episodeGeneration = _cupertinoEpisodeRequestGeneration;
    final contextGeneration = _cupertinoContextGeneration;
    final selected = await Navigator.of(context).push<MediaItem>(
      coveCupertinoPageRoute<MediaItem>(
        context,
        builder: (routeContext) {
          Widget page = CupertinoSeasonEpisodesPage(
            title: title,
            backgroundColor: useCinemaImmersion ? cinemaBg : null,
            initialGrid: _seasonEpisodeLayout == _SeasonEpisodeLayout.grid,
            onLayoutChanged: (grid) {
              if (mounted) {
                _refreshView(
                  () => _seasonEpisodeLayout = grid
                      ? _SeasonEpisodeLayout.grid
                      : _SeasonEpisodeLayout.list,
                );
              }
            },
            watchedRevisionListenable: _cupertinoPlayedRevision,
            isAllWatched: () =>
                episodes.isNotEmpty &&
                episodes.every(
                  (ep) => _cupertinoPlayedOverrides[ep.id] ?? ep.isPlayed,
                ),
            onToggleAllWatched: episodes.isEmpty
                ? null
                : (onProgress) async {
                    final targetPlayed = !episodes.every(
                      (ep) => _cupertinoPlayedOverrides[ep.id] ?? ep.isPlayed,
                    );
                    final previousOverrides = <String, bool?>{
                      for (final ep in episodes)
                        ep.id: _cupertinoPlayedOverrides.containsKey(ep.id)
                            ? _cupertinoPlayedOverrides[ep.id]
                            : null,
                    };
                    final alreadyMatching = <MediaItem>[];
                    final toUpdate = <MediaItem>[];
                    for (final ep in episodes) {
                      final current =
                          _cupertinoPlayedOverrides[ep.id] ?? ep.isPlayed;
                      if (current == targetPlayed) {
                        alreadyMatching.add(ep);
                      } else {
                        toUpdate.add(ep);
                      }
                      _cupertinoPlayedOverrides[ep.id] = targetPlayed;
                    }
                    _cupertinoPlayedRevision.value++;
                    if (mounted) _refreshView(() {});
                    onProgress(
                      alreadyMatching.length,
                      episodes.length,
                      targetPlayed,
                    );
                    if (toUpdate.isEmpty) {
                      return (
                        completed: episodes.length,
                        total: episodes.length,
                        targetPlayed: targetPlayed,
                        hasFailure: false,
                      );
                    }
                    final result = await widget.onBatchSetCupertinoPlayed(
                      toUpdate,
                      targetPlayed,
                      onProgress: (done, _) => onProgress(
                        alreadyMatching.length + done,
                        episodes.length,
                        targetPlayed,
                      ),
                    );
                    if (result.failedIds.isNotEmpty) {
                      for (final failedId in result.failedIds) {
                        final prev = previousOverrides[failedId];
                        if (prev == null) {
                          _cupertinoPlayedOverrides.remove(failedId);
                        } else {
                          _cupertinoPlayedOverrides[failedId] = prev;
                        }
                      }
                      _cupertinoPlayedRevision.value++;
                      if (mounted) _refreshView(() {});
                    }
                    return (
                      completed: alreadyMatching.length + result.succeeded,
                      total: episodes.length,
                      targetPlayed: targetPlayed,
                      hasFailure: result.failed > 0,
                    );
                  },
            summary: season == null
                ? null
                : _cupertinoAllEpisodesSummary(routeContext, season, episodes),
            collectionBuilder: (context, grid) => _cupertinoItemCollection(
              context,
              episodes,
              landscape: true,
              forceCompact: !grid,
              collectionLayout: grid
                  ? _SeasonEpisodeLayout.grid
                  : _SeasonEpisodeLayout.list,
              episodeGrid: true,
              compactImageWidthFactor: .44,
              selectedItemId: selectedItemId,
              onSelectItem: (episode) =>
                  Navigator.of(routeContext).pop(episode),
            ),
          );
          if (useCinemaImmersion) {
            page = Theme(
              data: capturedTheme,
              child: cupertino.CupertinoTheme(
                data: capturedCupertinoTheme,
                child: page,
              ),
            );
          } else if (preferences != null) {
            page = _CupertinoDetailArtworkScope(
              preferences: preferences,
              image: artworkImage,
              color: artworkColor,
              child: page,
            );
          }
          return page;
        },
      ),
    );
    if (!mounted ||
        selected == null ||
        episodeGeneration != _cupertinoEpisodeRequestGeneration ||
        contextGeneration != _cupertinoContextGeneration) {
      return;
    }
    final selectedIndex = episodes.indexWhere((item) => item.id == selected.id);
    if (selectedIndex < 0) return;
    final groupSize = cupertinoAdaptiveEpisodeGroupSize(episodes.length);
    _cupertinoEpisodeGroupScopeId = scopeId;
    _cupertinoEpisodeGroupIndex = selectedIndex ~/ groupSize;
    _selectCupertinoEpisode(selected);
  }

  Future<void> _showCupertinoEpisodeQuickSearch(
    BuildContext context,
    MediaDetail stageDetail,
  ) async {
    List<MediaItem> initialEpisodes = const [];
    if (_cupertinoSeasonEpisodes != null) {
      try {
        initialEpisodes = await _cupertinoSeasonEpisodes!;
      } on Object {
        initialEpisodes = const [];
      }
    }
    if (initialEpisodes.isEmpty) {
      initialEpisodes = stageDetail.children.isNotEmpty
          ? stageDetail.children
          : episodeQueue;
    }
    if (!context.mounted) return;
    final activePlayback = _cupertinoSelectedEpisodeDetail ?? detail;
    final canOpenSources =
        activePlayback != null &&
        activePlayback.isPlayable &&
        onOpenCupertinoSources != null;
    final useSharedSheet =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    Widget buildSheet(BuildContext sheetContext) =>
        _CupertinoEpisodeQuickSearchSheet(
          useSharedSheet: useSharedSheet,
          title: stageDetail.name,
          episodes: initialEpisodes,
          selectedEpisodeId:
              _cupertinoSelectedEpisode?.id ??
              (detail?.type == 'Episode' ? detail?.id : null),
          onOpenOtherSources: canOpenSources
              ? () {
                  Navigator.of(sheetContext).pop();
                  unawaited(onOpenCupertinoSources!(activePlayback));
                }
              : null,
        );
    final picked = useSharedSheet
        ? await showCoveAdaptiveSheet<({MediaItem item, bool play})>(
            context,
            longList: true,
            cupertinoDarkSheet: Theme.of(context).brightness == Brightness.dark,
            builder: buildSheet,
          )
        : await showModalBottomSheet<({MediaItem item, bool play})>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: buildSheet,
          );
    if (picked == null || !mounted) return;
    _selectCupertinoEpisode(picked.item);
    if (picked.play) {
      if (onEpisode != null) {
        onEpisode!(picked.item);
      } else {
        try {
          final epDetail = await widget.onLoadEpisodeDetail(picked.item);
          if (mounted) {
            await onPlayCupertinoDetail(epDetail, false);
          }
        } on Object {
          // Episode selection state already handles errors visibly.
        }
      }
    }
  }

  Widget _cupertinoAllEpisodesSummary(
    BuildContext context,
    MediaItem season,
    List<MediaItem> episodes,
  ) {
    final fallback = contextDetail ?? detail;
    final candidates = [
      MediaImageRequest.bestAvailable(
        server,
        season,
        landscape: true,
        role: MediaImageRole.detailHero,
        quality: AppDisplayLayoutScope.imageQualityOf(context),
      ),
      if (fallback != null)
        ..._cupertinoDetailHeroRequests(
          server,
          fallback,
          AppDisplayLayoutScope.imageQualityOf(context),
        ),
    ];
    final seasonTitle = season.name.trim().isEmpty
        ? context.l10n.format('第 {season} 季', {
            'season': season.indexNumber ?? '—',
          })
        : season.name.trim();
    return CupertinoSeasonSummary(
      title: seasonTitle,
      episodeCount: episodes.length,
      overview: season.overview?.trim(),
      image: _CupertinoFallbackRemoteImage(candidates: candidates),
    );
  }

  Widget _cupertinoCollectionSection(
    BuildContext context,
    MediaDetail detail,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (detail.isMusicAlbum)
        cupertino.CupertinoButton(
          onPressed: widget.onInstantMix,
          child: const Text('相似曲目混播'),
        ),
      _cupertinoDetailSectionTitle(
        context,
        detail.isMusicAlbum
            ? '曲目'
            : detail.isPlaylist
            ? '播放列表内容'
            : '合集内容',
      ),
      const SizedBox(height: 12),
      if (detail.children.isNotEmpty)
        _cupertinoItemCollection(
          context,
          detail.children,
          playItems: !detail.isBoxSet,
        )
      else if (hierarchy != null)
        FutureBuilder<MediaDetail>(
          future: hierarchy,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: cupertino.CupertinoActivityIndicator(),
              );
            }
            if (snapshot.hasError) {
              return CoveCupertinoStatus(
                message: '内容加载失败',
                onRetry: onRetryHierarchy,
              );
            }
            final items = snapshot.data?.children ?? const <MediaItem>[];
            return items.isEmpty
                ? const CoveCupertinoStatus(message: '暂无内容')
                : _cupertinoItemCollection(
                    context,
                    items,
                    playItems: !detail.isBoxSet,
                  );
          },
        )
      else
        const CoveCupertinoStatus(message: '暂无内容'),
    ],
  );

  Widget _cupertinoItemCollection(
    BuildContext context,
    List<MediaItem> items, {
    bool landscape = false,
    bool playItems = false,
    bool forceCompact = false,
    _SeasonEpisodeLayout? collectionLayout,
    bool episodeGrid = false,
    double? compactImageWidthFactor,
    String? selectedItemId,
    ValueChanged<MediaItem>? onSelectItem,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final grid =
            !forceCompact &&
            (collectionLayout ?? _seasonEpisodeLayout) ==
                _SeasonEpisodeLayout.grid;
        if (episodeGrid && grid) {
          return _cupertinoEpisodeNumberGrid(
            context,
            items,
            selectedItemId: selectedItemId,
            onSelectItem: onSelectItem,
          );
        }
        final columns = (constraints.maxWidth / 150).floor().clamp(1, 4);
        final width = grid
            ? (constraints.maxWidth - (columns - 1) * 12) / columns
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 16,
          children: [
            for (final item in items)
              _cupertinoMediaCard(
                context,
                item,
                landscape: landscape || !grid,
                compact: !grid,
                compactImageWidth: compactImageWidthFactor == null
                    ? null
                    : (width * compactImageWidthFactor)
                          .clamp(148.0, 420.0)
                          .toDouble(),
                cardWidth: width,
                selected: item.id == selectedItemId,
                playedOverride: _cupertinoPlayedOverrides[item.id],
                onTap: onSelectItem != null
                    ? () => onSelectItem(item)
                    : playItems && item.isPlayable && onEpisode != null
                    ? () => onEpisode!(item)
                    : onOpenChild == null
                    ? null
                    : () => onOpenChild!(
                        item,
                        playbackQueue: landscape ? items : null,
                      ),
              ),
          ],
        );
      },
    );
  }

  Widget _cupertinoEpisodeNumberGrid(
    BuildContext context,
    List<MediaItem> episodes, {
    String? selectedItemId,
    ValueChanged<MediaItem>? onSelectItem,
  }) {
    final layout = AppDisplayLayoutScope.of(context);
    final selectionColor = Theme.of(context).colorScheme.primary;
    return GridView.builder(
      key: const ValueKey('cupertino-episode-number-grid'),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 6,
        crossAxisSpacing: layout.gridCrossAxisSpacing,
        mainAxisSpacing: layout.gridMainAxisSpacing,
        childAspectRatio: 1,
      ),
      itemCount: episodes.length,
      itemBuilder: (context, index) {
        final episode = episodes[index];
        final selected = episode.id == selectedItemId;
        final played =
            _cupertinoPlayedOverrides[episode.id] ?? episode.isPlayed;
        final hasResume = episode.hasResume;
        return Semantics(
          button: onSelectItem != null,
          selected: selected,
          label: '${_episodeCode(context, episode)} ${episode.name}',
          onTap: onSelectItem == null ? null : () => onSelectItem(episode),
          child: cupertino.CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            onPressed: onSelectItem == null
                ? null
                : () => onSelectItem(episode),
            child: SizedBox.expand(
              child: CoveCupertinoLiquidSurface(
                radius: 12,
                elevated: false,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (selected)
                      ColoredBox(color: selectionColor.withValues(alpha: .16)),
                    Center(
                      child: Text(
                        '${episode.indexNumber ?? index + 1}',
                        style: CoveCupertinoTypography.body(context).copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: played
                              ? CoveCupertinoColors.secondaryText(context)
                              : CoveCupertinoColors.primaryText(context),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (played)
                      const Positioned(
                        top: 5,
                        right: 5,
                        child: Icon(
                          cupertino.CupertinoIcons.checkmark_circle_fill,
                          size: 14,
                          color: Color(0xFF34C759),
                        ),
                      ),
                    if (hasResume)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: ClipRSuperellipse(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(12),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor:
                                (episode.resumeTicks! /
                                        (episode.runtimeTicks ??
                                            episode.resumeTicks!))
                                    .clamp(0.0, 1.0),
                            child: ColoredBox(
                              color: selectionColor,
                              child: const SizedBox(height: 3),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
