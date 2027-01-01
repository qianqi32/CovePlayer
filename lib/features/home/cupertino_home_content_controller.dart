import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:flutter/widgets.dart';

import '../../core/storage/app_preferences.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/tmdb_api.dart';
import 'forward_widgets.dart';
import '../servers/server.dart';
import '../servers/media_events.dart';
import '../servers/session_controller.dart';

typedef HomeResumeItem = ({Server server, MediaItem item});

class HomeCategoryContent {
  const HomeCategoryContent(
    this.category, {
    this.server,
    this.library,
    this.media = const [],
    this.publicItems = const [],
    required this.total,
  });
  final HomeCategory category;
  final Server? server;
  final MediaItem? library;
  final List<MediaItem> media;
  final List<TmdbDiscoveryItem> publicItems;
  final int total;
}

class CupertinoHomeContentSnapshot {
  const CupertinoHomeContentSnapshot({
    required this.source,
    required this.connectionState,
    this.server,
    this.mediaItems = const [],
    this.tmdbItems = const [],
    this.statistics,
    this.resumeItems = const [],
    this.categories = const [],
    this.error,
    this.refreshError,
  });

  final CupertinoHomeDataSourceConfiguration source;
  final ConnectionState connectionState;
  final Server? server;
  final List<MediaItem> mediaItems;
  final List<TmdbDiscoveryItem> tmdbItems;
  final List<HomeResumeItem> resumeItems;
  final List<HomeCategoryContent> categories;
  final ServerLibrarySummary? statistics;
  final Object? error;
  final Object? refreshError;

  bool get hasData =>
      resumeItems.isNotEmpty ||
      categories.isNotEmpty ||
      mediaItems.isNotEmpty ||
      tmdbItems.isNotEmpty ||
      statistics != null;
  bool get isWaiting => connectionState == ConnectionState.waiting;
}

class HomeSnapshotCache {
  final _items = <String, CupertinoHomeContentSnapshot>{};

  void clear() => _items.clear();

  void _store(String signature, CupertinoHomeContentSnapshot snapshot) {
    _items.remove(signature);
    if (_items.length >= 96) _items.remove(_items.keys.first);
    _items[signature] = snapshot;
  }
}

class _HomeLoad {
  final abort = Completer<void>();
  late final Future<CupertinoHomeContentSnapshot> result;
  final keys = <String>{};
}

class CupertinoHomeContentController extends ChangeNotifier {
  CupertinoHomeContentController({
    required this.session,
    required String tmdbToken,
    this.preferences,
    required this._page,
    this._defaultServerId,
    this.cache,
    this.seed,
    http.Client? client,
  }) : _repository = MediaServerRepository(
         client: client,
         activityPreferences: preferences,
         homeRequests: HomeRequestQueue.forSession(session),
       ),
       _tmdb = TmdbClient(token: tmdbToken, preferences: preferences) {
    session.addListener(_onServersChanged);
    _changes = MediaChange.events.listen((change) {
      if (change.libraryChanged) _resetLibraries();
      for (final entry in snapshots.entries.toList()) {
        final source = entry.value.source;
        final component = _component(entry.key);
        if (component?.hidden == true) continue;
        if (!change.libraryChanged &&
            source.serverSource != CupertinoHomeComponentSource.resume &&
            component?.view != CupertinoHomeComponentView.resumeAggregate) {
          continue;
        }
        if (source.provider == CupertinoHomeDataProvider.server &&
            (change.matches(_serverFor(source.serverId)) ||
                component?.categories.any(
                      (c) =>
                          c.source.provider ==
                              CupertinoHomeDataProvider.server &&
                          change.matches(_serverFor(c.source.serverId)),
                    ) ==
                    true ||
                component?.view ==
                    CupertinoHomeComponentView.resumeAggregate)) {
          unawaited(load(entry.key, source, force: false));
        }
      }
    });
    ForwardWidgets.instance.addListener(_widgetsChanged);
    preferences?.addListener(_onTmdbPreferencesChanged);
    _reconcile();
  }

  static const carouselKey = '__carousel__';

