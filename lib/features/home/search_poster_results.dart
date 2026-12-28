part of 'cupertino_search_page.dart';

extension _CupertinoSearchPageStateHelpers on _CupertinoSearchPageState {
  String get _currentTmdbConfiguration =>
      '${widget.preferences.tmdbReadAccessToken}|'
      '${widget.preferences.tmdbApiBaseUrl}|'
      '${widget.preferences.tmdbLanguage}';

  Set<String> _sourceIdsForScope(CoveCupertinoSearchScope scope) =>
      switch (scope) {
        CoveCupertinoSearchScope.myMedia => {
          for (final server in _servers) server.id,
        },
        CoveCupertinoSearchScope.publicContent => {
          if (_client.isConfigured) _CupertinoSearchPageState._tmdbSource,
          ...forwardSearchSources.keys,
        },
      };

  bool _sameSources(Set<String> selected) =>
      selected.length == _selectedSourceIds.length &&
      _selectedSourceIds.containsAll(selected);

  bool _isCurrentSearch(
    int revision,
    String term,
    _PublicSearchMode mode,
    CoveCupertinoSearchScope scope,
    CoveCupertinoSearchMediaType mediaType,
    Set<String> sourceIds,
  ) =>
      mounted &&
      revision == _searchRevision &&
      term == _query.text.trim() &&
      mode == _mode &&
      scope == _scope &&
      mediaType == _mediaType &&
      sourceIds.length == _selectedSourceIds.length &&
      _selectedSourceIds.containsAll(sourceIds);

  Widget _publicMediaSearchSection(
    BuildContext context,
    String term,
    List<TmdbDiscoveryItem> items,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoSearchSectionHeader(
        leading: _publicSourceIcon(context, CupertinoIcons.globe),
        title: 'TMDB',
        onViewAll: () => Navigator.of(context).push(
          coveCupertinoPageRoute<void>(
            context,
            builder: (_) => CupertinoPublicSearchResultsPage(
              query: term,
              items: items,
              session: widget.session,
              tmdbToken: widget.preferences.tmdbReadAccessToken,
              preferences: widget.preferences,
            ),
          ),
        ),
      ),
      if (_useAndroidSearchPosters(context))
        _SearchPosterStrip(
          itemCount: items.length,
          itemBuilder: (context, index, width) => _publicSearchPoster(
            context,
            items[index],
            widget.session,
            widget.preferences.tmdbReadAccessToken,
            widget.preferences,
            width,
          ),
        )
      else
        ..._resultRows(context, [
          for (final item in items.take(8))
            CoveCupertinoSearchMediaRow(
              image: _publicLandscapeImage(context, item, widget.preferences),
              title: item.title,
              metadata: _publicMediaMetadata(item),
              rating: item.rating,
              onTap: () => Navigator.of(context).push(
                coveCupertinoPageRoute<void>(
                  context,
                  builder: (_) => CupertinoPublicDetail(
                    item: item,
                    session: widget.session,
                    tmdbToken: widget.preferences.tmdbReadAccessToken,
                    preferences: widget.preferences,
                  ),
                ),
              ),
            ),
        ]),
    ],
  );

  Widget _serverMediaSearchSection(
    BuildContext context,
    String term,
    _ServerSearchResult result,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CoveCupertinoSearchSectionHeader(
        leading: _useAndroidSearchPosters(context)
            ? null
            : CoveCupertinoServerIcon(server: result.server, size: 24),
        title: result.server.displayName,
        actionLabel: _useAndroidSearchPosters(context)
            ? result.items.length >= 50
                  ? '≥50'
                  : '${result.items.length}'
            : '查看全部',
        actionSemanticLabel: _useAndroidSearchPosters(context) ? '查看全部' : null,
        onViewAll: result.items.isEmpty
            ? null
            : () => Navigator.of(context).push(
                coveCupertinoPageRoute<void>(
                  context,
                  builder: (_) => CupertinoServerSearchResultsPage(
                    server: result.server,
                    query: term,
                    items: result.items,
                  ),
                ),
              ),
      ),
      if (result.items.isEmpty && result.error != null)
        CoveCupertinoStatus(
          message: '此来源暂时无法搜索',
          onRetry: () => unawaited(_search(retryFailed: true)),
        )
      else if (_useAndroidSearchPosters(context))
        _SearchPosterStrip(
          itemCount: result.items.length,
          itemBuilder: (context, index, width) => _serverSearchPoster(
            context,
            result.server,
            result.items[index],
            result.items[index].name,
            widget.preferences.showSearchTechnicalTags,
            width,
            onChanged: () {
              if (mounted) unawaited(_search());
            },
          ),
        )
      else
        ..._resultRows(context, [
          for (final item in result.items.take(8))
            CoveCupertinoSearchMediaRow(
              image: CoveCupertinoMediaImage(
                server: result.server,
                item: item,
                landscape: true,
                borderRadius: BorderRadius.circular(
                  CoveCupertinoTokens.thumbnailRadius,
                ),
              ),
              title: item.name,
              metadata: CoveCupertinoSearchMediaCard.metadataOf(
                item,
                showTechnicalTags: widget.preferences.showSearchTechnicalTags,
              ),
              rating: item.rating,
              progress: CoveCupertinoSearchMediaCard.progressOf(item),
              onTap: () => Navigator.of(context).pushNamed(
                AppRoutes.detail,
                arguments: ServerMediaItemArguments(
                  server: result.server,
                  item: item,
                ),
              ),
            ),
        ]),
    ],
  );

  /// 行卡列表之间垫半透明 hairline,缩进到信息列起点,与 iOS 分组列表一致。
  List<Widget> _resultRows(BuildContext context, List<Widget> rows) => [
    for (var index = 0; index < rows.length; index++) ...[
      if (index > 0)
        LayoutBuilder(
          builder: (context, constraints) => Container(
            height: 0.5,
            margin: EdgeInsetsDirectional.only(
              start:
                  (constraints.maxWidth * .36)
                      .clamp(72.0, CoveCupertinoSearchMediaRow.thumbnailWidth)
                      .toDouble() +
                  CoveCupertinoSearchMediaRow.contentGap,
            ),
            color: CoveCupertinoColors.hairline(context),
          ),
        ),
      rows[index],
    ],
  ];
}

