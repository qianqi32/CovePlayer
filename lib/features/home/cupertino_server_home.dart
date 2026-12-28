part of 'cupertino_home_shell.dart';

extension _CupertinoServerHome on _CupertinoHomeShellState {
  List<MediaItem> _appleFeaturedItems() {
    final snapshot = _data.sections[CupertinoMediaSection.featured];
    if (snapshot?.hasData != true) return const [];
    final filtered = filterCarouselItems(
      snapshot!.data!,
      widget.preferences.carouselExclusionRules,
    );
    return [
      ...filtered.where((item) => item.backdropImageTag != null),
      ...filtered.where((item) => item.backdropImageTag == null),
    ].take(6).toList(growable: false);
  }

  String _appleHeroPaletteKey(BuildContext context, MediaItem item) {
    final (:backdrop, :poster) = appleServerHeroImages(
      context,
      _data.server!,
      item,
    );
    final request = AppleHomeCanvas.usesPortraitPhoneLayout(context)
        ? poster ?? backdrop
        : backdrop;
    return homeArtworkPaletteKey(
      requestCacheKey: request.cacheKey,
      brightness: Theme.of(context).brightness,
      backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
    );
  }

  Color _homeSearchBackground(BuildContext context) {
    final usesAppleServerHome =
        _selectedIndex == 0 &&
        !widget.session.isLoading &&
        widget.session.servers.isNotEmpty &&
        _data.server != null &&
        _activeCustomPage == null &&
        _activeSourcePage == null;
    return usesAppleServerHome
        ? _appleHomeBackground(context)
        : _selectedIndex == 0 &&
              widget.preferences.cupertinoBackgroundStyle ==
                  CupertinoBackgroundStyle.dynamicColor
        ? _homeArtwork.value.color ??
              CoveCupertinoColors.baseBackground(context)
        : CoveCupertinoColors.baseBackground(context);
  }

  Color _appleHomeBackground(BuildContext context) {
    final base = Theme.of(context).colorScheme.surface;
    if (!widget.preferences.showFeaturedCarousel ||
        widget.preferences.cupertinoBackgroundStyle ==
            CupertinoBackgroundStyle.defaultColor) {
      return base;
    }
    final featured = _appleFeaturedItems();
    if (featured.isEmpty) return base;
    final index = _heroIndex.clamp(0, featured.length - 1);
    final edge =
        _appleHeroColors[_appleHeroPaletteKey(context, featured[index])]?.lower;
    if (edge == null) return base;
    return homeArtworkSurfaceColor(base, edge, Theme.of(context).brightness);
  }

  Future<void> _extractAppleHeroEdgeColor(
    BuildContext context,
    MediaItem item,
    MediaImageRequest request,
    ImageProvider provider,
  ) async {
    final key = homeArtworkPaletteKey(
      requestCacheKey: request.cacheKey,
      brightness: Theme.of(context).brightness,
      backgroundStyle: widget.preferences.cupertinoBackgroundStyle.name,
    );
    if (_appleHeroColors.containsKey(key) ||
        !_appleHeroColorRequests.add(key)) {
      return;
    }
    try {
      final colors = await homeArtworkColors(provider);
      if (!mounted) return;
      _appleHeroColors[key] = (
        lower: colors.lower,
        upper: colors.upper,
        provider: provider,
      );
      if (_appleHeroColors.length > 48) {
        _appleHeroColors.remove(_appleHeroColors.keys.first);
      }
      final featured = _appleFeaturedItems();
      if (_activeCustomPage == null &&
          _activeSourcePage == null &&
          featured.isNotEmpty &&
          _heroIndex < featured.length &&
          _appleHeroPaletteKey(this.context, featured[_heroIndex]) == key) {
        final surface = _appleHomeBackground(this.context);
        _homeSceneRevision.value++;
        if (ModalRoute.of(this.context)?.isCurrent ?? true) {
          _updateHomeArtwork(provider, surface);
        }
      }
    } on Object {
      if (!mounted) return;
      final current = _appleFeaturedItems();
      if (current.isEmpty ||
          _appleHeroPaletteKey(
                this.context,
                current[_heroIndex.clamp(0, current.length - 1)],
              ) !=
              key) {
        return;
      }
      AppleHomeArtworkDiagnostics.record(
        phase: HomeArtworkPhase.paletteUnavailable,
        role: 'featuredHero',
        requestIdentity: request.cacheKey,
        requestUri: request.uri,
        hasBackdropTag: item.backdropImageTag?.trim().isNotEmpty == true,
        hasPrimaryTag: item.primaryImageTag?.trim().isNotEmpty == true,
        hasLogoTag: item.logoImageTag?.trim().isNotEmpty == true,
      );
      // Keep the current theme surface when sampling cannot complete.
    } finally {
      _appleHeroColorRequests.remove(key);
    }
  }

  Future<void> _selectAppleHomeSource(Server server) async {
    if (_activeCustomPage == null && server.id == _data.server?.id) return;
    await _openResource(server);
  }