  final SessionController session;
  late final StreamSubscription<MediaChange> _changes;
  final AppPreferences? preferences;
  final MediaServerRepository _repository;
  final HomeSnapshotCache? cache;
  final List<MediaItem>? Function(Server, CupertinoHomeDataSourceConfiguration)?
  seed;

  Future<MediaItem>? heroMetadata(Server server, MediaItem item) =>
      _repository.heroMetadata(server, item);

  final TmdbClient _tmdb;

  Future<TmdbMediaDetail?> heroDetail(TmdbDiscoveryItem item) =>
      _tmdb.discoveryDetail(item);
  final snapshots = <String, CupertinoHomeContentSnapshot>{};
  final _signatures = <String, String>{};
  final _loads = <String, _HomeLoad>{};
  final _running = <String, _HomeLoad>{};
  var _libraryAbort = Completer<void>();
  final _libraries = <Object, Future<List<MediaItem>>>{};
  CupertinoHomePageConfiguration _page;
  String? _defaultServerId;
  bool _disposed = false;

  void update({
    required CupertinoHomePageConfiguration page,
    String? defaultServerId,
  }) {
    _page = page;
    _defaultServerId = defaultServerId;
    _reconcile();
  }

  List<String> _identity(Server server) => [
    server.id,
    server.url,
    server.userId,
    server.token,
    server.deviceId,
  ];

  Iterable<Server> _aggregateServers(
    CupertinoHomeComponentConfiguration component,
  ) => session.servers.where(
    (s) =>
        !s.isPrivate &&
        s.includeInAggregation &&
        (component.aggregateServerIds.isEmpty ||
            component.aggregateServerIds.contains(s.id)),
  );

  String _signature(String key, CupertinoHomeDataSourceConfiguration source) {
    final component = _component(key);
    Object describe(CupertinoHomeDataSourceConfiguration value) {
      final server = _serverFor(value.serverId);
      return [
        value.toJson()..remove('filterName'),
        if (value.tmdbQuery == CupertinoHomeTmdbQuery.animationDay)
          animationAirDate(int.parse(value.filterId!)),
        if (value.provider == CupertinoHomeDataProvider.server) ...[
          if (server != null) _identity(server),
          if (value.serverSource == CupertinoHomeComponentSource.resume)
            preferences?.resumeIdentity.toString(),
        ] else ...[
          preferences?.tmdbReadAccessToken,
          preferences?.tmdbApiBaseUrl,
          preferences?.tmdbLanguage,
        ],
      ];
    }

    return jsonEncode([
      describe(source),
      if (component != null) ...[
        if (component.view == CupertinoHomeComponentView.resumeAggregate) ...[
          component.aggregateServerIds,
          for (final server in _aggregateServers(component)) _identity(server),
        ],
        for (final category in component.categories) describe(category.source),
      ],
    ]);
  }

  Map<String, CupertinoHomeDataSourceConfiguration> get _sources => {
    if (_page.carouselEnabled) carouselKey: _page.carouselSource,
    for (final c in _page.components) c.id: c.dataSource,
  };

  void _cancel(String key) {
    final load = _running.remove(key);
    if (load == null) return;
    load.keys.remove(key);
    if (load.keys.isEmpty) {
      _loads.removeWhere((_, value) => identical(value, load));
      load.abort.complete();
    }
  }

