part of 'cupertino_search_page.dart';

enum _PublicSearchMode { titles, people }

class CupertinoSearchSourcePicker extends StatefulWidget {
  const CupertinoSearchSourcePicker({
    super.key,
    required this.servers,
    required this.includeTmdb,
    required this.selectedSourceIds,
    required this.defaultSourceIds,
    required this.tmdbSourceId,
    this.widgets = const {},
    this.scrollController,
  });

  final List<Server> servers;
  final bool includeTmdb;
  final Set<String> selectedSourceIds;
  final Set<String> defaultSourceIds;
  final String tmdbSourceId;
  final Map<String, String> widgets;
  final ScrollController? scrollController;

  @override
  State<CupertinoSearchSourcePicker> createState() =>
      _CupertinoSearchSourcePickerState();
}

class _CupertinoSearchSourcePickerState
    extends State<CupertinoSearchSourcePicker> {
  late Set<String> _selected = Set<String>.of(widget.selectedSourceIds);

  Set<String> get _allSourceIds => {
    if (widget.includeTmdb) widget.tmdbSourceId,
    ...widget.widgets.keys,
    for (final server in widget.servers) server.id,
  };

  void _toggle(String sourceId) {
    setState(() {
      if (!_selected.add(sourceId)) _selected.remove(sourceId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = material.Theme.of(context).colorScheme;
    return CoveModalSheetContent(
      title: context.l10n.text('来源'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      scrollController: widget.scrollController,
      contentPadding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${context.l10n.text('搜索来源')}  ${_selected.intersection(_allSourceIds).length}/${_allSourceIds.length}',
                  style: CoveCupertinoTypography.status(context),
                ),
              ),
              CupertinoButton(
                foregroundColor: scheme.primary,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () => setState(() => _selected = _allSourceIds),
                child: Text(context.l10n.text('全选')),
              ),
              CupertinoButton(
                foregroundColor: scheme.primary,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () => setState(
                  () => _selected = _allSourceIds.difference(_selected),
                ),
                child: Text(context.l10n.text('反选')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          CoveCupertinoGroupedSurface(
            child: Column(
              children: [
                for (final entry in widget.widgets.entries)
                  _sourceRow(
                    context,
                    sourceId: entry.key,
                    label: entry.value,
                    leading: Icon(
                      CupertinoIcons.square_grid_2x2,
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
                  ),
                if (widget.includeTmdb) ...[
                  _sourceRow(
                    context,
                    sourceId: widget.tmdbSourceId,
                    label: 'TMDB',
                    leading: _tmdbIcon(context),
                  ),
                  if (widget.servers.isNotEmpty) _sourceDivider(context),
                ],
                for (var index = 0; index < widget.servers.length; index++) ...[
                  _sourceRow(
                    context,
                    sourceId: widget.servers[index].id,
                    label: widget.servers[index].displayName,
                    leading: CoveCupertinoServerIcon(
                      server: widget.servers[index],
                    ),
                  ),
                  if (index < widget.servers.length - 1)
                    _sourceDivider(context),
                ],
              ],
            ),
          ),
        ],
      ),
      footerPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      footer: Row(
        children: [
          Expanded(
            child: CupertinoButton(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              borderRadius: BorderRadius.circular(999),
              color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
              onPressed: () => setState(
                () => _selected = Set<String>.of(widget.defaultSourceIds),
              ),
              child: Text(
                context.l10n.text('重置为默认'),
                style: CoveCupertinoTypography.body(context),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: CupertinoButton(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              borderRadius: BorderRadius.circular(999),
              color: scheme.primary,
              disabledColor: scheme.primary.withValues(alpha: .35),
              onPressed: _selected.intersection(_allSourceIds).isEmpty
                  ? null
                  : () =>
                        Navigator.of(context)
                            .pop(_selected.intersection(_allSourceIds)),
              child: Text(
                context.l10n.text('完成'),
                style: CoveCupertinoTypography.body(context)
                    .copyWith(color: scheme.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceRow(
    BuildContext context, {
    required String sourceId,
    required String label,
    required Widget leading,
  }) {
    final selected = _selected.contains(sourceId);
    final scheme = material.Theme.of(context).colorScheme;
    return Semantics(
      checked: selected,
      button: true,
      label: label,
      onTap: () => _toggle(sourceId),
      child: CupertinoButton(
        minimumSize: const Size.fromHeight(56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        alignment: Alignment.centerLeft,
        onPressed: () => _toggle(sourceId),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.body(context),
              ),
            ),
            const SizedBox(width: 10),
            ExcludeSemantics(
              child: CupertinoCheckbox(
                activeColor: scheme.primary,
                checkColor: scheme.onPrimary,
                value: selected,
                onChanged: (_) => _toggle(sourceId),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sourceDivider(BuildContext context) => Container(
    height: .5,
    margin: const EdgeInsetsDirectional.only(start: 58),
    color: CoveCupertinoColors.hairline(context),
  );

  Widget _tmdbIcon(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
      shape: BoxShape.circle,
    ),
    child: SizedBox.square(
      dimension: 32,
      child: Icon(
        CupertinoIcons.globe,
        size: 17,
        color: CoveCupertinoColors.secondaryText(context),
      ),
    ),
  );
}

class _ServerSearchResult {
  const _ServerSearchResult(this.server, this.items, [this.error]);

  final Server server;
  final List<MediaItem> items;
  final Object? error;
}

class _ServerPeopleSearchResult {
  const _ServerPeopleSearchResult(this.server, this.people, [this.error]);

  final Server server;
  final List<MediaPerson> people;
  final Object? error;
}

class CupertinoServerSearchResultsPage extends StatelessWidget {
  const CupertinoServerSearchResultsPage({
    super.key,
    required this.server,
    required this.query,
    required this.items,
  });

  final Server server;
  final String query;
  final List<MediaItem> items;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '搜索结果',
    role: CoveCupertinoPageRole.standard,
    header: _useAndroidSearchPosters(context)
        ? Row(
            children: [
              CoveCupertinoGlassIconButton(
                icon: CupertinoIcons.back,
                label: '返回',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  query,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CoveCupertinoTypography.navigationTitle(context),
                ),
              ),
            ],
          )
        : null,
    children: [
      if (!_useAndroidSearchPosters(context))
        CoveCupertinoSearchStatusCard(
          title: server.displayName,
          subtitle: '搜索“$query” · ${items.length} 条结果',
          icon: CupertinoIcons.square_stack_3d_up,
        ),
      if (_useAndroidSearchPosters(context))
        _SearchPosterGrid(
          itemCount: items.length,
          itemBuilder: (context, index, width) => _serverSearchPoster(
            context,
            server,
            items[index],
            items[index].title,
            AppDisplayLayoutScope.showSearchTechnicalTagsOf(context),
            width,
          ),
        )
      else
        for (var index = 0; index < items.length; index++) ...[
          if (index > 0)
            Container(height: .5, color: CoveCupertinoColors.hairline(context)),
          CoveCupertinoSearchMediaRow(
            image: CoveCupertinoMediaImage(
              server: server,
              item: items[index],
              landscape: true,
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.thumbnailRadius,
              ),
            ),
            title: items[index].title,
            metadata: CoveCupertinoSearchMediaCard.metadataOf(
              items[index],
              showTechnicalTags:
                  AppDisplayLayoutScope.showSearchTechnicalTagsOf(context),
            ),
            rating: items[index].rating,
            progress: CoveCupertinoSearchMediaCard.progressOf(items[index]),
            onTap: () => Navigator.of(context).pushNamed(
              AppRoutes.detail,
              arguments: ServerMediaItemArguments(
                server: server,
                item: items[index],
              ),
            ),
          ),
        ],
    ],
  );
}

class CupertinoPublicSearchResultsPage extends StatelessWidget {
  const CupertinoPublicSearchResultsPage({
    super.key,
    required this.query,
    required this.items,
    required this.session,
    required this.tmdbToken,
    this.preferences,
  });

  final String query;
  final List<TmdbDiscoveryItem> items;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '搜索结果',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoSearchStatusCard(
        title: 'TMDB',
        subtitle: '搜索“$query” · ${items.length} 条结果',
        icon: CupertinoIcons.globe,
      ),
      _CupertinoPublicMediaResults(
        items: items,
        session: session,
        tmdbToken: tmdbToken,
        preferences: preferences,
      ),
    ],
  );
}

class CupertinoPublicPeopleResultsPage extends StatelessWidget {
  const CupertinoPublicPeopleResultsPage({
    super.key,
    required this.query,
    required this.people,
    required this.tmdbToken,
    this.preferences,
  });

  final String query;
  final List<TmdbPersonSearchItem> people;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '演员结果',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoSearchStatusCard(
        title: '演员',
        subtitle: '搜索“$query” · ${people.length} 条结果',
        icon: CupertinoIcons.person_2,
      ),
      _CupertinoPublicPeopleGrid(
        people: people,
        tmdbToken: tmdbToken,
        preferences: preferences,
      ),
    ],
  );
}

class CupertinoServerPeopleResultsPage extends StatelessWidget {
  const CupertinoServerPeopleResultsPage({
    super.key,
    required this.server,
    required this.query,
    required this.people,
    required this.preferences,
  });

  final Server server;
  final String query;
  final List<MediaPerson> people;
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '演员结果',
    role: CoveCupertinoPageRole.standard,
    children: [
      CoveCupertinoSearchStatusCard(
        title: server.displayName,
        subtitle: '搜索“$query” · ${people.length} 条结果',
        icon: CupertinoIcons.person_2,
      ),
      _CupertinoServerPeopleGrid(
        server: server,
        people: people,
        preferences: preferences,
      ),
    ],
  );
}

class _CupertinoServerPeopleGrid extends StatelessWidget {
  const _CupertinoServerPeopleGrid({
    required this.server,
    required this.people,
    required this.preferences,
  });

  final Server server;
  final List<MediaPerson> people;
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 12.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale = textScaler.scale(13) / 13;
      final columns = ((constraints.maxWidth + spacing) / (96 * scale))
          .floor()
          .clamp(
            scale > 1 ? 2 : 3,
            CoveCupertinoLayout.isAndroidPad(context) ? 10 : 7,
          )
          .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final imageSize = width.clamp(72, 112).toDouble();
      final height =
          imageSize +
          7 +
          textScaler.scale(CoveTextStyle.footnote.size) *
              CoveTextStyle.footnote.leading /
              CoveTextStyle.footnote.size +
          8;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: people.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final person = people[index];
          return _CupertinoServerPersonCard(
            server: server,
            person: person,
            width: width,
            imageSize: imageSize,
            onTap: () => _openPerson(context, person),
          );
        },
      );
    },
  );

  void _openPerson(BuildContext context, MediaPerson person) {
    if (!person.hasId) return;
    Navigator.of(context).push(
      covePageRoute<void>(
        settings: const RouteSettings(name: '/person'),
        preferences: preferences,
        builder: (_) => PersonPage(
          server: server,
          person: person,
          onOpen: (item) => Navigator.of(context).pushNamed(
            AppRoutes.detail,
            arguments: ServerMediaItemArguments(server: server, item: item),
          ),
        ),
      ),
    );
  }
}

class _CupertinoServerPersonCard extends StatelessWidget {
  const _CupertinoServerPersonCard({
    required this.server,
    required this.person,
    required this.onTap,
    this.width = 88,
    this.imageSize = 78,
  });

  final Server server;
  final MediaPerson person;
  final VoidCallback onTap;
  final double width;
  final double imageSize;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Column(
        children: [
          _CupertinoServerPersonImage(
            server: server,
            person: person,
            size: imageSize,
          ),
          const SizedBox(height: 7),
          Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.footnote
                .of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
        ],
      ),
    ),
  );
}

class _CupertinoServerPersonImage extends StatelessWidget {
  const _CupertinoServerPersonImage({
    required this.server,
    required this.person,
    required this.size,
  });

  final Server server;
  final MediaPerson person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.person_fill,
          size: size * .36,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final id = person.id?.trim();
    final tag = person.primaryImageTag?.trim();
    final image = id == null || id.isEmpty || tag == null || tag.isEmpty
        ? placeholder
        : () {
            final request = MediaImageRequest.primaryForId(
              server,
              itemId: id,
              primaryImageTag: tag,
              imageBaseUrl: person.imageBaseUrl,
              role: MediaImageRole.poster,
              quality: ImageQuality.standard,
            );
            return CovePosterImage(
              imageUrl: request.uri.toString(),
              httpHeaders: request.headers,
              cacheKey: request.cacheKey,
              cacheManager: CoveImageCacheManager.instance,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            );
          }();
    return ClipOval(
      child: SizedBox.square(dimension: size, child: image),
    );
  }
}