Widget _serverSearchPoster(
  BuildContext context,
  Server server,
  MediaItem item,
  String title,
  bool showTechnicalTags,
  double width, {
  VoidCallback? onChanged,
}) => CupertinoMediaMenu(
  server: server,
  item: item,
  onChanged: onChanged,
  child: _SearchPosterCard(
    width: width,
    image: CoveCupertinoMediaImage(server: server, item: item),
    title: title,
    metadata: CoveCupertinoSearchMediaCard.metadataOf(
      item,
      showTechnicalTags: showTechnicalTags,
    ),
    rating: AppDisplayLayoutScope.showPosterRatingsOf(context)
        ? null
        : item.rating,
    progress: CoveCupertinoSearchMediaCard.progressOf(item),
    onTap: () => Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(server: server, item: item),
    ),
  ),
);

Widget _publicSearchPoster(
  BuildContext context,
  TmdbDiscoveryItem item,
  SessionController session,
  String tmdbToken,
  AppPreferences? preferences,
  double width,
) {
  final path = item.posterPath?.trim().isNotEmpty == true
      ? item.posterPath
      : item.backdropPath;
  final url = tmdbImageUrl(path, size: 'w342', preferences: preferences);
  final placeholder = ColoredBox(
    color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(context),
    child: Center(
      child: Icon(
        CupertinoIcons.film,
        size: 30,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    ),
  );
  return _SearchPosterCard(
    width: width,
    image: url == null
        ? placeholder
        : CovePosterImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          ),
    title: item.title,
    metadata: _publicMediaMetadata(item),
    rating: item.rating,
    onTap: () => Navigator.of(context).push(
      coveCupertinoPageRoute<void>(
        context,
        builder: (_) => CupertinoPublicDetail(
          item: item,
          session: session,
          tmdbToken: tmdbToken,
          preferences: preferences,
        ),
      ),
    ),
  );
}

typedef _SearchPosterBuilder = Widget Function(
  BuildContext context,
  int index,
  double width,
);