  void _reconcile() {
    if (_disposed) return;
    final sources = _sources;
    for (final key in _signatures.keys.toList()) {
      if (!sources.containsKey(key)) {
        _cancel(key);
        snapshots.remove(key);
        _signatures.remove(key);
      }
    }
    var hasCachedUpdates = false;
    final changed = <String, CupertinoHomeDataSourceConfiguration>{};
    for (final entry in sources.entries) {
      final key = entry.key;
      final source = entry.value;
      final signature = _signature(key, source);
      if (_signatures[key] == signature && snapshots.containsKey(key)) continue;
      _cancel(key);
      snapshots.remove(key);
      _signatures[key] = signature;
      if (_component(key)?.hidden == true) continue;
      final cached = cache?._items[signature];
      if (cached != null) {
        if (cached.server != null &&
            source.serverSource == CupertinoHomeComponentSource.libraries) {
          _libraries[jsonEncode(_identity(cached.server!))] = Future.value(
            cached.mediaItems,
          );
        }
        hasCachedUpdates = true;
        snapshots[key] = cached;
        continue;
      }
      final server = _serverFor(source.serverId);
      final component = _component(key);
      if (server != null &&
          source.provider == CupertinoHomeDataProvider.server &&
          component?.view.isCategory != true &&
          component?.view != CupertinoHomeComponentView.resumeAggregate) {
        final items = seed?.call(server, source);
        if (items != null) {
          if (source.serverSource == CupertinoHomeComponentSource.libraries) {
            _libraries[jsonEncode(_identity(server))] = Future.value(items);
          }
          hasCachedUpdates = true;
          snapshots[key] = CupertinoHomeContentSnapshot(
            source: source,
            server: server,
            connectionState: ConnectionState.done,
            mediaItems: items,
          );
          continue;
        }
      }
      changed[key] = source;
    }
    if (changed.isNotEmpty) unawaited(_schedule(changed, false));
    if (changed.isEmpty && snapshots.isNotEmpty && hasCachedUpdates) {
      notifyListeners();
    }
  }

  CupertinoHomeComponentConfiguration? _component(String key) =>
      _page.components.where((c) => c.id == key).firstOrNull;

  void _widgetsChanged() {
    for (final entry in snapshots.entries.toList()) {
      if (entry.value.source.provider == CupertinoHomeDataProvider.script ||
          _component(entry.key)?.categories.any(
                (c) => c.source.provider == CupertinoHomeDataProvider.script,
              ) ==
              true) {
        snapshots.remove(entry.key);
        unawaited(load(entry.key, entry.value.source));
      }
    }
  }

  void _resetLibraries() {
    _libraryAbort.complete();
    _libraryAbort = Completer<void>();
    _libraries.clear();
  }

  Future<void> refresh({bool force = false}) {
    if (force || _running.isEmpty) _resetLibraries();
    final sources = <String, CupertinoHomeDataSourceConfiguration>{};
    for (final entry in _sources.entries) {
      if (_component(entry.key)?.hidden == true) continue;
      sources[entry.key] =
          entry.value.provider == CupertinoHomeDataProvider.script
          ? snapshots[entry.key]?.source ?? entry.value
          : entry.value;
      if (force) _cancel(entry.key);
    }
    return _schedule(sources, force);
  }

  Future<void> _schedule(
    Map<String, CupertinoHomeDataSourceConfiguration> sources,
    bool force,
  ) async {
    bool priority(String key) =>
        key == carouselKey ||
        const {
          CupertinoHomeComponentSource.resume,
          CupertinoHomeComponentSource.libraries,
        }.contains(sources[key]!.serverSource);
    // 每个组件先登记共享任务，实际并发额度由会话的 HomeRequestQueue 分配。
    final pending = <Future<void>>[];
    for (final first in [true, false]) {
      for (final entry in sources.entries) {
        if (priority(entry.key) == first) {
          pending.add(load(entry.key, entry.value, force: force));
        }
      }
    }
    for (final result in pending) {
      await result;
    }
  }

