part of 'library_page.dart';

class _WindowsLibraryStickyHeaderDelegate
    extends SliverPersistentHeaderDelegate {
  const _WindowsLibraryStickyHeaderDelegate({required this.builder});

  final WidgetBuilder builder;

  @override
  double get minExtent => 72;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => SizedBox.expand(child: builder(context));

  @override
  bool shouldRebuild(
    covariant _WindowsLibraryStickyHeaderDelegate oldDelegate,
  ) => true;
}

class _WindowsLibraryStickyToolbar extends StatelessWidget {
  const _WindowsLibraryStickyToolbar({
    required this.view,
    required this.onSelectView,
    required this.title,
    required this.total,
    required this.isMusicLibrary,
    required this.type,
    required this.onSelectType,
    required this.watchState,
    required this.onSelectWatchState,
    required this.sort,
    required this.onSelectSort,
    required this.activeFilterCount,
    required this.activeLabels,
    required this.onOpenFilters,
    required this.onClearOptions,
    required this.layout,
    required this.onToggleLayout,
    required this.onOpenSearch,
    required this.onRefresh,
    required this.horizontalPadding,
  });

  final _LibraryView view;
  final ValueChanged<_LibraryView> onSelectView;
  final String title;
  final int? total;
  final bool isMusicLibrary;
  final _LibraryType type;
  final ValueChanged<_LibraryType> onSelectType;
  final _LibraryWatchState watchState;
  final ValueChanged<_LibraryWatchState> onSelectWatchState;
  final _LibrarySort sort;
  final ValueChanged<_LibrarySort> onSelectSort;
  final int activeFilterCount;
  final List<String> activeLabels;
  final VoidCallback onOpenFilters;
  final VoidCallback onClearOptions;
  final _LibraryLayout layout;
  final VoidCallback onToggleLayout;
  final VoidCallback onOpenSearch;
  final VoidCallback onRefresh;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final pageBg = CoveWindowsFluentTokens.pageBackground(brightness);
    final l10n = context.l10n;
    final filtered =
        type != _LibraryType.all ||
        watchState != _LibraryWatchState.all ||
        activeFilterCount > 0;
    Widget menu(
      String id,
      String label,
      List<CoveMenuAction> actions,
      bool selected,
    ) => CoveMenuButton(
      actions: actions,
      builder: (context, open, _) => CoveDesktopPill(
        key: ValueKey('windows-library-$id-pill'),
        selected: selected,
        onPressed: open,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [Text(label), const Icon(Icons.expand_more, size: 17)],
        ),
      ),
    );
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          key: const ValueKey('windows-library-sticky-bar'),
          color: pageBg.withValues(alpha: .9),
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (total != null)
                      Text(
                        '   $total',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 16,
                        ),
                      ),
                  ],
                ),
              ),
              Tooltip(
                message: activeLabels.isEmpty ? '筛选' : activeLabels.join(' · '),
                child: menu('filter', l10n.text('筛选'), [
                  if (!isMusicLibrary && view == _LibraryView.programs)
                    for (final entry in const [
                      (_LibraryType.all, '全部'),
                      (_LibraryType.movies, '电影'),
                      (_LibraryType.series, '剧集'),
                    ])
                      CoveMenuAction(
                        key: ValueKey('windows-library-type-${entry.$1.name}'),
                        label: l10n.text(entry.$2),
                        selected: type == entry.$1,
                        onPressed: () => onSelectType(entry.$1),
                      ),
                  for (final state in _LibraryWatchState.values)
                    CoveMenuAction(
                      key: state == _LibraryWatchState.unwatched
                          ? const ValueKey('windows-library-quick-unplayed')
                          : null,
                      separatorBefore: state == _LibraryWatchState.values.first,
                      label: _watchStateLabel(context, state),
                      selected: watchState == state,
                      onPressed: () => onSelectWatchState(
                        state == watchState ? _LibraryWatchState.all : state,
                      ),
                    ),
                  CoveMenuAction(
                    label: '更多筛选',
                    separatorBefore: true,
                    onPressed: onOpenFilters,
                  ),
                  if (filtered || sort != _LibrarySort.name)
                    CoveMenuAction(
                      key: const ValueKey('windows-library-quick-reset'),
                      label: '重置',
                      onPressed: onClearOptions,
                    ),
                  CoveMenuAction(label: '搜索', onPressed: onOpenSearch),
                ], filtered),
              ),
              menu('sort', '排序', [
                for (final item in _LibrarySort.values)
                  CoveMenuAction(
                    label: _sortLabel(context, item),
                    selected: sort == item,
                    onPressed: () => onSelectSort(item),
                  ),
              ], sort != _LibrarySort.name),
              CoveMenuButton(
                actions: [
                  if (!isMusicLibrary)
                    for (final entry in const [
                      (_LibraryView.programs, '影片'),
                      (_LibraryView.genres, '类型'),
                      (_LibraryView.folders, '文件夹'),
                    ])
                      CoveMenuAction(
                        label: l10n.text(entry.$2),
                        selected: view == entry.$1,
                        onPressed: () => onSelectView(entry.$1),
                      ),
                  CoveMenuAction(
                    label: layout == _LibraryLayout.grid ? '切换为列表' : '切换为网格',
                    onPressed: onToggleLayout,
                  ),
                ],
                builder: (_, open, _) => CinemaButton(
                  layout == _LibraryLayout.grid
                      ? Icons.grid_view
                      : Icons.view_list,
                  '视图',
                  open,
                ),
              ),
              CinemaButton(Icons.refresh, '刷新媒体库', onRefresh),
            ],
          ),
        ),
      ),
    );
  }
}
