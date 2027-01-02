part of 'cupertino_custom_home_page.dart';

extension _RailNavigation on _CupertinoCustomHomePageState {
  Widget _railHeader(
    BuildContext context,
    CupertinoHomeComponentConfiguration component,
    CupertinoHomeDataSourceConfiguration source,
    CupertinoHomeContentSnapshot? snapshot,
    String title,
    double topPadding,
    Widget? trailing,
    ({Server server, MediaItem library})? sourceLibrary,
  ) => Padding(
    padding: EdgeInsets.only(top: topPadding, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppleHomeTypography.section(context),
          ),
        ),
        if (snapshot != null &&
            snapshot.source.provider == CupertinoHomeDataProvider.script &&
            snapshot.source.parameters.containsKey('__covePaging')) ...[
          for (final delta in [-1, 1])
            material.IconButton(
              tooltip: delta == 1 ? '下一页' : '上一页',
              icon: Icon(
                delta == 1
                    ? material.Icons.chevron_right
                    : material.Icons.chevron_left,
              ),
              onPressed:
                  snapshot.isWaiting ||
                      snapshot.source.page + delta < 1 ||
                      snapshot.source.page + delta > 500 ||
                      delta == 1 && !snapshot.hasData
                  ? null
                  : () => _content.load(
                      component.id,
                      snapshot.source.copyWith(
                        page: snapshot.source.page + delta,
                      ),
                      force: false,
                    ),
            ),
        ],
        if (sourceLibrary?.library.recursiveItemCount case final count?)
          Text(
            '$count 项',
            style: AppleHomeTypography.metadata(
              context,
              material.Theme.of(context).colorScheme.surface,
            ),
          ),
        ?trailing,
        if (source.provider == CupertinoHomeDataProvider.tmdb)
          TmdbRailControls(
            weeklyQuery:
                component.dataSource.tmdbQuery ==
                    CupertinoHomeTmdbQuery.trending
                ? CupertinoHomeTmdbQuery.trending
                : CupertinoHomeTmdbQuery.weeklyTrend,
            source: source,
            onChanged: (next) => _content.selectRail(component.id, next),
            onMore: () => _browse(title, source),
          ),
        if (sourceLibrary != null)
          material.IconButton(
            tooltip: '打开媒体库',
            onPressed: () => widget.onOpenLibrary(
              sourceLibrary.server,
              sourceLibrary.library,
            ),
            icon: const Icon(material.Icons.chevron_right_rounded),
          ),
      ],
    ),
  );

  void _browse(String title, CupertinoHomeDataSourceConfiguration source) {
    Navigator.of(context).push(
      coveCupertinoPageRoute<void>(
        context,
        builder: (_) => TmdbDiscoverBrowsePage(
          title: title,
          source: source,
          client: _content.tmdb,
          preferences: widget.preferences,
          onOpen: _openTmdb,
        ),
      ),
    );
  }

  void _openCategory(HomeCategoryContent entry) {
    if (entry.category.source.provider == CupertinoHomeDataProvider.tmdb) {
      _browse(entry.category.title, entry.category.source);
      return;
    }
    if (entry.server != null) {
      widget.onOpenLibrary(entry.server!, entry.library!);
      return;
    }
    Navigator.of(context).push(
      coveCupertinoPageRoute<void>(
        context,
        builder: (context) => CoveCupertinoPage(
          title: entry.category.title,
          role: CoveCupertinoPageRole.standard,
          children: [
            if (entry.publicItems.isEmpty)
              const AppleHomeStatus(message: '当前分类没有内容')
            else
              GridView.builder(
                primary: false,
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 168,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 10,
                  childAspectRatio: .57,
                ),
                itemCount: entry.publicItems.length,
                itemBuilder: (context, index) {
                  final item = entry.publicItems[index];
                  return GestureDetector(
                    onTap: () => _openTmdb(item),
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRSuperellipse(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox.expand(
                              child: CupertinoPublicImage(
                                item: item,
                                preferences: widget.preferences,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