  void _onAppleHeroPageChanged(int index) {
    if (_heroIndex == index) return;
    _heroIndex = index;
    _homeSceneRevision.value++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _data.server == null ||
          _activeCustomPage != null ||
          _activeSourcePage != null ||
          !(ModalRoute.of(context)?.isCurrent ?? true)) {
        return;
      }
      final featured = _appleFeaturedItems();
      if (_heroIndex >= featured.length) return;
      final colors =
          _appleHeroColors[_appleHeroPaletteKey(context, featured[_heroIndex])];
      if (colors != null) {
        _updateHomeArtwork(colors.provider, _appleHomeBackground(context));
      }
    });
  }

  Widget _appleDefaultServerHome(BuildContext context) {
    final sectionSignals = [
      _data.sectionListenable(CupertinoMediaSection.featured),
      _data.sectionListenable(CupertinoMediaSection.libraries),
      _data.summaryListenable,
      _homeSceneRevision,
      widget.preferences,
    ];
    return AppleMaterialTheme(
      child: AnimatedBuilder(
        animation: Listenable.merge(sectionSignals),
        builder: (context, _) {
          final server = _data.server;
          if (server == null) return const SizedBox.shrink();
          final rawLibraries =
              _data.sections[CupertinoMediaSection.libraries]?.data ??
              const <MediaItem>[];
          final libraries = server.arrangeLibraries(
            rawLibraries,
            (library) => library.id,
          );
          final summaryController = _data.summary;
          final summary = summaryController?.data;
          final featured = _appleFeaturedItems();
          final background = _appleHomeBackground(context);
          final activeHero = featured.isEmpty
              ? null
              : featured[_heroIndex.clamp(0, featured.length - 1)];
          final heroKey =
              activeHero == null || !widget.preferences.showFeaturedCarousel
              ? null
              : _appleHeroPaletteKey(context, activeHero);
          final heroColors = heroKey == null ? null : _appleHeroColors[heroKey];
          final immersiveHeroBackground =
              heroKey != null &&
                  AppleHomeCanvas.usesPortraitPhoneLayout(context)
              ? widget.preferences.cupertinoBackgroundStyle ==
                        CupertinoBackgroundStyle.dynamicColor
                    ? background
                    : homeImmersiveHeroColor(heroColors?.lower)
              : null;
          _scheduleDefaultArtworkSync(heroKey, heroColors, background);
          return AppleHomeScene(
            footer: _editPageButton(),
            server: server,
            sources: widget.session.servers,
            featured: featured,
            heroMetadata:
                activeHero != null && widget.preferences.showFeaturedCarousel
                ? _data.heroMetadata(server, activeHero)
                : null,
            showFeaturedCarousel: widget.preferences.showFeaturedCarousel,
            data: _data,
            libraries: libraries,
            showStatistics: widget.preferences.showServerStatistics,
            statistics: summary == null
                ? const []
                : [
                    ('电影', summary.movies),
                    ('剧集', summary.series),
                    ('集数', summary.episodes),
                  ],
            statisticsLoading:
                summary == null &&
                (summaryController == null || summaryController.isLoading),
            statisticsFailed:
                summaryController?.error != null && summary == null,
            featuredState:
                _data.sections[CupertinoMediaSection.featured] ??
                const AsyncSnapshot<List<MediaItem>>.waiting(),
            librariesState:
                _data.sections[CupertinoMediaSection.libraries] ??
                const AsyncSnapshot<List<MediaItem>>.waiting(),
            scrollController: _homeScrollController,
            heroController: _heroController,
            activeHeroIndex: _heroIndex,
            backgroundColor: background,
            immersiveHeroBackground: immersiveHeroBackground,
            artworkBackground:
                widget.preferences.showFeaturedCarousel &&
                    widget.preferences.cupertinoBackgroundStyle ==
                        CupertinoBackgroundStyle.artwork
                ? heroColors?.provider
                : null,
            statusBarBackground: widget.preferences.showFeaturedCarousel
                ? immersiveHeroBackground ?? heroColors?.upper ?? background
                : background,
            onOpen: _open,
            onResume: (item) => _resume(server, item),
            onOpenLibrary: (library) =>
                _openLibraryPage(context, server, library),
            onHeroImageProvider: (item, request, provider) => unawaited(
              _extractAppleHeroEdgeColor(context, item, request, provider),
            ),
            onHeroPageChanged: _onAppleHeroPageChanged,
            onSelectSource: (source) =>
                unawaited(_selectAppleHomeSource(source)),
            onManageHome: () => unawaited(_showPageManager()),
            phoneSourceControl: CoveCupertinoLayout.usesAndroidStyle(context)
                ? _sourcePill(context)
                : null,
            onRefresh: _data.refresh,
            onRetrySection: (section) => unawaited(_data.load(section)),
            onRetryLibrary: (library) =>
                unawaited(_data.reloadLibrary(library)),
            onRetryStatistics: () {
              final summary = _data.summary;
              if (summary != null) unawaited(summary.refresh());
            },
          );
        },
      ),
    );
  }

  Widget _homeFooter(BuildContext context) => AnimatedBuilder(
    animation: _data.summaryListenable,
    builder: (context, _) => _homeFooterContent(context),
  );

  Widget _homeFooterContent(BuildContext context) {
    final summary = _data.summary;
    final counts = summary?.data;
    return Column(
      children: [
        if (widget.preferences.showServerStatistics) ...[
          if (counts != null)
            Row(
              children: [
                for (final entry in [
                  ('电影', counts.movies),
                  ('剧集', counts.series),
                  ('集数', counts.episodes),
                ])
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          context.l10n.text(entry.$1),
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.$2}',
                          style: CoveTextStyle.title3
                              .of(context, emphasized: true)
                              .copyWith(
                                color: CoveCupertinoColors.primaryText(context),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    ),
                  ),
              ],
            )
          else if (summary?.isLoading == true)
            const SizedBox.square(
              dimension: 18,
              child: material.CircularProgressIndicator.adaptive(
                strokeWidth: 2,
              ),
            )
          else
            AppleHomeStatus(
              message: '暂时无法读取媒体库统计',
              onRetry: summary == null
                  ? null
                  : () => unawaited(summary.refresh()),
            ),
          const SizedBox(height: 56),
        ],
        material.TextButton.icon(
          onPressed: _showPageManager,
          icon: const Icon(material.Icons.edit_outlined, size: 18),
          label: Text(context.l10n.text('编辑页面')),
        ),
      ],
    );
  }
}
