part of 'cupertino_public_detail.dart';

extension _PublicDetailEpisodes on _CupertinoPublicDetailState {
  Widget _episodeSection(BuildContext context) {
    final seasons = _detail!.seasons;
    final selected =
        seasons.where((season) => season.number == _seasonNumber).firstOrNull ??
        seasons.first;
    final episodes = _episodes ?? const <TmdbEpisode>[];
    return CupertinoEpisodeBrowser(
      title: selected.name.trim().isEmpty
          ? '第 ${selected.number} 季'
          : selected.name,
      seasons: {
        for (final season in seasons)
          '${season.number}': season.name.trim().isEmpty
              ? '第 ${season.number} 季'
              : season.name,
      },
      selectedSeasonId: '${selected.number}',
      onSelectSeason: (number) => unawaited(_loadSeason(int.parse(number))),
      episodeCount: episodes.length,
      groupIndex: _episodeGroupIndex,
      onGroupChanged: (index) =>
          _updateEpisode(() => _episodeGroupIndex = index),
      loading: _episodes == null && !_episodeFailure,
      failed: _episodeFailure,
      onRetry: () => unawaited(_loadSeason(selected.number)),
      onViewAll: () => unawaited(_openAllEpisodes(selected, episodes)),
      itemBuilder: (context, index, width) => _episodeCard(
        context,
        episodes[index],
        width: width,
        onPressed: () => _selectEpisode(episodes[index]),
      ),
    );
  }

  void _selectEpisode(TmdbEpisode episode) {
    if (_startingPlayback || episode.number == _selectedEpisodeNumber) return;
    _updateEpisode(() => _selectedEpisodeNumber = episode.number);
    _loadSources();
  }

