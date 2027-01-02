import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show TextButton, Icons;

import '../../app/cove_cupertino_design.dart';
import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';
import 'cupertino_home_components.dart';
import 'cupertino_public_home.dart';
import 'tmdb_discover_filter_bar.dart';

class TmdbDiscoverBrowsePage extends StatefulWidget {
  const TmdbDiscoverBrowsePage({
    super.key,
    required this.title,
    required this.source,
    required this.client,
    required this.preferences,
    required this.onOpen,
  });
  final String title;
  final CupertinoHomeDataSourceConfiguration source;
  final TmdbClient client;
  final AppPreferences preferences;
  final ValueChanged<TmdbDiscoveryItem> onOpen;
  @override
  State<TmdbDiscoverBrowsePage> createState() => _BrowseState();
}

class _BrowseState extends State<TmdbDiscoverBrowsePage> {
  final _scroll = ScrollController();
  late var _filters = TmdbDiscoverFilters(widget.source);
  final _items = <TmdbDiscoveryItem>[];
  final _ids = <(bool, int)>{};
  int _generation = 0, _next = 1, _last = 500;
  bool _loading = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_nearEnd);
    _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _nearEnd() {
    if (mounted &&
        !_failed &&
        _scroll.hasClients &&
        _scroll.position.extentAfter < 360) {
      _load();
    }
  }

  Future<void> _reload() {
    _generation++;
    _items.clear();
    _ids.clear();
    _loading = false;
    _next = _customQuery ? 1 : widget.source.page;
    _last = 500;
    return _load();
  }

  bool get _customQuery =>
      _filters.edited ||
      _filters.query != widget.source.tmdbQuery ||
      (!_filters.combined &&
          (widget.source.originCountry != null ||
              widget.source.sortBy != null));

  Future<void> _load() async {
    if (_loading || _next > _last) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await widget.client.discoverPage(
        widget.source,
        filters: _filters,
        page: _next,
      );
      if (!mounted || generation != _generation) return;
      if (result.page != _next) throw const FormatException('分页响应不匹配');
      setState(() {
        _items.addAll(
          result.items.where((item) => _ids.add((item.isMovie, item.id))),
        );
        _last = result.totalPages.clamp(0, 500);
        _next++;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _nearEnd());
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final columns = (bounds.maxWidth / 146).floor().clamp(2, 10);
      return CoveCupertinoPage(
        role: CoveCupertinoPageRole.standard,
        title: _customQuery ? 'TMDB 发现' : widget.title,
        scrollController: _scroll,
        onRefresh: _reload,
        children: [
          TmdbDiscoverFilterBar(
            source: widget.source,
            client: widget.client,
            filters: _filters,
            onChanged: (filters) {
              _filters = filters;
              if (_scroll.hasClients) _scroll.jumpTo(0);
              _reload();
            },
          ),
          for (var start = 0; start < _items.length; start += columns)
            _PosterRow(
              items: _items.skip(start).take(columns).toList(),
              columns: columns,
              preferences: widget.preferences,
              onOpen: widget.onOpen,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 22),
            child: Center(
              child: _loading
                  ? const CupertinoActivityIndicator()
                  : _failed
                  ? TextButton(onPressed: _load, child: const Text('加载失败，点击重试'))
                  : Text(
                      _items.isEmpty
                          ? '当前条件没有内容'
                          : _next > _last
                          ? '已显示全部作品'
                          : '',
                    ),
            ),
          ),
        ],
      );
    },
  );
}

class _PosterRow extends StatelessWidget {
  const _PosterRow({
    required this.items,
    required this.columns,
    required this.preferences,
    required this.onOpen,
  });
  final List<TmdbDiscoveryItem> items;
  final int columns;
  final AppPreferences preferences;
  final ValueChanged<TmdbDiscoveryItem> onOpen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        for (final item in items)
          Expanded(
            child: Semantics(
              button: true,
              child: GestureDetector(
                onTap: () => onOpen(item),
                behavior: HitTestBehavior.opaque,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 2 / 3,
                      child: CupertinoPublicImage(
                        item: item,
                        preferences: preferences,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.date?.split('-').first ?? '',
                            maxLines: 1,
                            style: TextStyle(
                              color: CupertinoColors.secondaryLabel.resolveFrom(
                                context,
                              ),
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if ((item.rating ?? 0) > 0) ...[
                          const Icon(
                            Icons.star_rounded,
                            color: CupertinoColors.systemOrange,
                            size: 14,
                          ),
                          Text(
                            item.rating!.toStringAsFixed(1),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (var i = items.length; i < columns; i++) const Spacer(),
      ],
    ),
  );
}
