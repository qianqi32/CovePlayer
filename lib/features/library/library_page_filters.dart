part of 'library_page.dart';

class _LibraryFilterSummary extends StatelessWidget {
  const _LibraryFilterSummary({required this.labels, required this.onClear});

  final List<String> labels;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.filter_alt_outlined, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final label in labels) ...[
                    if (isCupertino)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary
                              .withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      CoveSelectionChip(
                        label: label,
                        selected: true,
                        onPressed: null,
                      ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          CoveIconButton(
            onPressed: onClear,
            icon: const Icon(Icons.clear_all_rounded),
            tooltip: context.l10n.text('清除筛选'),
          ),
        ],
      ),
    );
  }
}

class _LibraryFilterSheet extends StatefulWidget {
  const _LibraryFilterSheet({
    required this.type,
    required this.watchState,
    required this.facets,
    required this.genres,
    required this.studios,
    required this.year,
    this.scrollController,
  });

  final _LibraryType type;
  final _LibraryWatchState watchState;
  final MediaLibraryFacets facets;
  final Set<String> genres;
  final Set<String> studios;
  final int? year;
  final ScrollController? scrollController;

  @override
  State<_LibraryFilterSheet> createState() => _LibraryFilterSheetState();
}

class _LibraryFilterSheetState extends State<_LibraryFilterSheet> {
  late var _type = widget.type;
  late var _watchState = widget.watchState;
  late final _genres = {...widget.genres};
  late final _studios = {...widget.studios};
  late var _year = widget.year;

  @override
  Widget build(BuildContext context) => cove_modal.CoveModalSheetContent(
    title: context.l10n.text('筛选'),
    showDragHandle: MediaQuery.sizeOf(context).width < 720,
    scrollController: widget.scrollController,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          context.l10n.text('媒体类型'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        CoveSegmentedControl<_LibraryType>(
          value: _type,
          items: [
            CoveSegmentedItem(
              value: _LibraryType.all,
              label: context.l10n.text('全部'),
            ),
            CoveSegmentedItem(
              value: _LibraryType.movies,
              label: context.l10n.text('电影'),
            ),
            CoveSegmentedItem(
              value: _LibraryType.series,
              label: context.l10n.text('剧集'),
            ),
          ],
          onChanged: (value) => setState(() => _type = value),
        ),
        const SizedBox(height: 20),
        Text(
          context.l10n.text('观看状态'),
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final state in _LibraryWatchState.values)
              CoveSelectionChip(
                label: _watchStateLabel(context, state),
                selected: _watchState == state,
                onPressed: () => setState(() => _watchState = state),
              ),
          ],
        ),
        if (widget.facets.genres.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            context.l10n.text('类型'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          _facetChoices(
            widget.facets.genres,
            _genres,
            (value) => setState(() => _toggle(_genres, value)),
          ),
        ],
        if (widget.facets.studios.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            context.l10n.text('工作室'),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          _facetChoices(
            widget.facets.studios,
            _studios,
            (value) => setState(() => _toggle(_studios, value)),
          ),
        ],
        if (widget.facets.years.isNotEmpty) ...[
          const SizedBox(height: 20),
          CoveChoiceFormField<int?>(
            value: _year,
            label: context.l10n.text('上映年份'),
            items: [
              CoveChoiceItem(value: null, label: context.l10n.text('全部')),
              for (final year in widget.facets.years)
                CoveChoiceItem(value: year, label: '$year'),
            ],
            onChanged: (value) => setState(() => _year = value),
          ),
        ],
      ],
    ),
    footer: SizedBox(
      width: double.infinity,
      child: CoveButton(
        onPressed: () => Navigator.pop(
          context,
          _LibraryFilterSelection(
            type: _type,
            watchState: _watchState,
            genres: Set.unmodifiable(_genres),
            studios: Set.unmodifiable(_studios),
            year: _year,
          ),
        ),
        child: Text(context.l10n.text('应用筛选')),
      ),
    ),
  );

  Widget _facetChoices(
    List<String> values,
    Set<String> selected,
    ValueChanged<String> onChanged,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in values)
        CoveSelectionChip(
          label: value,
          selected: selected.contains(value),
          onPressed: () => onChanged(value),
        ),
    ],
  );

  void _toggle(Set<String> values, String value) {
    if (!values.add(value)) values.remove(value);
  }
}

class _LibraryFilterSelection {
  const _LibraryFilterSelection({
    required this.type,
    required this.watchState,
    required this.genres,
    required this.studios,
    required this.year,
  });

  final _LibraryType type;
  final _LibraryWatchState watchState;
  final Set<String> genres;
  final Set<String> studios;
  final int? year;
}

String _watchStateLabel(BuildContext context, _LibraryWatchState state) =>
    context.l10n.text(switch (state) {
      _LibraryWatchState.all => '全部',
      _LibraryWatchState.unwatched => '未观看',
      _LibraryWatchState.inProgress => '继续观看',
      _LibraryWatchState.watched => '已观看',
      _LibraryWatchState.favorites => '已收藏',
    });

String _sortLabel(BuildContext context, _LibrarySort sort) =>
    context.l10n.text(switch (sort) {
      _LibrarySort.name => '名称',
      _LibrarySort.added => '最近添加',
      _LibrarySort.year => '上映年份',
      _LibrarySort.rating => '社区评分',
    });

_LibrarySort? _librarySortFromValue(String? value) => switch (value) {
  'name' => _LibrarySort.name,
  'added' => _LibrarySort.added,
  'year' => _LibrarySort.year,
  'rating' => _LibrarySort.rating,
  _ => null,
};

_LibraryType? _libraryTypeFromValue(String? value) => switch (value) {
  'all' => _LibraryType.all,
  'movies' => _LibraryType.movies,
  'series' => _LibraryType.series,
  _ => null,
};

_LibraryWatchState? _libraryWatchStateFromValue(String? value) =>
    switch (value) {
      'all' => _LibraryWatchState.all,
      'unwatched' => _LibraryWatchState.unwatched,
      'inProgress' => _LibraryWatchState.inProgress,
      'watched' => _LibraryWatchState.watched,
      'favorites' => _LibraryWatchState.favorites,
      _ => null,
    };

_LibraryLayout? _libraryLayoutFromValue(String? value) => switch (value) {
  'grid' => _LibraryLayout.grid,
  'list' => _LibraryLayout.list,
  _ => null,
};