  Future<void> load(
    String key,
    CupertinoHomeDataSourceConfiguration source, {
    bool force = true,
  }) async {
    if (_disposed) return;
    final signature = _signature(key, source);
    final current = _running[key];
    if (current != null && _loads[signature] == current) {
      await current.result.then<void>((_) {}, onError: (Object _) {});
      return;
    }
    _cancel(key);
    final previous = snapshots[key];
    if (force &&
        source.serverSource == CupertinoHomeComponentSource.libraries &&
        source.provider == CupertinoHomeDataProvider.server) {
      final server = _serverFor(source.serverId);
      if (server != null && previous?.isWaiting != true && _running.isEmpty) {
        _libraries.remove(jsonEncode(_identity(server)));
      }
    }
    final component = _component(key);
    final job = _loads.putIfAbsent(signature, () {
      final task = _HomeLoad();
      task.result = _fetch(source, component, force, task.abort.future);
      return task;
    });
    job.keys.add(key);
    _running[key] = job;
    snapshots[key] = CupertinoHomeContentSnapshot(
      source: source,
      connectionState: ConnectionState.waiting,
      server: previous?.server,
      mediaItems: previous?.mediaItems ?? const [],
      tmdbItems: previous?.tmdbItems ?? const [],
      statistics: previous?.statistics,
      categories: previous?.categories ?? const [],
      resumeItems: previous?.resumeItems ?? const [],
    );
    notifyListeners();
    try {
      final result = await job.result;
      if (_running[key] != job) return;
      snapshots[key] = result;
      if (result.refreshError == null) cache?._store(signature, result);
    } catch (error) {
      if (_running[key] != job) return;
      final retain = previous?.hasData == true;
      snapshots[key] = CupertinoHomeContentSnapshot(
        source: source,
        connectionState: ConnectionState.done,
        server: previous?.server,
        mediaItems: previous?.mediaItems ?? const [],
        tmdbItems: previous?.tmdbItems ?? const [],
        statistics: previous?.statistics,
        categories: previous?.categories ?? const [],
        resumeItems: previous?.resumeItems ?? const [],
        error: retain ? null : error,
        refreshError: retain ? error : null,
      );
    } finally {
      if (_running[key] == job) {
        _running.remove(key);
        job.keys.remove(key);
        if (job.keys.isEmpty) _loads.remove(signature);
        notifyListeners();
      }
    }
  }

