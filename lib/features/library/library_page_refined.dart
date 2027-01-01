part of 'library_page.dart';

extension _RefinedLibraryCupertino on _LibraryPageState {
  Widget _refinedCupertinoHeaderSliver(BuildContext context) {
    final compact = CoveCupertinoLayout.usesAndroidStyle(context);
    final page = _page;
    final int? count = page == null || _isLoading
        ? null
        : _view == _LibraryView.genres
        ? _facets.genres.length
        : page.total;
    final header = ColoredBox(
      color: CoveCupertinoColors.background(context),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            CoveCupertinoLayout.pageHorizontalInset(context),
            CoveCupertinoTokens.pageTopInset,
            CoveCupertinoLayout.pageHorizontalInset(context),
            8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              prism.LiquidGlassGroup(
                child: Row(
                  children: [
                    CoveCupertinoGlassIconButton(
                      icon: cupertino.CupertinoIcons.back,
                      label: context.l10n.text('返回'),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                    if (compact)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.library.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CoveCupertinoTypography.navigationTitle(
                                  context,
                                ),
                              ),
                              Text(
                                [
                                  widget.server.displayName,
                                  if (count != null) '$count',
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CoveCupertinoTypography.metadata(
                                  context,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    if (page != null && (_isLoading || _error != null)) ...[
                      if (_isLoading)
                        const SizedBox.square(
                          dimension: CoveCupertinoTokens.controlSize,
                          child: Center(
                            child: cupertino.CupertinoActivityIndicator(
                              radius: 8,
                            ),
                          ),
                        )
                      else
                        _cupertinoHeaderButton(
                          context,
                          cupertino.CupertinoIcons.refresh,
                          context.l10n.text('刷新媒体库'),
                          _reload,
                        ),
                      const SizedBox(width: 8),
                    ],
                    CoveCupertinoFloatingSurface(
                      borderRadius: BorderRadius.circular(20),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _cupertinoHeaderButton(
                            context,
                            cupertino.CupertinoIcons.search,
                            context.l10n.text('搜索'),
                            _openSearch,
                          ),
                          _cupertinoSortMenu(context),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 16),
                Text(
                  widget.library.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.rootTitle(context),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    CoveCupertinoServerIcon(server: widget.server, size: 18),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        widget.server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ),
                    if (count != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${context.l10n.text('共')} $count',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return compact
        ? PinnedHeaderSliver(child: header)
        : SliverToBoxAdapter(child: header);
  }

  Widget _refinedCupertinoFilterSummary(
    BuildContext context,
    List<String> labels,
  ) => Padding(
    padding: EdgeInsets.fromLTRB(
      CoveCupertinoLayout.pageHorizontalInset(context),
      0,
      CoveCupertinoLayout.pageHorizontalInset(context),
      2,
    ),
    child: Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final label in labels)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: cupertino.CupertinoColors.tertiarySystemFill
                          .resolveFrom(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      label,
                      style: CoveCupertinoTypography.metadata(context).copyWith(
                        color: cupertino.CupertinoColors.label.resolveFrom(
                          context,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Semantics(
          button: true,
          label: context.l10n.text('清除筛选与排序'),
          child: cupertino.CupertinoButton(
            minimumSize: const Size.square(40),
            padding: EdgeInsets.zero,
            onPressed: _clearOptions,
            child: Icon(
              cupertino.CupertinoIcons.xmark_circle_fill,
              size: 19,
              color: cupertino.CupertinoColors.secondaryLabel.resolveFrom(
                context,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _refinedCupertinoBodySliver(
    BuildContext context,
    MediaItemPage? page,
    List<MediaItem> items,
  ) {
    if (_view == _LibraryView.genres &&
        page != null &&
        _facets.genres.isNotEmpty) {
      return _refinedCupertinoGenresSliver(context);
    }
    if (_view == _LibraryView.genres || page == null || items.isEmpty) {
      return _cupertinoBodySliver(context, page, items);
    }
    return _refinedCupertinoItemsSliver(context, items);
  }

  int _maxCupertinoColumns(BuildContext context, bool landscape) {
    if (CoveCupertinoLayout.isAndroidPad(context)) return landscape ? 6 : 10;
    return landscape ? 5 : 7;
  }

  Widget _refinedCupertinoGenresSliver(BuildContext context) => SliverPadding(
    padding: EdgeInsets.fromLTRB(
      CoveCupertinoLayout.pageHorizontalInset(context),
      6,
      CoveCupertinoLayout.pageHorizontalInset(context),
      44 +
          CoveFloatingNavigationInsets.bottomOf(context) +
          (CoveCupertinoLayout.isAndroidPad(context)
              ? MediaQuery.viewPaddingOf(context).bottom
              : 0),
    ),
    sliver: SliverLayoutBuilder(
      builder: (context, constraints) {
        final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
        final textScaler = MediaQuery.textScalerOf(context);
        const spacing = CoveCupertinoTokens.posterCardSpacing;
        final minimumWidth =
            (landscape
                ? 152.0
                : (CoveCupertinoLayout.isAndroidPad(context) ? 106.0 : 100.0)) *
            textScaler.scale(14) /
            14;
        final columns =
            ((constraints.crossAxisExtent + spacing) / (minimumWidth + spacing))
                .floor()
                .clamp(1, _maxCupertinoColumns(context, landscape))
                .toInt();
        final width =
            (constraints.crossAxisExtent - (columns - 1) * spacing) / columns;
        final height =
            width / (landscape ? 16 / 9 : 2 / 3) +
            11 +
            textScaler.scale(14) * 1.2 * 2;
        return SliverGrid.builder(
          itemCount: _facets.genres.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 16,
            crossAxisSpacing: spacing,
            childAspectRatio: width / height,
          ),
          itemBuilder: (context, index) {
            final genre = _facets.genres[index];
            final samples = _programItems
                .where((item) => item.genres.contains(genre))
                .take(4)
                .toList(growable: false);
            return cupertino.CupertinoButton(
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              alignment: Alignment.topLeft,
              pressedOpacity: .72,
              onPressed: () => _openGenre(genre),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: landscape ? 16 / 9 : 2 / 3,
                    child: ClipRSuperellipse(
                      borderRadius: BorderRadius.circular(
                        landscape
                            ? CoveCupertinoTokens.thumbnailRadius
                            : CoveCupertinoTokens.posterRadius,
                      ),
                      child: _cupertinoGenreMosaic(
                        context,
                        samples,
                        landscape: landscape,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    genre,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.body(context)
                        .copyWith(fontSize: 14, height: 1.2),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );

  Widget _refinedCupertinoItemsSliver(
    BuildContext context,
    List<MediaItem> items,
  ) {
    final padding = EdgeInsets.fromLTRB(
      CoveCupertinoLayout.pageHorizontalInset(context),
      6,
      CoveCupertinoLayout.pageHorizontalInset(context),
      44 +
          CoveFloatingNavigationInsets.bottomOf(context) +
          (CoveCupertinoLayout.isAndroidPad(context)
              ? MediaQuery.viewPaddingOf(context).bottom
              : 0),
    );
    if (_layout == _LibraryLayout.list) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList.builder(
          itemCount: items.length + (_isLoadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == items.length) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: cupertino.CupertinoActivityIndicator()),
              );
            }
            final item = items[index];
            return Column(
              children: [
                _cupertinoItemMenu(
                  item,
                  _refinedCupertinoListTile(context, item),
                ),
                if (index < items.length - 1)
                  Container(
                    height: .5,
                    color: cupertino.CupertinoColors.separator.resolveFrom(
                      context,
                    ),
                  ),
              ],
            );
          },
        ),
      );
    }
    return SliverPadding(
      padding: padding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final landscape =
              _cardOrientation == _LibraryCardOrientation.landscape;
          final textScaler = MediaQuery.textScalerOf(context);
          final scale = textScaler.scale(14) / 14;
          const spacing = CoveCupertinoTokens.posterCardSpacing;
          final minimumWidth =
              (landscape
                  ? 152.0
                  : (CoveCupertinoLayout.isAndroidPad(context)
                        ? 106.0
                        : 100.0)) *
              scale;
          final columns =
              ((constraints.crossAxisExtent + spacing) /
                      (minimumWidth + spacing))
                  .floor()
                  .clamp(1, _maxCupertinoColumns(context, landscape))
                  .toInt();
          final width =
              (constraints.crossAxisExtent - (columns - 1) * spacing) / columns;
          final captionHeight =
              8 +
              textScaler.scale(15) * 1.25 +
              3 +
              textScaler.scale(12) * 16 / 12 +
              4;
          final height = width / (landscape ? 16 / 9 : 2 / 3) + captionHeight;
          return SliverGrid.builder(
            itemCount: items.length + (_isLoadingMore ? 1 : 0),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 16,
              crossAxisSpacing: spacing,
              childAspectRatio: width / height,
            ),
            itemBuilder: (context, index) {
              if (index == items.length) {
                return const Center(
                  child: cupertino.CupertinoActivityIndicator(),
                );
              }
              final item = items[index];
              return _cupertinoItemMenu(
                item,
                _refinedCupertinoPosterCard(
                  context,
                  item,
                  landscape: landscape,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _cupertinoItemMenu(MediaItem item, Widget child) => CupertinoMediaMenu(
    server: widget.server,
    item: item,
    onOpen: () => _open(item),
    onPlay: () => _open(item, autoplay: true),
    onChanged: () {
      if (mounted) {
        unawaited(_load(reset: true, preservePosition: true));
      }
    },
    child: _withContextMenu(item, child),
  );

  Widget _refinedCupertinoListTile(
    BuildContext context,
    MediaItem item,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final landscape = _cardOrientation == _LibraryCardOrientation.landscape;
      final imageWidth = landscape
          ? (constraints.maxWidth * .36).clamp(72.0, 132.0).toDouble()
          : (constraints.maxWidth * .22).clamp(60.0, 78.0).toDouble();
      final overview = item.overview?.trim() ?? '';
      return cupertino.CupertinoButton(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(vertical: 9),
        pressedOpacity: .72,
        onPressed: () => _open(item),
        child: Row(
          children: [
            SizedBox(
              width: imageWidth,
              child: AspectRatio(
                aspectRatio: landscape ? 16 / 9 : 2 / 3,
                child: _refinedCupertinoArtwork(context, item, landscape),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.body(context),
                  ),
                  if (item.year != null || item.rating != null) ...[
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 7,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.year != null)
                          Text(
                            '${item.year}',
                            style: CoveCupertinoTypography.metadata(context),
                          ),
                        if (item.rating != null)
                          CoveCupertinoSearchRatingBadge(rating: item.rating!),
                      ],
                    ),
                  ],
                  if (item.genres.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      item.genres.take(2).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ],
                  if (overview.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      overview,
                      maxLines: landscape ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context)
                          .copyWith(height: 1.3),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _refinedCupertinoPosterCard(
    BuildContext context,
    MediaItem item, {
    required bool landscape,
  }) => cupertino.CupertinoButton(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    alignment: Alignment.topLeft,
    pressedOpacity: .72,
    onPressed: () => _open(item),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: landscape ? 16 / 9 : 2 / 3,
          child: _refinedCupertinoArtwork(
            context,
            item,
            landscape,
            showRatingBadge: true,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.subheadline
              .of(context, emphasized: true)
              .copyWith(
                color: CoveCupertinoColors.primaryText(context),
                height: 1.25,
              ),
        ),
        if (item.year != null) ...[
          const SizedBox(height: 3),
          Text(
            '${item.year}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveCupertinoTypography.metadata(context),
          ),
        ],
      ],
    ),
  );

  Widget _refinedCupertinoArtwork(
    BuildContext context,
    MediaItem item,
    bool landscape, {
    bool showRatingBadge = false,
  }) {
    final progress = CoveCupertinoSearchMediaCard.progressOf(item);
    final showCounts = AppDisplayLayoutScope.showSeriesEpisodeCountsOf(context);
    final count = item.isSeries && showCounts ? item.unplayedItemCount : null;
    final playedSeries =
        item.isSeries &&
        showCounts &&
        item.isPlayed &&
        (count == null || count == 0);
    final rating =
        showRatingBadge &&
            !landscape &&
            AppDisplayLayoutScope.showPosterRatingsOf(context)
        ? item.rating
        : null;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(
        landscape
            ? CoveCupertinoTokens.thumbnailRadius
            : CoveCupertinoTokens.posterRadius,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _cupertinoMediaImage(context, item, landscape: landscape),
          if (progress != null && progress > 0)
            Align(
              alignment: Alignment.bottomLeft,
              child: FractionallySizedBox(
                widthFactor: progress,
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.primary,
                  child: const SizedBox(height: 3),
                ),
              ),
            ),
          if (!landscape && count != null && count > 0)
            PositionedDirectional(
              top: 6,
              end: 6,
              child: _cupertinoGridBadge(
                context,
                label: '未看 $count 集',
                value: '$count',
              ),
            )
          else if (!landscape && playedSeries)
            PositionedDirectional(
              top: 6,
              end: 6,
              child: _cupertinoGridBadge(context, label: '已看', value: '✓'),
            ),
          if (rating != null)
            PositionedDirectional(
              bottom: 7,
              end: 6,
              child: _cupertinoGridBadge(
                context,
                label: '评分 ${rating.toStringAsFixed(1)}',
                value: rating.toStringAsFixed(1),
              ),
            ),
        ],
      ),
    );
  }
}