class _SearchPosterStrip extends StatelessWidget {
  const _SearchPosterStrip({
    required this.itemCount,
    required this.itemBuilder,
  });

  final int itemCount;
  final _SearchPosterBuilder itemBuilder;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    const titleStyle = CoveTextStyle.subheadline;
    const metadataStyle = CoveTextStyle.caption1;
    final width =
        CoveCupertinoTokens.posterCardWidth *
        (textScaler.scale(titleStyle.size) / titleStyle.size).clamp(1.0, 2.0);
    final height =
        width / CoveCupertinoTokens.posterAspectRatio +
        7 +
        textScaler.scale(titleStyle.size) *
            titleStyle.leading /
            titleStyle.size *
            2 +
        3 +
        textScaler.scale(metadataStyle.size) *
            metadataStyle.leading /
            metadataStyle.size *
            2;
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: itemCount,
        separatorBuilder: (_, _) =>
            const SizedBox(width: CoveCupertinoTokens.posterCardSpacing),
        itemBuilder: (context, index) => itemBuilder(context, index, width),
      ),
    );
  }
}

class _SearchPosterGrid extends StatelessWidget {
  const _SearchPosterGrid({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final _SearchPosterBuilder itemBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = CoveCupertinoTokens.posterCardSpacing;
      const titleStyle = CoveTextStyle.subheadline;
      final scale =
          (MediaQuery.textScalerOf(context).scale(titleStyle.size) /
                  titleStyle.size)
              .clamp(1.0, 2.0);
      final columns =
          ((constraints.maxWidth + spacing) /
                  (CoveCupertinoTokens.posterCardWidth * scale + spacing))
              .floor()
              .clamp(1, CoveCupertinoLayout.isAndroidPad(context) ? 10 : 7);
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: 16,
        children: [
          for (var index = 0; index < itemCount; index++)
            itemBuilder(context, index, width),
        ],
      );
    },
  );
}

class _SearchPosterCard extends StatelessWidget {
  const _SearchPosterCard({
    required this.width,
    required this.image,
    required this.title,
    required this.metadata,
    required this.onTap,
    this.rating,
    this.progress,
  });

  final double width;
  final Widget image;
  final String title;
  final String metadata;
  final VoidCallback onTap;
  final double? rating;
  final double? progress;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      alignment: Alignment.topLeft,
      pressedOpacity: .72,
      onPressed: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: CoveCupertinoTokens.posterAspectRatio,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.posterRadius,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  if (rating != null)
                    PositionedDirectional(
                      end: 6,
                      bottom: 6,
                      child: CoveCupertinoSearchRatingBadge(rating: rating!),
                    ),
                  if (progress != null && progress! > 0)
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress!.clamp(0.0, 1.0),
                        child: ColoredBox(
                          color: CoveCupertinoColors.selectionAccent(context),
                          child: const SizedBox(height: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
          if (metadata.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              metadata,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.caption1
                  .of(context)
                  .copyWith(color: CoveCupertinoColors.secondaryText(context)),
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _publicLandscapeImage(
  BuildContext context,
  TmdbDiscoveryItem item,
  AppPreferences? preferences,
) {
  final placeholder = ColoredBox(
    color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(context),
    child: Center(
      child: Icon(
        CupertinoIcons.film,
        size: 30,
        color: CupertinoColors.tertiaryLabel.resolveFrom(context),
      ),
    ),
  );
  final path = item.backdropPath?.trim().isNotEmpty == true
      ? item.backdropPath
      : item.posterPath;
  final url = tmdbImageUrl(path, size: 'w780', preferences: preferences);
  return ClipRSuperellipse(
    borderRadius: BorderRadius.circular(CoveCupertinoTokens.thumbnailRadius),
    child: url == null
        ? placeholder
        : CovePosterImage(
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, _) => placeholder,
            errorWidget: (_, _, _) => placeholder,
          ),
  );
}

String _publicMediaMetadata(TmdbDiscoveryItem item) => [
  if (item.date?.trim().isNotEmpty == true) item.date!.split('-').first,
  item.isMovie ? '电影' : '剧集',
].join(' · ');