  Future<CupertinoHomeContentSnapshot> _fetch(
    CupertinoHomeDataSourceConfiguration source,
    CupertinoHomeComponentConfiguration? component,
    bool force,
    Future<void> abort,
  ) async {
    if (component != null &&
        (component.view.isCategory ||
            component.view == CupertinoHomeComponentView.resumeAggregate)) {
      return _combined(component, force, abort);
    }
    if (source.provider == CupertinoHomeDataProvider.server) {
      final server = _serverFor(source.serverId);
      if (server == null) throw StateError('页面组件没有可用的媒体服务器');
      if (force) _repository.retryHomeRoutes(server);
      if (source.serverSource == CupertinoHomeComponentSource.statistics) {
        final summary = await _repository.librarySummary(
          server,
          abortTrigger: abort,
        );
        if (!summary.isReachable) throw StateError('资源统计暂不可用');
        return CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          server: server,
          statistics: summary,
        );
      }
      final items = await _loadServer(server, source, abort);
      return CupertinoHomeContentSnapshot(
        source: source,
        connectionState: ConnectionState.done,
        server: server,
        mediaItems: items,
      );
    }
    final items = source.provider == CupertinoHomeDataProvider.script
        ? await ForwardWidgets.instance.load(source, _tmdb, force: force)
        : await _loadTmdb(source);
    return CupertinoHomeContentSnapshot(
      source: source,
      connectionState: ConnectionState.done,
      tmdbItems: items,
    );
  }

  Future<CupertinoHomeContentSnapshot> _combined(
    CupertinoHomeComponentConfiguration component,
    bool force,
    Future<void> abort,
  ) async {
    final rows = <HomeResumeItem>[];
    final categories = <HomeCategoryContent>[];
    final failures = <String>[];
    Object? firstFailure;
    if (component.view == CupertinoHomeComponentView.resumeAggregate) {
      final servers = _aggregateServers(component);
      await Future.wait(
        servers.map((server) async {
          try {
            if (force) _repository.retryHomeRoutes(server);
            final items = await _repository.resumeItems(
              server,
              serverOnly: true,
              abortTrigger: abort,
            );
            rows.addAll(items.map((item) => (server: server, item: item)));
          } catch (error) {
            firstFailure ??= error;
            failures.add(server.displayName);
          }
        }),
      );
      rows.sort(
        (a, b) => (b.item.lastPlayedAt ?? DateTime(0)).compareTo(
          a.item.lastPlayedAt ?? DateTime(0),
        ),
      );
    } else {
      final results = await Future.wait(
        component.categories.map((category) async {
          final source = category.source;
          try {
            if (source.provider != CupertinoHomeDataProvider.server) {
              final items = source.provider == CupertinoHomeDataProvider.script
                  ? await ForwardWidgets.instance.load(
                      source,
                      _tmdb,
                      force: force,
                    )
                  : await _loadTmdb(source);
              return HomeCategoryContent(
                category,
                publicItems: items,
                total: items.length,
              );
            }
            final server = _serverFor(source.serverId);
            if (server == null) throw StateError('服务器已删除');
            if (force) _repository.retryHomeRoutes(server);
            final entries = await _libraryList(server);
            final library = entries
                .where((item) => item.id == source.filterId)
                .firstOrNull;
            if (library == null) throw StateError('所选媒体库已不可用');
            final page = await _libraryPage(
              server,
              library,
              limit: 3,
              abort: abort,
            );
            return HomeCategoryContent(
              category,
              server: server,
              library: library,
              media: page.items,
              total: page.total,
            );
          } catch (error) {
            firstFailure ??= error;
            failures.add(category.title);
            return null;
          }
        }),
      );
      categories.addAll(results.nonNulls);
    }
    final error = failures.isEmpty
        ? null
        : FormatException('加载失败：${failures.join('、')}');
    if (error != null && rows.isEmpty && categories.isEmpty) {
      throw firstFailure ?? error;
    }
    return CupertinoHomeContentSnapshot(
      source: component.dataSource,
      connectionState: ConnectionState.done,
      resumeItems: rows,
      categories: categories,
      refreshError: error,
    );
  }

  Server? _serverFor(String? requestedId) {
    if (requestedId != null) {
      return session.servers
          .where((server) => server.id == requestedId)
          .firstOrNull;
    }
    final id = _defaultServerId;
    if (id != null) {
      return session.servers.where((server) => server.id == id).firstOrNull;
    }
    return session.servers
            .where((server) => server.id == session.activeServer?.id)
            .firstOrNull ??
        session.servers.firstOrNull;
  }

  Future<MediaItemPage> _libraryPage(
    Server server,
    MediaItem library, {
    required int limit,
    required Future<void> abort,
  }) {
    if (library.isLiveTvLibrary) {
      return _repository.liveChannels(
        server,
        limit: limit,
        abortTrigger: abort,
      );
    }
    return _repository.items(
      server,
      library.id,
      includeItemTypes: switch (library.collectionType) {
        'movies' => 'Movie',
        'tvshows' => 'Series',
        'music' => 'MusicAlbum',
        _ => 'Movie,Series,Video,MusicAlbum',
      },
      sortBy: 'DateCreated',
      descending: true,
      abortTrigger: abort,
      limit: limit,
    );
  }

  Future<List<MediaItem>> _libraryList(Server server) {
    final key = jsonEncode(_identity(server));
    final abort = _libraryAbort;
    return _libraries.putIfAbsent(key, () async {
      try {
        return await _repository.libraries(server, abortTrigger: abort.future);
      } catch (_) {
        if (abort == _libraryAbort) _libraries.remove(key);
        rethrow;
      }
    });
  }

  Future<List<MediaItem>> _loadServer(
    Server server,
    CupertinoHomeDataSourceConfiguration source,
    Future<void> abort,
  ) async {
    final id = source.filterId;
    if (id != null ||
        source.serverSource == CupertinoHomeComponentSource.library) {
      if (id == null) throw StateError('请选择媒体库');
      final libraries = await _libraryList(server);
      final library = libraries.where((item) => item.id == id).firstOrNull;
      if (library == null) throw StateError('所选媒体库已不可用');
      return (await _libraryPage(
        server,
        library,
        limit: 12,
        abort: abort,
      )).items;
    }
    return switch (source.serverSource) {
      CupertinoHomeComponentSource.featured => _repository.recommendedItems(
        server,
        abortTrigger: abort,
      ),
      CupertinoHomeComponentSource.resume => _repository.resumeItems(
        server,
        abortTrigger: abort,
      ),
      CupertinoHomeComponentSource.latest => _repository.latestItems(
        server,
        abortTrigger: abort,
      ),
      CupertinoHomeComponentSource.libraries => _libraryList(server),
      CupertinoHomeComponentSource.library ||
      CupertinoHomeComponentSource.statistics => const [],
    };
  }

  Future<List<TmdbDiscoveryItem>> _loadTmdb(
    CupertinoHomeDataSourceConfiguration source,
  ) async {
    if (source.tmdbQuery == CupertinoHomeTmdbQuery.company &&
        source.tmdbMediaType == CupertinoHomeTmdbMediaType.series) {
      throw StateError('TMDB 剧集不支持出品公司筛选');
    }
    final category = switch (source.tmdbQuery) {
      CupertinoHomeTmdbQuery.trending => TmdbDiscoveryCategory.trending,
      CupertinoHomeTmdbQuery.nowPlaying => TmdbDiscoveryCategory.nowPlaying,
      CupertinoHomeTmdbQuery.animationDay => TmdbDiscoveryCategory.animation,
      CupertinoHomeTmdbQuery.weeklyTrend ||
      CupertinoHomeTmdbQuery.decade ||
      CupertinoHomeTmdbQuery.topRated =>
        source.tmdbMediaType == CupertinoHomeTmdbMediaType.series
            ? TmdbDiscoveryCategory.series
            : TmdbDiscoveryCategory.movies,
      CupertinoHomeTmdbQuery.movies => TmdbDiscoveryCategory.movies,
      CupertinoHomeTmdbQuery.series => TmdbDiscoveryCategory.series,
      CupertinoHomeTmdbQuery.animation => TmdbDiscoveryCategory.animation,
      CupertinoHomeTmdbQuery.genre ||
      CupertinoHomeTmdbQuery.watchProvider ||
      CupertinoHomeTmdbQuery.company =>
        source.tmdbMediaType == CupertinoHomeTmdbMediaType.series
            ? TmdbDiscoveryCategory.series
            : TmdbDiscoveryCategory.movies,
    };
    final items = <TmdbDiscoveryItem>[];
    for (
      var page = source.page;
      page <= 500 && items.length < source.itemCount;
      page++
    ) {
      final batch = await _tmdb.discover(
        category,
        language: source.language,
        page: page,
        region: source.watchRegion,
        weeklyTrend: source.tmdbQuery == CupertinoHomeTmdbQuery.weeklyTrend,
        animationWeekday:
            source.tmdbQuery == CupertinoHomeTmdbQuery.animationDay
            ? int.parse(source.filterId!)
            : null,
        decade: source.tmdbQuery == CupertinoHomeTmdbQuery.decade
            ? int.parse(source.filterId!)
            : null,
        topRated: source.tmdbQuery == CupertinoHomeTmdbQuery.topRated,
        genreId: source.tmdbQuery == CupertinoHomeTmdbQuery.genre
            ? source.filterId
            : null,
        watchProviderId:
            source.tmdbQuery == CupertinoHomeTmdbQuery.watchProvider
            ? source.filterId
            : null,
        companyId: source.tmdbQuery == CupertinoHomeTmdbQuery.company
            ? source.filterId
            : null,
      );
      items.addAll(batch);
      if (batch.isEmpty) break;
    }
    return items.take(source.itemCount).toList(growable: false);
  }

  void _onServersChanged() => _reconcile();

  void _onTmdbPreferencesChanged() => _reconcile();

  @override
  void dispose() {
    _disposed = true;
    _libraryAbort.complete();
    for (final key in _running.keys.toList()) {
      _cancel(key);
    }
    session.removeListener(_onServersChanged);
    unawaited(_changes.cancel());
    ForwardWidgets.instance.removeListener(_widgetsChanged);
    preferences?.removeListener(_onTmdbPreferencesChanged);
    _repository.dispose();
    _tmdb.dispose();
    super.dispose();
  }
}
