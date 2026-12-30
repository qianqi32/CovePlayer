import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';

import 'scraped_library_models.dart';
import 'scraped_library_store.dart';
import 'scraped_wall_query.dart';

class ScrapedWallController extends ChangeNotifier {
  ScrapedWallController(
    this._query, {
    this.openStore = ScrapedLibraryStore.open,
  }) {
    ScrapedLibraryStore.revision.addListener(refresh);
  }

  final Future<ScrapedLibraryStore> Function() openStore;
  ScrapedWallQuery _query;
  ScrapedWallQuery get query => _query;
  List<ScrapedWork> works = const [];
  bool loading = false;
  bool hasMore = false;
  Object? error;
  bool _failedRefresh = false;
  int _generation = 0;
  Timer? _searchTimer;

  void changeQuery(ScrapedWallQuery next, {bool debounce = false}) {
    _searchTimer?.cancel();
    _query = next;
    works = const [];
    hasMore = false;
    if (debounce) {
      _generation++;
      error = null;
      loading = true;
      notifyListeners();
      _searchTimer = Timer(const Duration(milliseconds: 180), refresh);
    } else {
      unawaited(refresh());
    }
  }

  Future<void> refresh() {
    _searchTimer?.cancel();
    return _load(replace: true);
  }

  Future<void> loadMore() async {
    if (loading || !hasMore || error != null) return;
    await _load(replace: false);
  }

  Future<void> retry() => _load(replace: _failedRefresh);

  Future<void> _load({required bool replace}) async {
    final request = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final store = await openStore();
      if (_generation != request) return;
      final page = await store.wallPage(
        query,
        offset: replace ? 0 : works.length,
        limit: replace
            ? max(works.length, ScrapedWallQuery.pageSize)
            : ScrapedWallQuery.pageSize,
      );
      if (_generation != request) return;
      works = replace ? page.works : [...works, ...page.works];
      hasMore = page.hasMore;
    } catch (e) {
      if (_generation != request) return;
      error = e;
      _failedRefresh = replace;
    } finally {
      if (_generation == request) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _searchTimer?.cancel();
    ScrapedLibraryStore.revision.removeListener(refresh);
    super.dispose();
  }
}
