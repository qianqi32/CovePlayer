import 'dart:async';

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

class CupertinoHomeContentController extends ChangeNotifier {
  CupertinoHomeContentController({
    required this.session,
    required String tmdbToken,
    this.preferences,
    required this._page,
    this._defaultServerId,
  }) : _tmdb = TmdbClient(token: tmdbToken, preferences: preferences) {
    session.addListener(_onServersChanged);
    _changes = MediaChange.events.listen((change) {
      for (final entry in snapshots.entries.toList()) {
        final source = entry.value.source;
        final component = _component(entry.key);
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
          unawaited(load(entry.key, source));
        }
      }
    });
    ForwardWidgets.instance.addListener(_widgetsChanged);
    preferences?.addListener(_onTmdbPreferencesChanged);
    unawaited(refresh());
  }

  static const carouselKey = '__carousel__';

  final SessionController session;
  late final StreamSubscription<MediaChange> _changes;
  final AppPreferences? preferences;
  late final _repository = MediaServerRepository(
    activityPreferences: preferences,
  );

  Future<MediaItem>? heroMetadata(Server server, MediaItem item) =>
      _repository.heroMetadata(server, item);

  final TmdbClient _tmdb;

  Future<TmdbMediaDetail?> heroDetail(TmdbDiscoveryItem item) =>
      _tmdb.discoveryDetail(item);
  final snapshots = <String, CupertinoHomeContentSnapshot>{};
  final _revisions = <String, int>{};
  CupertinoHomePageConfiguration _page;
  String? _defaultServerId;
  bool _disposed = false;
  String? _tmdbConfiguration;

  void update({
    required CupertinoHomePageConfiguration page,
    String? defaultServerId,
  }) {
    final changed =
        _configurationSignature(_page, _defaultServerId) !=
        _configurationSignature(page, defaultServerId);
    _page = page;
    _defaultServerId = defaultServerId;
    if (changed) unawaited(refresh(clearRemoved: true));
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

  Future<void> refresh({bool clearRemoved = false, bool force = false}) async {
    final sources = <String, CupertinoHomeDataSourceConfiguration>{
      if (_page.carouselEnabled) carouselKey: _page.carouselSource,
      for (final component in _page.components)
        if (!component.hidden) component.id: component.dataSource,
    };
    if (clearRemoved) {
      snapshots.removeWhere((key, _) => !sources.containsKey(key));
      _revisions.removeWhere((key, _) => !sources.containsKey(key));
    }
    await Future.wait([
      for (final entry in sources.entries)
        load(
          entry.key,
          !clearRemoved &&
                  entry.value.provider == CupertinoHomeDataProvider.script
              ? snapshots[entry.key]?.source ?? entry.value
              : entry.value,
          force: force,
        ),
    ]);
  }

  Future<void> load(
    String key,
    CupertinoHomeDataSourceConfiguration source, {
    bool force = true,
  }) async {
    if (_disposed) return;
    final revision = (_revisions[key] ?? 0) + 1;
    _revisions[key] = revision;
    final oldSnapshot = snapshots[key];
    final component = _component(key);
    final previous =
        component?.view.isCategory != true &&
            component?.view != CupertinoHomeComponentView.resumeAggregate &&
            oldSnapshot?.source.toJson().toString() ==
                source.toJson().toString()
        ? oldSnapshot
        : null;
    snapshots[key] = CupertinoHomeContentSnapshot(
      source: source,
      connectionState: ConnectionState.waiting,
      server: previous?.server,
      mediaItems: previous?.mediaItems ?? const [],
      tmdbItems: previous?.tmdbItems ?? const [],
      statistics: previous?.statistics,
    );
    notifyListeners();
    try {
      if (component != null &&
          (component.view.isCategory ||
              component.view == CupertinoHomeComponentView.resumeAggregate)) {
        final combined = await _combined(component, force);
        if (!_accept(key, revision)) return;
        snapshots[key] = combined;
      } else if (source.provider == CupertinoHomeDataProvider.server) {
        final server = _serverFor(source.serverId);
        if (server == null) throw StateError('页面组件没有可用的媒体服务器');
        if (source.serverSource == CupertinoHomeComponentSource.statistics) {
          final summary = await _repository.librarySummary(server);
          if (!summary.isReachable) throw StateError('资源统计暂不可用');
          if (!_accept(key, revision)) return;
          snapshots[key] = CupertinoHomeContentSnapshot(
            source: source,
            connectionState: ConnectionState.done,
            server: server,
            statistics: summary,
          );
          notifyListeners();
          return;
        }
        final items = await _loadServer(server, source);
        if (!_accept(key, revision)) return;
        snapshots[key] = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          server: server,
          mediaItems: items,
        );
      } else {
        final items = source.provider == CupertinoHomeDataProvider.script
            ? await ForwardWidgets.instance.load(source, _tmdb, force: force)
            : await _loadTmdb(source);
        if (!_accept(key, revision)) return;
        snapshots[key] = CupertinoHomeContentSnapshot(
          source: source,
          connectionState: ConnectionState.done,
          tmdbItems: items,
        );
      }
    } catch (error) {
      if (!_accept(key, revision)) return;
      final hasPrevious = previous?.hasData == true;
      snapshots[key] = CupertinoHomeContentSnapshot(
        source: source,
        connectionState: ConnectionState.done,
        server: previous?.server,
        mediaItems: previous?.mediaItems ?? const [],
        tmdbItems: previous?.tmdbItems ?? const [],
        statistics: previous?.statistics,
        error: hasPrevious ? null : error,
        refreshError: hasPrevious ? error : null,
      );
    }
    notifyListeners();
  }

  Future<CupertinoHomeContentSnapshot> _combined(
    CupertinoHomeComponentConfiguration component,
    bool force,
  ) async {
    final rows = <HomeResumeItem>[];
    final categories = <HomeCategoryContent>[];
    final failures = <String>[];
    if (component.view == CupertinoHomeComponentView.resumeAggregate) {
      final ids = component.aggregateServerIds;
      final servers = session.servers.where(
        (s) =>
            !s.isPrivate &&
            s.includeInAggregation &&
            (ids.isEmpty || ids.contains(s.id)),
      );
      await Future.wait(
        servers.map((server) async {
          try {
            final items = await _repository.resumeItems(
              server,
              serverOnly: true,
            );
            rows.addAll(items.map((item) => (server: server, item: item)));
          } catch (_) {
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
      final libraries = <String, Future<List<MediaItem>>>{};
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
            final entries = await libraries.putIfAbsent(
              server.id,
              () => _repository.libraries(server),
            );
            final library = entries.firstWhere(
              (item) => item.id == source.filterId,
            );
            final page = await _libraryPage(server, library, limit: 3);
            return HomeCategoryContent(
              category,
              server: server,
              library: library,
              media: page.items,
              total: page.total,
            );
          } catch (_) {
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
    if (error != null && rows.isEmpty && categories.isEmpty) throw error;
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
    return session.servers.where((server) => server.id == id).firstOrNull ??
        session.servers
            .where((server) => server.id == session.activeServer?.id)
            .firstOrNull ??
        session.servers.firstOrNull;
  }

  Future<MediaItemPage> _libraryPage(
    Server server,
    MediaItem library, {
    required int limit,
  }) {
    if (library.isLiveTvLibrary) {
      return _repository.liveChannels(server, limit: limit);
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
      limit: limit,
    );
  }

  Future<List<MediaItem>> _loadServer(
    Server server,
    CupertinoHomeDataSourceConfiguration source,
  ) async {
    if (source.serverSource == CupertinoHomeComponentSource.library) {
      final libraryId = source.filterId;
      if (libraryId == null) throw StateError('请选择媒体库');
      final libraries = await _repository.libraries(server);
      final library = libraries
          .where((item) => item.id == libraryId)
          .firstOrNull;
      if (library == null) throw StateError('所选媒体库已不可用');
      final result = await _libraryPage(server, library, limit: 30);
      return result.items;
    }
    final libraryId = source.filterId;
    if (libraryId != null) {
      final result = await _repository.items(
        server,
        libraryId,
        includeItemTypes: 'Movie,Series',
        sortBy: 'DateCreated',
        descending: true,
        limit: 30,
      );
      return result.items;
    }
    return switch (source.serverSource) {
      CupertinoHomeComponentSource.featured => _repository.recommendedItems(
        server,
      ),
      CupertinoHomeComponentSource.resume => _repository.resumeItems(server),
      CupertinoHomeComponentSource.latest => _repository.latestItems(server),
      CupertinoHomeComponentSource.library => const [],
      CupertinoHomeComponentSource.libraries => _repository.libraries(server),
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

  bool _accept(String key, int revision) =>
      !_disposed && _revisions[key] == revision;

  void _onServersChanged() {
    if (!_disposed) unawaited(refresh());
  }

  void _onTmdbPreferencesChanged() {
    final value = preferences;
    if (_disposed || value == null) return;
    final configuration =
        '${value.tmdbReadAccessToken}|${value.tmdbApiBaseUrl}|${value.tmdbLanguage}|${value.resumeIdentity}';
    if (_tmdbConfiguration == configuration) return;
    _tmdbConfiguration = configuration;
    snapshots.removeWhere(
      (_, snapshot) =>
          snapshot.source.serverSource == CupertinoHomeComponentSource.resume,
    );
    unawaited(refresh());
  }

  String _configurationSignature(
    CupertinoHomePageConfiguration page,
    String? defaultServerId,
  ) => '$defaultServerId|${page.toJson()}';

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_onServersChanged);
    unawaited(_changes.cancel());
    ForwardWidgets.instance.removeListener(_widgetsChanged);
    preferences?.removeListener(_onTmdbPreferencesChanged);
    _repository.dispose();
    _tmdb.dispose();
    super.dispose();
  }
}
