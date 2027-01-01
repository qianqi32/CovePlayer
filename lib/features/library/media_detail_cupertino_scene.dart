part of 'media_detail_page.dart';

extension _MediaDetailCupertinoScene on _DetailContentState {
  Widget _buildCupertinoDetail(
    BuildContext context, {
    required MediaDetail? resolvedDetail,
    required MediaDetail? contextDetail,
    required Future<void> Function()? downloadAction,
    required bool isBatchDownload,
  }) {
    final resolvedContext = contextDetail ?? resolvedDetail;
    final isSeriesStage =
        resolvedContext != null &&
        (resolvedContext.isSeries || resolvedContext.isSeason);
    final MediaDetail? stageDetail = isSeriesStage
        ? resolvedContext
        : resolvedDetail;
    final presentedDetail = resolvedDetail?.type == 'Episode'
        ? _cupertinoSelectedEpisodeDetail ?? resolvedDetail
        : resolvedDetail;
    final MediaItem? presentedItem = resolvedDetail?.type == 'Episode'
        ? _cupertinoSelectedEpisodeDetail ??
              _cupertinoSelectedEpisode ??
              resolvedDetail
        : presentedDetail;
    final phone = CoveCupertinoLayout.usesAndroidPhoneLayout(context);
    final MediaItem? heroIdentityItem =
        stageDetail ??
        presentedItem ??
        (phone || CoveCupertinoLayout.isAndroidPad(context)
            ? widget.initialItem
            : null);
    final episodeSeriesTitle =
        heroIdentityItem?.type == 'Episode' &&
            heroIdentityItem?.seriesName?.trim().isNotEmpty == true
        ? heroIdentityItem!.seriesName!.trim()
        : null;

    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final backgroundStyle =
        preferences?.cupertinoBackgroundStyle ??
        CupertinoBackgroundStyle.defaultColor;
    final outerBaseColor = CoveCupertinoColors.baseBackground(context);
    final outerBrightness = Theme.of(context).brightness;
    final imageQuality = AppDisplayLayoutScope.imageQualityOf(context);
    final requests = <MediaImageRequest>[
      if (widget.preferences.playerUiPreferences.detailHeroImageStyle ==
              DetailHeroImageStyle.poster &&
          heroIdentityItem != null &&
          heroIdentityItem.primaryImageTag != null)
        MediaImageRequest.primary(
          server,
          heroIdentityItem,
          role: MediaImageRole.detailHero,
          quality: imageQuality,
        ),
      if (preferences?.episodeStillBackground == true &&
          presentedItem?.type == 'Episode' &&
          presentedItem?.primaryImageTag?.trim().isNotEmpty == true)
        MediaImageRequest.primary(
          server,
          presentedItem!,
          role: MediaImageRole.detailHero,
          quality: imageQuality,
        ),
      if (heroIdentityItem != null)
        ..._cupertinoDetailHeroRequests(server, heroIdentityItem, imageQuality),
    ];
    final colorKey = heroIdentityItem == null
        ? null
        : [
            server.id,
            server.url,
            server.userId,
            server.token.hashCode,
            heroIdentityItem.id,
            heroIdentityItem.tmdbId,
            widget.preferences.playerUiPreferences.detailHeroImageStyle.name,
            widget.preferences.playerUiPreferences.detailHeroPreferTmdb,
            outerBrightness.name,
            backgroundStyle.name,
            ...requests.map((request) => request.cacheKey),
          ].join('\u0000');
    if (_artworkColorKey != colorKey) {
      _artworkColorKey = colorKey;
      _artworkColorRequested = false;
      _artworkSurfaceColor = null;
      _cinemaSurfaceColor = null;
      _cupertinoArtworkImage = null;
      _cupertinoHeroHasImage = false;
      _cupertinoArtworkGeneration++;
    }

    final activePlaybackDetail =
        _cupertinoSelectedEpisodeDetail ??
        (resolvedDetail?.type == 'Episode' ? resolvedDetail : presentedDetail);
    final playbackSelectionPending =
        _cupertinoSelectedEpisode != null &&
        _cupertinoSelectedEpisodeDetail == null;
    final activeVersionId = selectedMediaSourceId;
    final menuSource = playbackSelectionPending || activePlaybackDetail == null
        ? null
        : activePlaybackDetail.mediaVersions
                  .where((source) => source.id == activeVersionId)
                  .firstOrNull ??
              activePlaybackDetail.mediaVersions.firstOrNull;
    final detailMenuItems = _cupertinoDetailMenuItems(
      downloadAction: downloadAction,
      isBatchDownload: isBatchDownload,
      source: menuSource,
    );
    final canQuickSearchEpisodes =
        isSeriesStage ||
        (resolvedDetail?.type == 'Episode' && episodeQueue.length > 1);
    final canQuickSearchSources =
        !canQuickSearchEpisodes &&
        activePlaybackDetail != null &&
        activePlaybackDetail.isPlayable &&
        onOpenCupertinoSources != null;
    final hasSearchButton = canQuickSearchEpisodes || canQuickSearchSources;

    return CupertinoDetailShell(
      controller: _cupertinoScrollController,
      title: episodeSeriesTitle ?? heroIdentityItem?.name ?? '',
      hasImage: _cupertinoHeroHasImage,
      pastArtwork: _showCupertinoNavigationTitle,
      image: _cupertinoArtworkImage,
      surface: _artworkSurfaceColor,
      cinemaColor: _cinemaSurfaceColor,
      artwork: heroIdentityItem == null
          ? null
          : _DetailHeroSource(
              item: heroIdentityItem,
              tmdb: widget.tmdb,
              preferences: widget.preferences,
              key: ValueKey(colorKey),
              requests: requests,
              onImageReady: (provider) => _acceptCupertinoArtwork(
                colorKey!,
                provider,
                baseColor: outerBaseColor,
                brightness: outerBrightness,
              ),
              onImagesUnavailable: () => _clearCupertinoArtwork(colorKey!),
            ),
      identity: heroIdentityItem == null
          ? null
          : (innerContext) => _cupertinoDetailIdentity(
              innerContext,
              heroIdentityItem,
              activeItem:
                  _cupertinoSelectedEpisodeDetail ??
                  _cupertinoSelectedEpisode ??
                  presentedItem,
              fallbackTitle: episodeSeriesTitle,
              showTitleWhileLogoLoads:
                  phone || CoveCupertinoLayout.isAndroidPad(context),
            ),
      loading: state == _DetailLoadState.loading,
      body: (innerContext) => presentedDetail == null
          ? switch (state) {
              _DetailLoadState.loading => _CupertinoDetailSkeleton(
                item: widget.initialItem,
              ),
              _DetailLoadState.error => _DetailFailure(
                message: widget.failureMessage,
                onRetry: onRetry,
              ),
              _DetailLoadState.ready => const SizedBox.shrink(),
            }
          : _cupertinoDetailBody(
              innerContext,
              presentedDetail,
              contextDetail: resolvedContext ?? resolvedDetail!,
            ),
      onMenu: detailMenuItems.isEmpty
          ? null
          : (anchorContext) => unawaited(
              _showCupertinoDetailMenu(
                anchorContext,
                detailMenuItems,
                downloadAction,
                menuSource,
              ),
            ),
      searchLabel: canQuickSearchEpisodes ? '搜索分集' : '查找同名资源',
      onSearch: !hasSearchButton
          ? null
          : (innerContext) {
              if (canQuickSearchEpisodes && resolvedContext != null) {
                unawaited(
                  _showCupertinoEpisodeQuickSearch(
                    innerContext,
                    resolvedContext,
                  ),
                );
              } else if (activePlaybackDetail != null &&
                  onOpenCupertinoSources != null) {
                unawaited(onOpenCupertinoSources!(activePlaybackDetail));
              }
            },
    );
  }
}

