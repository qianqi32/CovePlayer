part of 'media_detail_page.dart';

extension _MediaDetailCupertinoBody on _DetailContentState {
  Widget _cupertinoDetailBody(
    BuildContext context,
    MediaDetail detail, {
    required MediaDetail contextDetail,
  }) {
    final isSeriesStage = contextDetail.isSeries || contextDetail.isSeason;
    final stageDetail = isSeriesStage ? contextDetail : detail;
    final badges = _buildDetailRatingBadges(stageDetail);
    final playbackDetail = _cupertinoSelectedEpisodeDetail ?? detail;
    final playbackSelectionPending =
        _cupertinoSelectedEpisode != null &&
        _cupertinoSelectedEpisodeDetail == null;
    final versionId = selectedMediaSourceId;
    final selectedSource = playbackSelectionPending
        ? null
        : playbackDetail.mediaVersions
                  .where((source) => source.id == versionId)
                  .firstOrNull ??
              playbackDetail.mediaVersions.firstOrNull;
    final canOpenOtherSources =
        !playbackSelectionPending &&
        playbackDetail.isPlayable &&
        onOpenCupertinoSources != null;
    final showSources =
        !playbackSelectionPending &&
        (playbackDetail.mediaVersions.isNotEmpty || canOpenOtherSources);
    final playableItem =
        _cupertinoSelectedEpisodeDetail ??
        _cupertinoSelectedEpisode ??
        (detail.type == 'Episode' ? detail : null) ??
        playbackDetail.playableItem ??
        playbackDetail.lastWatchedEpisode ??
        playbackDetail;
    final hasResume =
        !isResumeHidden &&
        (_cupertinoSelectedEpisode != null
            ? playableItem.hasResume
            : playbackDetail.hasResume ||
                  playableItem.hasResume ||
                  playbackDetail.lastWatchedEpisode?.hasResume == true);

    final overview =
        (stageDetail.overview?.trim().isNotEmpty == true
                ? stageDetail.overview
                : (_cupertinoSelectedEpisodeDetail?.overview ??
                      _cupertinoSelectedEpisode?.overview ??
                      detail.overview))
            ?.trim();
    final contextPrefix = isSeriesStage
        ? _buildEpisodeContextPrefix(
            stageDetail,
            episode:
                _cupertinoSelectedEpisodeDetail ??
                _cupertinoSelectedEpisode ??
                (detail.type == 'Episode' ? detail : playableItem),
          )
        : null;

    final VoidCallback? playbackAction = _cupertinoSelectedEpisodeDetail != null
        ? () => unawaited(
            onPlayCupertinoDetail(_cupertinoSelectedEpisodeDetail!, false),
          )
        : _cupertinoSelectedEpisode != null
        ? !_cupertinoEpisodeDetailLoading && onEpisode != null
              ? () => onEpisode!(_cupertinoSelectedEpisode!)
              : null
        : onPlay == null
        ? null
        : () => onPlay!(false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.activityPanel,
        if (playbackAction != null || _cupertinoEpisodeDetailLoading) ...[
          const SizedBox(height: 6),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: CoveCupertinoLayout.isTablet(context)
                    ? 400
                    : MediaQuery.sizeOf(context).width * .76,
              ),
              child: _cupertinoPlaybackButton(
                context,
                playableItem: playableItem,
                hasResume: hasResume,
                loading: isStartingPlayback || _cupertinoEpisodeDetailLoading,
                onPressed: playbackAction,
              ),
            ),
          ),
        ] else if (isSeriesStage &&
            hierarchy != null &&
            contextDetail.children.isEmpty &&
            contextDetail.seasons.isEmpty)
          FutureBuilder<MediaDetail>(
            future: hierarchy,
            builder: (context, snapshot) =>
                snapshot.connectionState == ConnectionState.done
                ? const SizedBox.shrink()
                : const _PlaybackPlaceholder(),
          ),
        const SizedBox(height: 8),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: CoveCupertinoLayout.isAndroidPad(context) ? 640 : 376,
            ),
            child: _cupertinoDetailActions(
              context,
              detail,
              source: selectedSource,
              hasResume: hasResume,
            ),
          ),
        ),
        if (overview != null && overview.isNotEmpty) ...[
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: CupertinoDetailOverview(
                overview: overview,
                contextPrefix: contextPrefix,
                tagline: isSeriesStage ? null : stageDetail.tagline,
              ),
            ),
          ),
        ],
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 12),
          CupertinoDetailRatingsRow(badges: badges),
        ],
        if (isSeriesStage) ...[
          const SizedBox(height: 24),
          _cupertinoEpisodeSection(context, contextDetail),
          if (hierarchy != null &&
              contextDetail.children.isEmpty &&
              contextDetail.seasons.isEmpty)
            FutureBuilder<MediaDetail>(
              future: hierarchy,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const CupertinoEpisodeSkeleton(includeHeader: true);
                }
                if (snapshot.hasError) {
                  return CoveCupertinoStatus(
                    message: context.l10n.text('暂时无法加载分集'),
                    onRetry: onRetryHierarchy,
                  );
                }
                return const SizedBox.shrink();
              },
            ),
        ] else if (contextDetail.type == 'Episode' &&
            episodeQueue.length > 1) ...[
          const SizedBox(height: 24),
          _cupertinoEpisodeBrowser(
            context,
            title: '更多剧集',
            episodes: episodeQueue,
            selectedItemId: _cupertinoSelectedEpisode?.id ?? detail.id,
            autoSelect: false,
          ),
        ],
        if (contextDetail.isPlaylist ||
            contextDetail.isBoxSet ||
            contextDetail.isMusicAlbum) ...[
          const SizedBox(height: 24),
          _cupertinoCollectionSection(context, contextDetail),
        ],
        if (showSources) ...[
          const SizedBox(height: 24),
          _cupertinoSourceSection(context, playbackDetail, selectedSource),
        ],
        ForwardResourceCards.server(
          widget.preferences,
          stageDetail,
          empty:
              !playbackSelectionPending &&
                  playbackDetail.mediaVersions.isEmpty &&
                  !otherSourceSearchInProgress &&
                  !otherSourceSearchFailed &&
                  (otherSourceSearchResult?.entries.isEmpty ?? true)
              ? const CupertinoResourceEmpty(connected: true)
              : const SizedBox.shrink(),
          playableItem,
        ),
        if (!contextDetail.isSeason &&
            stageDetail.people.any(
              (person) => person.name.trim().isNotEmpty,
            )) ...[
          const SizedBox(height: 24),
          _cupertinoPeopleSection(context, stageDetail),
        ],
        if (widget.showDetailArtwork &&
            (stageDetail.backdropImageTag?.trim().isNotEmpty == true ||
                (stageDetail.parentBackdropItemId?.trim().isNotEmpty == true &&
                    stageDetail.parentBackdropImageTag?.trim().isNotEmpty ==
                        true) ||
                stageDetail.primaryImageTag?.trim().isNotEmpty == true ||
                (stageDetail.seriesId?.trim().isNotEmpty == true &&
                    stageDetail.seriesPrimaryImageTag?.trim().isNotEmpty ==
                        true))) ...[
          const SizedBox(height: 24),
          _cupertinoArtworkSection(context, stageDetail),
        ],
        if (localExtras != null && onOpenChild != null)
          FutureBuilder<List<MediaItem>>(
            future: localExtras,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return _cupertinoRailPlaceholder(context, '预告与花絮');
              }
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: CoveCupertinoStatus(
                    message: context.l10n.text('暂时无法加载预告与花絮'),
                    onRetry: onRetryLocalExtras,
                  ),
                );
              }
              final items = snapshot.data ?? const <MediaItem>[];
              if (items.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 24),
                child: _cupertinoRailSection(
                  context,
                  title: '预告与花絮',
                  items: items,
                  onOpen: onOpenChild!,
                ),
              );
            },
          ),
        if (similarItems != null && onOpenChild != null)
          AnimatedBuilder(
            animation: similarItems!,
            builder: (context, _) {
              final items = similarItems!.data ?? const <MediaItem>[];
              if (items.isEmpty && similarItems!.error != null) {
                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: CoveCupertinoStatus(
                    message: context.l10n.text('暂时无法加载类似作品'),
                    onRetry: () => unawaited(similarItems!.refresh()),
                  ),
                );
              }
              if (items.isEmpty && similarItems!.isLoading) {
                return _cupertinoRailPlaceholder(context, '类似作品');
              }
              if (items.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 24),
                child: _cupertinoRailSection(
                  context,
                  title: '类似作品',
                  items: items,
                  onOpen: onOpenChild!,
                ),
              );
            },
          ),
        if (buildMediaDetailLinks(stageDetail, playbackDetail: playbackDetail)
            case final detailLinks when detailLinks.isNotEmpty) ...[
          const SizedBox(height: 24),
          _cupertinoLinksSection(context, detailLinks),
        ],
        if (!playbackSelectionPending)
          if (buildMediaDetailInfo(
                playbackDetail,
                selectedSource,
                stageDetail: stageDetail,
                serverName: widget.server.displayName,
              )
              case final detailInfo when !detailInfo.isEmpty) ...[
            const SizedBox(height: 24),
            _cupertinoTechnicalSection(context, detailInfo),
          ],
      ],
    );
  }

  String? _buildEpisodeContextPrefix(
    MediaDetail stageDetail, {
    required MediaItem? episode,
  }) {
    final seriesTitle = stageDetail.name.trim();
    if (seriesTitle.isEmpty) return null;
    final normalSeasons = stageDetail.seasons
        .where((s) => (s.indexNumber ?? 0) > 0)
        .toList();
    final totalSeasons = normalSeasons.isNotEmpty
        ? normalSeasons.length
        : stageDetail.seasons.length;
    final selectedSeason = stageDetail.seasons
        .where((s) => s.id == _cupertinoSelectedSeasonId)
        .firstOrNull;
    final seasonNum = episode?.parentIndexNumber ?? selectedSeason?.indexNumber;
    final epNum = episode?.indexNumber;
    final parts = <String>[
      seriesTitle,
      if (seasonNum != null && seasonNum > 0)
        totalSeasons > 1 ? '第$seasonNum/$totalSeasons季' : '第$seasonNum季'
      else if (selectedSeason != null && selectedSeason.name.trim().isNotEmpty)
        selectedSeason.name.trim(),
      if (epNum != null) '第$epNum集',
    ];
    return '[${parts.join(' · ')}]';
  }

  List<CupertinoDetailRatingBadge> _buildDetailRatingBadges(
    MediaDetail detail,
  ) {
    final badges = <CupertinoDetailRatingBadge>[];
    final isTv = detail.isSeries || detail.isSeason || detail.type == 'Episode';
    final tmdbId = detail.tmdbId;
    if (detail.rating != null || tmdbId != null) {
      final uri = tmdbId == null
          ? null
          : Uri.parse(
              'https://www.themoviedb.org/${isTv ? 'tv' : 'movie'}/$tmdbId',
            );
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.tmdb,
          value: detail.rating?.toStringAsFixed(1),
          onTap: uri == null
              ? null
              : () => unawaited(
                  launchUrl(uri, mode: LaunchMode.externalApplication),
                ),
        ),
      );
    }
    if (detail.imdbId case final imdbId?) {
      final uri = Uri.parse('https://www.imdb.com/title/$imdbId/');
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.imdb,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    if (detail.criticRating != null && detail.criticRating! > 0) {
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.rottenTomatoes,
          value: '${detail.criticRating!.round()}%',
        ),
      );
    }
    String? providerIgnoreCase(String key) {
      for (final entry in detail.providerIds.entries) {
        if (entry.key.toLowerCase() == key.toLowerCase() &&
            entry.value.trim().isNotEmpty) {
          return entry.value.trim();
        }
      }
      return null;
    }

    if (providerIgnoreCase('Douban') case final doubanId?) {
      final uri = Uri.parse('https://movie.douban.com/subject/$doubanId/');
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.douban,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    if (detail.tvdbId case final tvdbId?) {
      final uri = Uri.parse('https://thetvdb.com/?id=$tvdbId');
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.tvdb,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    if (providerIgnoreCase('Trakt') case final traktId?) {
      final uri = Uri.parse(
        'https://trakt.tv/${isTv ? 'shows' : 'movies'}/$traktId',
      );
      badges.add(
        CupertinoDetailRatingBadge(
          source: CupertinoRatingSource.trakt,
          onTap: () =>
              unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
        ),
      );
    }
    return badges;
  }
}
