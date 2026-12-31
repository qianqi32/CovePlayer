part of 'media_detail_page.dart';

extension _MediaDetailBody on _DetailContentState {
  Widget _detailBody(BuildContext context) {
    final theme = Theme.of(context);
    final fluentWindows = isWindowsDesktop;
    final resolvedDetail = detail;
    final batch =
        onDownloadSeason != null &&
        onOfflineDownload == null &&
        (_cupertinoSeasonEpisodes != null ||
            resolvedDetail?.playableChildren.isNotEmpty == true);
    final downloadAction =
        onOfflineDownload ??
        (batch
            ? () async {
                final List<MediaItem> episodes;
                try {
                  episodes =
                      await _cupertinoSeasonEpisodes ??
                      resolvedDetail!.playableChildren;
                } on Object {
                  if (context.mounted) {
                    showCoveFeedback(context, '本季分集加载失败，请重试');
                  }
                  return;
                }
                if (context.mounted) await onDownloadSeason?.call(episodes);
              }
            : null);
    final hasSeasonEpisodeBrowser =
        resolvedDetail != null &&
        onOpenChild != null &&
        (((widget.useCupertinoInlineEpisodes || fluentWindows) &&
                resolvedDetail.isSeries &&
                resolvedDetail.seasons.isNotEmpty) ||
            (resolvedDetail.children.isNotEmpty &&
                (resolvedDetail.isSeason ||
                    (resolvedDetail.isSeries &&
                        resolvedDetail.seasons.isEmpty))));
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final materialLandscapeLayout = _isMaterialLandscapeDetailLayout(context);
    final materialLandscapeHeroHeight =
        (MediaQuery.sizeOf(context).height * .55)
            .clamp(220.0, 280.0)
            .toDouble();
    final materialColorKey = resolvedDetail == null
        ? null
        : '${server.id}:${resolvedDetail.id}:${resolvedDetail.backdropImageTag}:${resolvedDetail.parentBackdropImageTag}:${resolvedDetail.primaryImageTag}';
    // Cupertino 使用所展示的分集取色，不能先用 Material 的键清除其结果。
    if ((fluentWindows ||
            CoveDesignSystemScope.of(context) !=
                CoveInterfaceStyle.cupertino) &&
        _artworkColorKey != materialColorKey) {
      _artworkColorKey = materialColorKey;
      _artworkColorRequested = false;
      _artworkSurfaceColor = null;
      _cinemaSurfaceColor = null;
    }
    final androidMaterialDetail = _isAndroidMaterialDetail(context);
    final logoDetail =
        resolvedDetail?.type == 'Episode' &&
            contextDetail?.isSeries == true &&
            contextDetail?.logoImageTag?.trim().isNotEmpty == true
        ? contextDetail
        : resolvedDetail;
    final logoOnly =
        androidMaterialDetail &&
        logoDetail?.logoImageTag?.trim().isNotEmpty == true &&
        CoveCupertinoGeneralScope.maybeOf(context)?.detailTitleStyle ==
            DetailTitleStyle.logoOnly;
    final backgroundColor = androidMaterialDetail
        ? theme.colorScheme.surface
        : _artworkSurfaceColor ?? theme.colorScheme.surface;
    final detailBody = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 280),
        child: switch (state) {
          _DetailLoadState.loading => const _DetailLoadingBody(),
          _DetailLoadState.error => _DetailFailure(
            message: widget.failureMessage,
            onRetry: onRetry,
          ),
          _DetailLoadState.ready => _DetailBody(
            preferences: widget.preferences,
            activityPanel: widget.activityPanel,
            server: server,
            detail: detail!,
            logoOnly: logoOnly,
            isStartingPlayback: isStartingPlayback,
            isResumeHidden: isResumeHidden,
            hierarchy: hierarchy,
            onRetryHierarchy: onRetryHierarchy,
            similarItems: similarItems,
            ancestors: ancestors,
            localExtras: localExtras,
            onRetryLocalExtras: onRetryLocalExtras,
            continueWatchingEpisodes: continueWatchingEpisodes,
            onRetryContinueWatching: onRetryContinueWatching,
            onPlay: onPlay,
            onExternalPlay: onExternalPlay,
            onSearchOtherSources: onSearchOtherSources,
            onCast: onCast,
            selectedMediaSourceId: selectedMediaSourceId,
            selectedAudioStreamIndex: selectedAudioStreamIndex,
            selectedSubtitleStreamIndex: selectedSubtitleStreamIndex,
            selectedSecondarySubtitleStreamIndex:
                selectedSecondarySubtitleStreamIndex,
            subtitleSelectionDisabled: subtitleSelectionDisabled,
            onSelectVersion: onSelectVersion,
            onSelectAudioTrack: onSelectAudioTrack,
            onSelectSubtitleTrack: onSelectSubtitleTrack,
            onUseServerDefaultSubtitle: onUseServerDefaultSubtitle,
            onDisableSubtitle: onDisableSubtitle,
            onSelectSecondarySubtitleTrack: onSelectSecondarySubtitleTrack,
            onEpisode: onEpisode,
            onInstantMix: widget.onInstantMix,
            onContinueEpisode: onContinueEpisode,
            onBatchSetPlayed: widget.onBatchSetCupertinoPlayed,
            episodeQueue: episodeQueue,
            episodeSeasons:
                CoveDesignSystemScope.of(context) ==
                    CoveInterfaceStyle.material3
                ? contextDetail?.seasons ?? const []
                : const [],
            onLoadSeasonEpisodes: widget.onLoadSeasonEpisodes,
            onEpisodeJump: onEpisodeJump,
            onEpisodeNavigate: onEpisodeNavigate,
            onOpenChild: onOpenChild,
            onOpenPerson: onOpenPerson,
            seasonEpisodeLayout: _seasonEpisodeLayout,
            theme: theme,
            showSummary: !fluentWindows,
            showPlaybackActions: !fluentWindows,
            showPlaybackConfiguration: !fluentWindows,
            showOverview: !fluentWindows,
          ),
        },
      ),
    );
    final heroActions = resolvedDetail == null
        ? null
        : _DetailHeroActions(
            trackingLabel: _trackingLabel,
            onTrack: canTrackAnime(resolvedDetail)
                ? () => _openTracking(resolvedDetail)
                : null,
            supportsFavorite: server.kind.hasFavorites,
            isFavorite: isFavorite,
            isUpdatingFavorite: isUpdatingFavorite,
            onToggleFavorite: onToggleFavorite,
            isPlayed: isPlayed,
            isUpdatingPlayed: isUpdatingPlayed,
            onSetPlayed: onSetPlayed,
            offlineDownload: offlineDownload,
            isUpdatingOfflineDownload: isUpdatingOfflineDownload,
            onOfflineDownload: downloadAction,
            isBatchDownload: batch,
            isPreparingDownloadPlan: isPreparingOfflineDownloadPlan,
            hasResume:
                !isResumeHidden &&
                (resolvedDetail.hasResume ||
                    resolvedDetail.playableItem?.hasResume == true ||
                    resolvedDetail.lastWatchedEpisode?.hasResume == true),
            isResumeHidden: isResumeHidden,
            isUpdatingResume: isUpdatingResume,
            onPlayFromBeginning: onPlay == null ? null : () => onPlay!(true),
            onHideFromResume: onHideFromResume,
          );
    if (isWindowsDesktop) {
      return _buildFluentWindowsDetail(
        context,
        resolvedDetail: resolvedDetail,
        detailBody: detailBody,
        heroActions: heroActions,
        hasSeasonEpisodeBrowser: hasSeasonEpisodeBrowser,
        backgroundColor: Theme.of(context).colorScheme.surface,
        ambientColorKey: materialColorKey,
      );
    }
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return _buildCupertinoDetail(
        context,
        resolvedDetail: resolvedDetail,
        contextDetail: contextDetail,
        downloadAction: downloadAction,
        isBatchDownload: batch,
      );
    }
    final seriesTitle = resolvedDetail?.seriesName?.trim();
    final toolbarTitle =
        resolvedDetail?.type == 'Episode' && seriesTitle?.isNotEmpty == true
        ? seriesTitle
        : resolvedDetail?.name;
    return ColoredBox(
      color: backgroundColor,
      child: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverLayoutBuilder(
                builder: (context, constraints) {
                  final expandedHeight = materialLandscapeLayout
                      ? materialLandscapeHeroHeight
                      : DeviceLayout.isWideLayout(context)
                      ? 360.0
                      : 280.0;
                  final collapseOffset =
                      expandedHeight -
                      kToolbarHeight -
                      MediaQuery.paddingOf(context).top;
                  final toolbarCollapsed =
                      constraints.scrollOffset >= collapseOffset;
                  final artworkReady = _artworkSurfaceColor != null;
                  final darkArtworkToolbar = !toolbarCollapsed && artworkReady;
                  final toolbarForeground =
                      toolbarCollapsed ||
                          (androidMaterialDetail && !artworkReady)
                      ? theme.colorScheme.onSurface
                      : Colors.white;
                  final showToolbarTitle =
                      androidMaterialDetail &&
                      toolbarCollapsed &&
                      toolbarTitle != null;
                  return SliverAppBar(
                    pinned: true,
                    expandedHeight: expandedHeight,
                    stretch: true,
                    leading: const BackButton(),
                    backgroundColor: backgroundColor,
                    surfaceTintColor: Colors.transparent,
                    foregroundColor: toolbarForeground,
                    systemOverlayStyle: androidMaterialDetail
                        ? darkArtworkToolbar ||
                                  theme.brightness == Brightness.dark
                              ? SystemUiOverlayStyle.light
                              : SystemUiOverlayStyle.dark
                        : null,
                    title: showToolbarTitle
                        ? Text(
                            toolbarTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    actions: heroActions == null ? const [] : [heroActions],
                    flexibleSpace: Stack(
                      fit: StackFit.expand,
                      children: [
                        FlexibleSpaceBar(
                          background: resolvedDetail == null
                              ? _DetailHeroPlaceholder(
                                  loading: state == _DetailLoadState.loading,
                                )
                              : _DetailHero(
                                  server: server,
                                  detail: resolvedDetail,
                                  showLogo: androidMaterialDetail,
                                  tmdb: widget.tmdb,
                                  preferences: widget.preferences,
                                  logoDetail: logoDetail,
                                  backgroundColor: backgroundColor,
                                  artworkTint: androidMaterialDetail
                                      ? _artworkSurfaceColor
                                      : null,
                                  onImageReady: materialColorKey == null
                                      ? null
                                      : (provider) =>
                                            _resolveArtworkSurfaceColor(
                                              materialColorKey,
                                              provider,
                                              theme.colorScheme.surface,
                                            ),
                                ),
                        ),
                        if (androidMaterialDetail && !toolbarCollapsed)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: CoveArtworkToolbarBackdrop(
                              artworkReady: artworkReady,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  hasSeasonEpisodeBrowser ? 104 + bottomInset : 36,
                ),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 280),
                      child: detailBody,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (hasSeasonEpisodeBrowser)
            PositionedDirectional(
              end: 20,
              bottom: 20 + bottomInset,
              child: FloatingActionButton(
                key: const ValueKey('season-episode-layout-toggle'),
                heroTag: 'season-episode-layout-toggle-fab',
                tooltip: _seasonEpisodeLayoutTooltip(
                  context,
                  isGrid: _seasonEpisodeLayout == _SeasonEpisodeLayout.grid,
                ),
                onPressed: _toggleSeasonEpisodeLayout,
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  _seasonEpisodeLayout == _SeasonEpisodeLayout.grid
                      ? Icons.format_list_bulleted_rounded
                      : Icons.grid_view_rounded,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