class CupertinoDetailShell extends StatelessWidget {
  const CupertinoDetailShell({
    super.key,
    required this.controller,
    required this.title,
    required this.body,
    required this.identity,
    required this.artwork,
    required this.hasImage,
    required this.pastArtwork,
    this.image,
    this.surface,
    this.cinemaColor,
    this.onMenu,
    this.searchLabel,
    this.onSearch,
    this.loading = false,
  });
  final CupertinoDetailScrollController controller;
  final String title;
  final WidgetBuilder body;
  final WidgetBuilder? identity;
  final Widget? artwork;
  final ImageProvider? image;
  final Color? surface, cinemaColor;
  final bool hasImage, pastArtwork, loading;
  final ValueChanged<BuildContext>? onMenu, onSearch;
  final String? searchLabel;
  Widget _cupertinoNavigationAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required bool onMedia,
    required VoidCallback? onPressed,
  }) {
    final foreground = onMedia
        ? cupertino.CupertinoColors.white
        : cupertino.CupertinoColors.label.resolveFrom(context);
    return CoveCupertinoFloatingSurface(
      shape: BoxShape.circle,
      style: onMedia
          ? CoveCupertinoFloatingSurfaceStyle.onMedia
          : CoveCupertinoFloatingSurfaceStyle.neutral,
      child: SizedBox.square(
        dimension: CoveCupertinoTokens.controlSize,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: label,
            onPressed: onPressed,
            padding: EdgeInsets.zero,
            color: foreground,
            disabledColor: foreground.withValues(alpha: .35),
            icon: Icon(icon, size: 19),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    final backgroundStyle =
        preferences?.cupertinoBackgroundStyle ??
        CupertinoBackgroundStyle.defaultColor;
    final useCinemaImmersion =
        Theme.of(context).brightness == Brightness.dark &&
        backgroundStyle != CupertinoBackgroundStyle.artwork;
    final outerBaseColor = CoveCupertinoColors.baseBackground(context);
    final targetCinemaColor = detailCinemaColor(
      context,
      backgroundStyle,
      cinemaColor,
    );
    final background = useCinemaImmersion
        ? targetCinemaColor
        : surface ?? outerBaseColor;

    final topInset = MediaQuery.paddingOf(context).top;
    final size = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final portrait = size.height >= size.width;
    final padLandscape = CoveCupertinoLayout.isAndroidPad(context) && !portrait;
    final artworkHeight = padLandscape
        ? CoveCupertinoLayout.heroHeight(context, detail: true)
        : portrait
        ? (size.width * 1.18).clamp(340.0, 620.0).toDouble()
        : (size.height * .74).clamp(220.0, 460.0).toDouble();
    final heroHeight =
        (padLandscape
                ? artworkHeight + 60
                : portrait
                ? (size.width * 1.18).clamp(360.0, 640.0)
                : (size.height * .74 + 120).clamp(310.0, 560.0))
            .toDouble() +
        (textScale - 1).clamp(0.0, 1.5) * 110;

    final heroInStatusBar = useCinemaImmersion || (!pastArtwork && hasImage);
    final lightStatusIcons =
        useCinemaImmersion ||
        heroInStatusBar ||
        background.computeLuminance() <= .35;
    final outerTheme = Theme.of(context);
    final effectiveTheme = useCinemaImmersion
        ? outerTheme.copyWith(
            brightness: Brightness.dark,
            colorScheme: coveColorScheme(
              seedColor: outerTheme.colorScheme.primary,
              brightness: Brightness.dark,
            ).copyWith(surface: targetCinemaColor),
          )
        : outerTheme;
    final effectiveCupertinoTheme = useCinemaImmersion
        ? cupertino.CupertinoTheme.of(context).copyWith(
            brightness: Brightness.dark,
            primaryColor: effectiveTheme.colorScheme.primary,
            primaryContrastingColor: effectiveTheme.colorScheme.onPrimary,
          )
        : cupertino.CupertinoTheme.of(context);

    final pageContent = Builder(
      builder: (innerContext) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: background),
        duration: CoveMotion.duration(
          innerContext,
          standard: CoveMotion.content,
          reduced: Duration.zero,
        ),
        curve: CoveMotion.feedbackCurve,
        child: _scroll(innerContext, topInset, heroHeight, artworkHeight),
        builder: (innerContext, animatedBg, scroll) => _scene(
          innerContext,
          animatedBg ?? background,
          scroll!,
          topInset,
          heroInStatusBar,
          useCinemaImmersion,
          preferences,
        ),
      ),
    );

    return Theme(
      data: effectiveTheme,
      child: cupertino.CupertinoTheme(
        data: effectiveCupertinoTheme,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value:
              (lightStatusIcons
                      ? SystemUiOverlayStyle.light
                      : SystemUiOverlayStyle.dark)
                  .copyWith(statusBarColor: Colors.transparent),
          child: pageContent,
        ),
      ),
    );
  }

  Widget _scroll(
    BuildContext context,
    double topInset,
    double heroHeight,
    double artworkHeight,
  ) => CustomScrollView(
    controller: controller,
    physics: const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    ),
    slivers: [
      SliverToBoxAdapter(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: heroHeight),
          child: identity == null
              ? SizedBox(
                  height: heroHeight,
                  child: loading
                      ? const CoveShimmer(
                          child: ColoredBox(color: Color(0x30787880)),
                        )
                      : const SizedBox.shrink(),
                )
              : Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: artworkHeight,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0, .48, .82, 1],
                          colors: [
                            Colors.white,
                            Colors.white,
                            Color(0x3DFFFFFF),
                            Colors.transparent,
                          ],
                        ).createShader(bounds),
                        child: artwork,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        CoveCupertinoLayout.pageHorizontalInset(context),
                        topInset + 72,
                        CoveCupertinoLayout.pageHorizontalInset(context),
                        8,
                      ),
                      child: Align(heightFactor: 1, child: identity!(context)),
                    ),
                  ],
                ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          CoveCupertinoLayout.pageHorizontalInset(context),
          8,
          CoveCupertinoLayout.pageHorizontalInset(context),
          CoveCupertinoTokens.pageBottomInset +
              CoveCupertinoTokens.rootNavigationClearance +
              MediaQuery.paddingOf(context).bottom,
        ),
        sliver: SliverToBoxAdapter(
          child: AnimatedSwitcher(
            duration: CoveMotion.duration(
              context,
              standard: CoveMotion.content,
              reduced: Duration.zero,
            ),
            switchInCurve: CoveMotion.feedbackCurve,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: body(context),
          ),
        ),
      ),
    ],
  );
  Widget _scene(
    BuildContext context,
    Color currentBg,
    Widget scroll,
    double topInset,
    bool heroInStatusBar,
    bool useCinemaImmersion,
    AppPreferences? preferences,
  ) {
    final hasSearchButton = onSearch != null;
    return cupertino.CupertinoPageScaffold(
      backgroundColor: currentBg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (useCinemaImmersion)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.52, 1],
                  colors: [
                    currentBg,
                    Color.lerp(currentBg, const Color(0xFF0E1015), 0.18)!,
                    Color.lerp(currentBg, const Color(0xFF0A0C10), 0.34)!,
                  ],
                ),
              ),
            )
          else if (preferences == null)
            CoveCupertinoBackdrop(color: currentBg)
          else
            _CupertinoDetailArtworkScope(
              preferences: preferences,
              image: image,
              color: surface,
              child: CoveCupertinoBackdrop(color: currentBg),
            ),
          scroll,
          if (heroInStatusBar)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: topInset + 28,
              child: const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x8C000000), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
          CupertinoDetailNavigation(
            controller: controller,
            title: title,
            background: currentBg,
            trailingInset: hasSearchButton ? 114 : 68,
          ),
          Positioned(
            left: CoveCupertinoLayout.pageHorizontalInset(context),
            right: CoveCupertinoLayout.pageHorizontalInset(context),
            top: topInset + 8,
            child: CoveCupertinoGlassGroup(
              onMedia: useCinemaImmersion || heroInStatusBar,
              child: Row(
                children: [
                  _cupertinoNavigationAction(
                    context,
                    icon: cupertino.CupertinoIcons.back,
                    label: context.l10n.text('返回'),
                    onMedia: useCinemaImmersion || heroInStatusBar,
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const Spacer(),
                  if (hasSearchButton) ...[
                    _cupertinoNavigationAction(
                      context,
                      icon: cupertino.CupertinoIcons.search,
                      label: context.l10n.text(searchLabel!),
                      onMedia: heroInStatusBar,
                      onPressed: () => onSearch!(context),
                    ),
                    const SizedBox(width: 8),
                  ],
                  CoveCupertinoMenuAnchor(
                    enabled: CoveCupertinoLayout.usesAndroidStyle(context),
                    onPointerOpen: onMenu,
                    builder: (anchorContext) => _cupertinoNavigationAction(
                      context,
                      icon: cupertino.CupertinoIcons.ellipsis,
                      label: context.l10n.text('更多操作'),
                      onMedia: heroInStatusBar,
                      onPressed: onMenu == null
                          ? null
                          : () => onMenu!(anchorContext),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color cupertinoCinemaFromSeed(Color seed) =>
    _DetailContentState._cinemaBackdropFromSeed(seed);

Color detailCinemaColor(
  BuildContext context,
  CupertinoBackgroundStyle style,
  Color? cinemaColor,
) {
  if (CoveCupertinoLayout.usesAndroidStyle(context) &&
      style == CupertinoBackgroundStyle.defaultColor) {
    return const Color(0xFF17181A);
  }
  return cinemaColor ?? const Color(0xFF15181E);
}