  Widget _episodeCard(
    BuildContext context,
    TmdbEpisode episode, {
    required double width,
    required VoidCallback onPressed,
    bool compact = false,
  }) {
    final selected = episode.number == _selectedEpisodeNumber;
    final imageWidth = compact
        ? (width * .44).clamp(0.0, 420.0).toDouble()
        : width;
    final imageInner = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(
        selected ? 14 : CoveCupertinoTokens.thumbnailRadius,
      ),
      child: _publicImage(episode.stillPath, 'w500'),
    );
    final artwork = SizedBox(
      width: imageWidth,
      height: imageWidth / CoveCupertinoTokens.landscapeAspectRatio,
      child: selected
          ? DecoratedBox(
              decoration: ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: CoveCupertinoColors.primaryText(context),
                    width: 2,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2.5),
                child: imageInner,
              ),
            )
          : imageInner,
    );
    final name = episode.name.trim();
    final metadata = [
      if (episode.runtimeMinutes != null && episode.runtimeMinutes! > 0)
        '${episode.runtimeMinutes} 分钟',
      if (episode.airDate?.trim().isNotEmpty == true) episode.airDate!.trim(),
    ].join(' · ');
    final overview = episode.overview?.trim();
    final information = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.isEmpty ? 'E${episode.number}' : 'E${episode.number}. $name',
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: CoveCupertinoTypography.body(context),
        ),
        if (metadata.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            metadata,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context),
          ),
        ],
        if (overview?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text(
            overview!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context)
                .copyWith(height: 1.35),
          ),
        ],
      ],
    );
    final content = compact
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              artwork,
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: information,
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [artwork, const SizedBox(height: 8), information],
          );
    return SizedBox(
      width: width,
      child: Semantics(
        selected: selected,
        child: CupertinoButton(
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          alignment: Alignment.topLeft,
          onPressed: onPressed,
          child: content,
        ),
      ),
    );
  }

  Future<void> _openAllEpisodes(
    TmdbSeason season,
    List<TmdbEpisode> episodes,
  ) async {
    final artwork = _artwork.value;
    final preferences =
        widget.preferences ?? CoveCupertinoGeneralScope.maybeOf(context);
    final seriesOverview = _detail?.overview?.trim().isNotEmpty == true
        ? _detail!.overview!.trim()
        : widget.item.overview.trim();
    final selected = await Navigator.of(context).push<TmdbEpisode>(
      coveCupertinoPageRoute<TmdbEpisode>(
        context,
        builder: (routeContext) => _scopeSeasonPage(
          preferences,
          artwork,
          CupertinoSeasonEpisodesPage(
            title: season.name.trim().isEmpty
                ? '第 ${season.number} 季'
                : season.name,
            initialGrid: _episodeGrid,
            onLayoutChanged: (grid) {
              if (mounted) _updateEpisode(() => _episodeGrid = grid);
            },
            summary: CupertinoSeasonSummary(
              title: season.name.trim().isEmpty
                  ? '第 ${season.number} 季'
                  : season.name,
              episodeCount: episodes.length,
              subtitle: _detail?.title.trim().isNotEmpty == true
                  ? _detail!.title.trim()
                  : widget.item.title,
              image: _publicImage(_heroImagePaths.firstOrNull, 'w780'),
              overview: seriesOverview.isEmpty
                  ? null
                  : '${context.l10n.text('剧集简介')}：$seriesOverview',
            ),
            collectionBuilder: (context, grid) {
              if (grid) {
                final layout = AppDisplayLayoutScope.of(context);
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final spacing = layout.gridCrossAxisSpacing;
                    final numberStyle = CoveCupertinoTypography.body(context);
                    final minCellExtent = math.max(
                      44.0,
                      MediaQuery.textScalerOf(context)
                                  .scale(numberStyle.fontSize ?? 15) *
                              (numberStyle.height ?? 1) +
                          16,
                    );
                    final columns =
                        ((constraints.maxWidth + spacing) /
                                (minCellExtent + spacing))
                            .floor()
                            .clamp(1, 6);
                    final cellWidth =
                        (constraints.maxWidth - (columns - 1) * spacing) /
                        columns;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: spacing,
                        mainAxisSpacing: layout.gridMainAxisSpacing,
                        mainAxisExtent: math.max(minCellExtent, cellWidth),
                      ),
                      itemCount: episodes.length,
                      itemBuilder: (context, index) {
                        final isSelected =
                            episodes[index].number == _selectedEpisodeNumber;
                        return Semantics(
                          selected: isSelected,
                          child: CupertinoButton(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            onPressed: () =>
                                Navigator.of(routeContext).pop(episodes[index]),
                            child: SizedBox.expand(
                              child: CoveCupertinoLiquidSurface(
                                radius: 12,
                                elevated: false,
                                borderColor: isSelected
                                    ? CoveCupertinoColors.selectionAccent(
                                        context,
                                      )
                                    : null,
                                child: Center(
                                  child: Text(
                                    '${episodes[index].number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: isSelected
                                        ? numberStyle.copyWith(
                                            color:
                                                CoveCupertinoColors.selectionAccent(
                                                  context,
                                                ),
                                          )
                                        : numberStyle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) => Column(
                  children: [
                    for (var index = 0; index < episodes.length; index++) ...[
                      if (index > 0) const SizedBox(height: 16),
                      _episodeCard(
                        context,
                        episodes[index],
                        width: constraints.maxWidth,
                        compact: true,
                        onPressed: () =>
                            Navigator.of(routeContext).pop(episodes[index]),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted || selected == null || _seasonNumber != season.number) return;
    final index = episodes.indexOf(selected);
    if (index < 0) return;
    _episodeGroupIndex = index ~/ cupertinoEpisodeGroupSize;
    _selectEpisode(selected);
  }

  Widget _scopeSeasonPage(
    AppPreferences? preferences,
    CoveCupertinoArtwork artwork,
    Widget child,
  ) => preferences == null
      ? child
      : _PublicSeasonArtworkScope(
          preferences: preferences,
          artwork: artwork,
          child: child,
        );
}
