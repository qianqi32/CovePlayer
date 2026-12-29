part of 'library_page.dart';

class _WindowsLibraryStickyHeaderDelegate
    extends SliverPersistentHeaderDelegate {
  const _WindowsLibraryStickyHeaderDelegate({
    required this.hasActiveChips,
    required this.builder,
  });

  final bool hasActiveChips;
  final WidgetBuilder builder;

  @override
  double get minExtent => hasActiveChips ? 152 : 112;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => builder(context);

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
    final selectedBg = CoveWindowsFluentTokens.selectedPillSurface(brightness);
    final selectedFg = CoveWindowsFluentTokens.selectedIndicatorColor(
      brightness,
    );
    final l10n = context.l10n;
    final hasAnyFilter =
        type != _LibraryType.all ||
        watchState != _LibraryWatchState.all ||
        sort != _LibrarySort.name ||
        activeFilterCount > 0;

    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          key: const ValueKey('windows-library-sticky-bar'),
          decoration: BoxDecoration(
            color: pageBg.withValues(alpha: 0.86),
            border: Border(
              bottom: BorderSide(
                color: CoveWindowsFluentTokens.subtleBorder(brightness),
              ),
            ),
          ),
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            8,
            horizontalPadding,
            8,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        if (total != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: CoveWindowsFluentTokens.chipSurface(
                                brightness,
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '$total',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (!isMusicLibrary) ...[
                    for (final entry in const [
                      (_LibraryView.programs, '影片'),
                      (_LibraryView.genres, '类型'),
                      (_LibraryView.folders, '文件夹'),
                    ]) ...[
                      _LibraryCapsulePill(
                        label: l10n.text(entry.$2),
                        selected: view == entry.$1,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: () => onSelectView(entry.$1),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ],
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (!isMusicLibrary && view == _LibraryView.programs) ...[
                      for (final entry in const [
                        (_LibraryType.all, '全部'),
                        (_LibraryType.movies, '电影'),
                        (_LibraryType.series, '剧集'),
                      ]) ...[
                        _LibraryCapsulePill(
                          key: ValueKey(
                            'windows-library-type-${entry.$1.name}',
                          ),
                          label: l10n.text(entry.$2),
                          selected: type == entry.$1,
                          accent: selectedFg,
                          selectedBg: selectedBg,
                          onTap: () => onSelectType(entry.$1),
                        ),
                        const SizedBox(width: 6),
                      ],
                      for (final state in const [
                        _LibraryWatchState.unwatched,
                        _LibraryWatchState.inProgress,
                        _LibraryWatchState.favorites,
                      ]) ...[
                        _LibraryCapsulePill(
                          key: state == _LibraryWatchState.unwatched
                              ? const ValueKey('windows-library-quick-unplayed')
                              : null,
                          label: _watchStateLabel(context, state),
                          selected: watchState == state,
                          accent: selectedFg,
                          selectedBg: selectedBg,
                          onTap: () => onSelectWatchState(
                            watchState == state
                                ? _LibraryWatchState.all
                                : state,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                    if (hasAnyFilter) ...[
                      _LibraryCapsulePill(
                        key: const ValueKey('windows-library-quick-reset'),
                        icon: Icons.restart_alt_rounded,
                        label: l10n.text('重置'),
                        selected: false,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: onClearOptions,
                      ),
                      const SizedBox(width: 6),
                    ],
                    CoveMenuButton(
                      minimumWidth: 160,
                      actions: [
                        for (final state in _LibraryWatchState.values)
                          CoveMenuAction(
                            label: _watchStateLabel(context, state),
                            selected: watchState == state,
                            onPressed: () => onSelectWatchState(state),
                          ),
                      ],
                      builder: (context, open, _) => _LibraryCapsulePill(
                        key: const ValueKey('windows-library-watch-state-pill'),
                        icon: Icons.visibility_outlined,
                        label: _watchStateLabel(context, watchState),
                        selected: watchState != _LibraryWatchState.all,
                        trailingChevron: true,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: open,
                      ),
                    ),
                    const SizedBox(width: 6),
                    CoveMenuButton(
                      minimumWidth: 160,
                      actions: [
                        for (final item in _LibrarySort.values)
                          CoveMenuAction(
                            label: _sortLabel(context, item),
                            selected: sort == item,
                            onPressed: () => onSelectSort(item),
                          ),
                      ],
                      builder: (context, open, _) => _LibraryCapsulePill(
                        key: const ValueKey('windows-library-sort-pill'),
                        icon: Icons.sort_rounded,
                        label: _sortLabel(context, sort),
                        selected: sort != _LibrarySort.name,
                        trailingChevron: true,
                        accent: selectedFg,
                        selectedBg: selectedBg,
                        onTap: open,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _LibraryCapsulePill(
                      key: const ValueKey('windows-library-filter-pill'),
                      icon: Icons.tune_rounded,
                      label: activeFilterCount > 0
                          ? '${l10n.text('筛选')} ($activeFilterCount)'
                          : l10n.text('筛选'),
                      selected: activeFilterCount > 0,
                      accent: selectedFg,
                      selectedBg: selectedBg,
                      onTap: onOpenFilters,
                    ),
                    const SizedBox(width: 6),
                    CoveIconButton(
                      onPressed: onToggleLayout,
                      icon: Icon(
                        layout == _LibraryLayout.grid
                            ? Icons.view_list_rounded
                            : Icons.grid_view_rounded,
                        size: 18,
                      ),
                      tooltip: l10n.text(
                        layout == _LibraryLayout.grid ? '切换为列表' : '切换为网格',
                      ),
                    ),
                    CoveIconButton(
                      onPressed: onOpenSearch,
                      icon: const Icon(Icons.search_rounded, size: 18),
                      tooltip: l10n.text('搜索'),
                    ),
                    CoveIconButton(
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      tooltip: l10n.text('刷新媒体库'),
                    ),
                  ],
                ),
              ),
              if (activeLabels.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final label in activeLabels)
                              Container(
                                margin: const EdgeInsetsDirectional.only(
                                  end: 6,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: selectedBg,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _LibraryCapsulePill(
                      key: const ValueKey('windows-library-clear-filters'),
                      label: l10n.text('清除'),
                      selected: false,
                      accent: selectedFg,
                      selectedBg: selectedBg,
                      onTap: onClearOptions,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LibraryCapsulePill extends StatefulWidget {
  const _LibraryCapsulePill({
    super.key,
    this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.selectedBg,
    required this.onTap,
    this.trailingChevron = false,
  });

  final IconData? icon;
  final String label;
  final bool selected;
  final Color accent;
  final Color selectedBg;
  final VoidCallback onTap;
  final bool trailingChevron;

  @override
  State<_LibraryCapsulePill> createState() => _LibraryCapsulePillState();
}

class _LibraryCapsulePillState extends State<_LibraryCapsulePill> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.selectedBg
                : _hovered
                ? CoveWindowsFluentTokens.elevatedHoverSurface(brightness)
                : CoveWindowsFluentTokens.contentSurface(brightness),
            borderRadius: BorderRadius.circular(
              CoveWindowsFluentTokens.controlRadius,
            ),
            border: Border.all(
              color: widget.selected
                  ? CoveWindowsFluentTokens.border(brightness)
                  : CoveWindowsFluentTokens.cardBorderColor(brightness),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 14,
                  color: widget.selected
                      ? widget.accent
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: widget.selected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              if (widget.trailingChevron) ...[
                const SizedBox(width: 3),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
