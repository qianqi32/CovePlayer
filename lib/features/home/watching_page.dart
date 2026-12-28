import 'watch_calendar.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' as cupertino;

import '../../ui/cove_poster_image.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/trakt/trakt_service.dart';
import '../../core/storage/app_preferences.dart';
import '../../ui/typography.dart';
import '../library/media_item.dart';
import '../library/media_identity.dart';
import '../library/cupertino_media_menu.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import '../servers/server_kind_icon.dart';
import '../servers/media_events.dart';
import '../servers/server_icon_cache.dart';
import '../servers/session_controller.dart';
import 'media_rail.dart';
import 'cupertino_home_components.dart';
import 'trakt_calendar_page.dart';
part 'watching_statistics.dart';
part 'watching_sources.dart';
part 'watching_favorites.dart';
part 'watching_history.dart';

class WatchingPage extends StatefulWidget {
  const WatchingPage({
    super.key,
    required this.server,
    this.initialSection = WatchingSection.nextUp,
  });
  final Server server;
  final WatchingSection initialSection;

  @override
  State<WatchingPage> createState() => _WatchingPageState();
}

class _WatchingPageState extends State<WatchingPage> {
  late final StreamSubscription<MediaChange> _changes;
  final _repository = MediaServerRepository();
  late Future<List<MediaItem>> _history;
  late Future<List<MediaItem>> _nextUp;
  late WatchingSection _section;
  Completer<void>? _requestAbort;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    _changes = MediaChange.events.listen((change) {
      if (change.matches(widget.server)) setState(_reload);
    });
    _reload();
  }

  void _reload() {
    final previous = _requestAbort;
    if (previous != null && !previous.isCompleted) previous.complete();
    final requestAbort = Completer<void>();
    _requestAbort = requestAbort;
    _history = _repository.watchHistory(
      widget.server,
      abortTrigger: requestAbort.future,
    );
    _nextUp = _repository.nextUpItems(
      widget.server,
      abortTrigger: requestAbort.future,
    );
  }

  Future<void> _refresh() async {
    setState(_reload);
    await Future.wait([_history, _nextUp]);
  }

  void _open(MediaItem item) => Navigator.of(context).pushNamed(
    AppRoutes.detail,
    arguments: ServerMediaItemArguments(server: widget.server, item: item),
  );

  @override
  void dispose() {
    unawaited(_changes.cancel());
    final requestAbort = _requestAbort;
    if (requestAbort != null && !requestAbort.isCompleted) {
      requestAbort.complete();
    }
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showingNextUp = _section == WatchingSection.nextUp;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        CoveSegmentedControl<WatchingSection>(
          value: _section,
          items: [
            CoveSegmentedItem(
              value: WatchingSection.nextUp,
              icon: const Icon(Icons.skip_next_rounded),
              label: context.l10n.text('下一集'),
            ),
            CoveSegmentedItem(
              value: WatchingSection.history,
              icon: const Icon(Icons.history_rounded),
              label: context.l10n.text('观看记录'),
            ),
          ],
          onChanged: (value) => setState(() => _section = value),
        ),
        const SizedBox(height: 12),
        MediaRailSection(
          title: context.l10n.text(showingNextUp ? '下一集' : '观看记录'),
          server: widget.server,
          future: showingNextUp ? _nextUp : _history,
          onOpen: _open,
          onRetry: () => setState(_reload),
          showProgress: !showingNextUp,
          hideWhenEmpty: showingNextUp,
        ),
      ],
    );
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.cupertino) {
      return _buildCupertino(context, showingNextUp);
    }
    if (interfaceStyle == CoveInterfaceStyle.fluent) {
      return CovePageScaffold(title: context.l10n.text('观看管理'), body: list);
    }
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.text('观看管理'))),
      body: RefreshIndicator(onRefresh: _refresh, child: list),
    );
  }

  Widget _buildCupertino(BuildContext context, bool showingNextUp) {
    final future = showingNextUp ? _nextUp : _history;
    return CoveCupertinoPage(
      title: context.l10n.text('观看'),
      role: CoveCupertinoPageRole.standard,
      onRefresh: _refresh,
      children: [
        CoveSegmentedControl<WatchingSection>(
          value: _section,
          items: [
            CoveSegmentedItem(
              value: WatchingSection.nextUp,
              label: context.l10n.text('下一集'),
            ),
            CoveSegmentedItem(
              value: WatchingSection.history,
              label: context.l10n.text('观看记录'),
            ),
          ],
          onChanged: (value) => setState(() => _section = value),
        ),
        const SizedBox(height: 18),
        CoveCupertinoSectionTitle(
          context.l10n.text(showingNextUp ? '下一集' : '观看记录'),
        ),
        FutureBuilder<List<MediaItem>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: cupertino.CupertinoActivityIndicator(),
              );
            }
            if (snapshot.hasError) {
              return CoveCupertinoStatus(
                message: context.l10n.text('暂时无法加载观看内容'),
                onRetry: () => setState(_reload),
              );
            }
            final items = snapshot.data ?? const <MediaItem>[];
            if (items.isEmpty) {
              return CoveCupertinoStatus(
                message: context.l10n.text(
                  showingNextUp ? '暂无下一集内容' : '暂无观看记录',
                ),
              );
            }
            return Column(
              children: [
                for (final item in items)
                  _WatchingLandscapeRow(
                    server: widget.server,
                    item: item,
                    showResumePosition: !showingNextUp,
                    showLastPlayed: !showingNextUp,
                    onOpen: () => _open(item),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

enum WatchingSection { nextUp, history }

enum _CupertinoWatchingSection {
  continueWatching,
  favorites,
  following,
  statistics,
}

class _WatchingStatisticsSource {
  const _WatchingStatisticsSource({
    required this.server,
    this.items = const [],
    this.failed = false,
  });

  final Server server;
  final List<MediaItem> items;
  final bool failed;
}

enum _WatchingItemAction { favorite, played, removeResume }

class CupertinoWatchingPage extends StatefulWidget {
  CupertinoWatchingPage({
    super.key,
    required this.session,
    required this.trakt,
    required this.onResume,
    required this.preferences,
  }) : resumeIdentity = preferences.resumeIdentity,
       favoritesIdentity = preferences.favoritesIdentity;

  final (String, int?) resumeIdentity;
  final (String, int?) favoritesIdentity;
  final SessionController session;
  final TraktService trakt;
  final Future<void> Function(Server, MediaItem) onResume;
  final AppPreferences preferences;

  @override
  State<CupertinoWatchingPage> createState() => _CupertinoWatchingPageState();
}

class _CupertinoWatchingPageState extends State<CupertinoWatchingPage> {
  void _refreshView(VoidCallback change) => setState(change);

  late final _repository = MediaServerRepository(
    activityPreferences: widget.preferences,
  );
  final _calendarKey = GlobalKey<TraktCalendarViewState>();
  var _section = _CupertinoWatchingSection.continueWatching;
  bool _openingResume = false;
  bool _padGrid = false;
  bool? _groupByServer;
  bool get _grouped =>
      _groupByServer ?? !CoveCupertinoLayout.usesAndroidStyle(context);
  String? _selectedServerId;
  final Set<String> _expandedServerIds = {};
  Completer<void>? _requestAbort;
  final _completedRows = <String, List<MediaItem>>{};
  Map<String, Future<List<MediaItem>>> _continueWatching = const {};
  Map<String, Future<List<MediaItem>>> _favorites = const {};
  Future<CalendarServerShows>? _calendarShowsRequest;
  late Future<List<_WatchingStatisticsSource>> _statistics;
  bool _statisticsDirty = false;
  late final StreamSubscription<MediaChange> _changes;
  final Map<String, List<MediaItem>> _cachedItems = {};
  final Set<String> _refreshingSources = {};
  final Set<String> _failedSources = {};

  @override
  void initState() {
    super.initState();
    _selectedServerId = widget.session.activeServer?.id;
    _changes = MediaChange.events.listen((change) {
      if (!widget.session.servers.any(change.matches)) return;
      _calendarShowsRequest = null;
      _statisticsDirty = true;
      _refreshAfterAction(change.server);
    });
    _expandedServerIds.addAll(
      widget.session.servers.map((server) => server.id),
    );
    _reload();
  }

  @override
  void didUpdateWidget(CupertinoWatchingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final resumeChanged = oldWidget.resumeIdentity != widget.resumeIdentity;
    final favoritesChanged =
        oldWidget.favoritesIdentity != widget.favoritesIdentity;
    if (!resumeChanged && !favoritesChanged) return;

    final servers = List<Server>.of(widget.session.servers);
    final abort = _requestAbort!.future;
    for (final section in [
      if (resumeChanged) _CupertinoWatchingSection.continueWatching,
      if (favoritesChanged) _CupertinoWatchingSection.favorites,
    ]) {
      for (final server in servers) {
        _cachedItems.remove(_sourceKey(section, server));
        _startSourceLoad(section, server, abortTrigger: abort, notify: false);
      }
    }
    if (resumeChanged) {
      _completedRows.clear();
      _statistics = _loadStatistics(servers, abort);
      _statisticsDirty = false;
    }
  }

  void _reload() {
    _calendarShowsRequest = null;
    final previous = _requestAbort;
    if (previous != null && !previous.isCompleted) previous.complete();
    final abort = Completer<void>();
    _requestAbort = abort;
    final servers = List<Server>.of(widget.session.servers);
    _completedRows.clear();
    _continueWatching = {};
    _favorites = {};
    for (final section in const [
      _CupertinoWatchingSection.continueWatching,
      _CupertinoWatchingSection.favorites,
    ]) {
      for (final server in servers) {
        _startSourceLoad(
          section,
          server,
          abortTrigger: abort.future,
          notify: false,
        );
      }
    }
    _statistics = _loadStatistics(servers, abort.future);
    _statisticsDirty = false;
  }

  Future<List<_WatchingStatisticsSource>> _loadStatistics(
    List<Server> servers,
    Future<void> abortTrigger,
  ) async {
    return Future.wait(
      servers.map((server) async {
        try {
          final results = await Future.wait([
            _statisticsRequest(
              _repository
                  .watchHistory(
                    server,
                    maxItems: 500,
                    abortTrigger: abortTrigger,
                  )
                  .timeout(const Duration(seconds: 20)),
            ),
            _statisticsRequest(
              (_continueWatching[server.id] ??
                      Future.value(const <MediaItem>[]))
                  .timeout(const Duration(seconds: 20)),
            ),
          ]);
          final itemsById = <String, MediaItem>{};
          for (final item in [...results[0].items, ...results[1].items]) {
            itemsById[item.id] = item;
          }
          final items = itemsById.values.toList(growable: false)
            ..sort(
              (left, right) => (right.lastPlayedAt ?? DateTime(0)).compareTo(
                left.lastPlayedAt ?? DateTime(0),
              ),
            );
          return _WatchingStatisticsSource(
            server: server,
            items: items,
            failed: results.any((result) => result.failed),
          );
        } on Object {
          return _WatchingStatisticsSource(server: server, failed: true);
        }
      }),
    );
  }

  static Future<({List<MediaItem> items, bool failed})> _statisticsRequest(
    Future<List<MediaItem>> request,
  ) async {
    try {
      return (items: await request, failed: false);
    } on Object {
      return (items: const <MediaItem>[], failed: true);
    }
  }

  static Future<T> _observe<T>(Future<T> future) {
    future.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return future;
  }

  Future<void> _refresh() async {
    if (_section == _CupertinoWatchingSection.following) {
      await _calendarKey.currentState?.refresh();
      return;
    }
    if (_section == _CupertinoWatchingSection.statistics) {
      setState(_reload);
      await _statistics;
      return;
    }
    final futures = <Future<List<MediaItem>>>[];
    for (final server in List<Server>.of(widget.session.servers)) {
      futures.add(_startSourceLoad(_section, server));
    }
    for (final future in futures) {
      try {
        await future;
      } on Object {
        // 每个服务器分组独立显示错误，离线来源不阻塞其余来源刷新。
      }
    }
  }

  Future<CalendarServerShows> _calendarShows(bool forceRefresh) {
    if (forceRefresh) _calendarShowsRequest = null;
    return _calendarShowsRequest ??= _loadCalendarShows();
  }

  Future<void> _playCalendarEpisode(
    TraktEpisode episode,
    bool Function() isCurrent,
  ) async {
    final tmdbId = episode.showId;
    if (tmdbId == null || tmdbId <= 0) return;
    final activeServer = widget.session.activeServer;
    final servers = widget.session.servers;
    final title = episode.showTitle;
    final result = await _repository
        .searchOtherPlaybackSources(
          [
            ?activeServer,
            ...servers.where((server) => server.id != activeServer?.id),
          ],
          reference: MediaItem(
            id: 'tmdb:$tmdbId:${episode.season}:${episode.number}',
            name: episode.title,
            type: 'Episode',
            isFolder: false,
            isVirtual: true,
            seriesName: title,
            parentIndexNumber: episode.season,
            indexNumber: episode.number,
          ),
          titleTerms: {title},
          seriesTmdbId: '$tmdbId',
          requireSeriesTmdbMatch: true,
        )
        .last;
    if (!mounted ||
        !isCurrent() ||
        _section != _CupertinoWatchingSection.following ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final match = result.entries.length <= 1
        ? result.entries.firstOrNull
        : await showCoveChoiceDialog<OtherPlaybackSource>(
            context,
            title: context.l10n.text('选择播放来源'),
            value: null,
            choices: [
              for (final row in result.entries)
                CoveChoiceOption(
                  value: row,
                  label: row.server.label,
                  description: row.item.title,
                ),
            ],
          );
    if (!mounted ||
        !isCurrent() ||
        (match == null && result.entries.isNotEmpty)) {
      return;
    }
    if (match == null) {
      showCoveFeedback(
        context,
        context.l10n.text(
          result.unavailableServers > 0 ? '部分媒体服务器不可用，暂未找到本集' : '媒体库中未找到本集',
        ),
      );
      return;
    }
    await Navigator.of(context, rootNavigator: true).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: match.server,
        item: match.item,
        autoplay: true,
      ),
    );
  }

  Future<CalendarServerShows> _loadCalendarShows() async {
    final sources = widget.preferences.calendarServerSources;
    final shows = <int, TraktTrackedShow>{};
    var failedSources = 0;
    for (final server in List<Server>.of(widget.session.servers)) {
      for (final source in sources) {
        try {
          final items = switch (source) {
            CalendarServerSource.continueWatching =>
              await _repository.resumeItems(server, serverOnly: true),
            CalendarServerSource.recentHistory =>
              await _repository.watchHistory(server, maxItems: 100),
            CalendarServerSource.favorites =>
              await _repository.calendarFavoriteSeries(server),
          };
          final seriesById = <String, Future<MediaDetail>>{};
          for (final item in items) {
            final MediaItem series;
            if (item.isSeries) {
              series = item;
            } else if (item.type == 'Episode' && item.seriesId != null) {
              series = await (seriesById[item.seriesId!] ??= _repository.detail(
                server,
                item.seriesId!,
              ));
            } else {
              continue;
            }
            final tmdbId = int.tryParse(series.tmdbId ?? '');
            if (tmdbId == null || tmdbId <= 0) continue;
            final tvdbId = int.tryParse(
              series.providerIds.entries
                      .where(
                        (entry) =>
                            entry.key.toLowerCase() == 'tvdb' ||
                            entry.key.toLowerCase() == 'thetvdb',
                      )
                      .firstOrNull
                      ?.value ??
                  '',
            );
            shows.putIfAbsent(
              tmdbId,
              () => TraktTrackedShow(
                tmdbId: tmdbId,
                traktId: null,
                title: series.name,
                year: series.year,
                tvdbId: tvdbId,
              ),
            );
          }
        } on Object {
          failedSources++;
        }
      }
    }
    return CalendarServerShows(
      shows: List.unmodifiable(shows.values),
      failedSources: failedSources,
    );
  }

  Future<List<MediaItem>> _startSourceLoad(
    _CupertinoWatchingSection section,
    Server server, {
    Future<void>? abortTrigger,
    bool notify = true,
  }) {
    final key = _sourceKey(section, server);
    if (section == _CupertinoWatchingSection.continueWatching) {
      _statisticsDirty = true;
    }
    final future = _observe(switch (section) {
      _CupertinoWatchingSection.continueWatching => _repository.resumeItems(
        server,
        abortTrigger: abortTrigger,
      ),
      _CupertinoWatchingSection.following => throw StateError(
        '追更日历不使用媒体服务器数据源',
      ),
      _CupertinoWatchingSection.statistics => throw StateError(
        '观看统计不使用单服务器数据源',
      ),
      _CupertinoWatchingSection.favorites => _repository.favorites(
        server,
        includeItemTypes: 'Movie,Series,Episode,Video',
        abortTrigger: abortTrigger,
      ),
    });
    _futuresFor(section)[server.id] = future;
    if (section == _CupertinoWatchingSection.continueWatching &&
        !server.isPrivate &&
        server.includeInAggregation &&
        widget.session.servers.length > 1) {
      _repository
          .recentCompletions(server, abortTrigger: abortTrigger)
          .then(
            (items) {
              if (mounted && _continueWatching[server.id] == future) {
                setState(() => _completedRows[key] = items);
              }
            },
            onError: (Object _) {
              if (mounted && _continueWatching[server.id] == future) {
                setState(() => _completedRows.remove(key));
              }
            },
          );
    }
    _refreshingSources.add(key);
    _failedSources.remove(key);
    if (notify && mounted) setState(() {});
    future.then<void>(
      (items) {
        if (!mounted || _futuresFor(section)[server.id] != future) return;
        setState(() {
          _cachedItems[key] = items;
          _refreshingSources.remove(key);
          _failedSources.remove(key);
        });
      },
      onError: (Object _, StackTrace _) {
        if (!mounted || _futuresFor(section)[server.id] != future) return;
        setState(() {
          _refreshingSources.remove(key);
          _failedSources.add(key);
        });
      },
    );
    return future;
  }

  Map<String, Future<List<MediaItem>>> _futuresFor(
    _CupertinoWatchingSection section,
  ) => switch (section) {
    _CupertinoWatchingSection.continueWatching => _continueWatching,
    _CupertinoWatchingSection.following => throw StateError('追更日历不使用媒体服务器数据源'),
    _CupertinoWatchingSection.statistics => throw StateError('观看统计不使用单服务器数据源'),
    _CupertinoWatchingSection.favorites => _favorites,
  };

  Key _sourceViewKey(Server server) {
    // 更换同步账号后，FutureBuilder 不应继续展示上个账号的快照。
    final identity = _section == _CupertinoWatchingSection.favorites
        ? widget.favoritesIdentity
        : widget.resumeIdentity;
    return ValueKey((_sourceKey(_section, server), identity));
  }

  String _sourceKey(_CupertinoWatchingSection section, Server server) =>
      '${section.name}:${server.id}:${server.userId}';

  void _retrySource(Server server) {
    _startSourceLoad(_section, server);
  }

  Future<List<MediaItem>> _futureFor(Server server) => switch (_section) {
    _CupertinoWatchingSection.continueWatching =>
      _continueWatching[server.id] ?? Future.value(const <MediaItem>[]),
    _CupertinoWatchingSection.following => throw StateError('追更日历不使用媒体服务器数据源'),
    _CupertinoWatchingSection.statistics => throw StateError('观看统计不使用单服务器数据源'),
    _CupertinoWatchingSection.favorites =>
      _favorites[server.id] ?? Future.value(const <MediaItem>[]),
  };

  Server? get _selectedServer {
    final servers = widget.session.servers;
    return servers
            .where((server) => server.id == _selectedServerId)
            .firstOrNull ??
        servers.firstOrNull;
  }

  Future<void> _showServerPicker() async {
    final servers = widget.session.servers;
    Widget buildPicker(
      BuildContext sheetContext,
      ScrollController? scrollController,
    ) => CoveModalSheetContent(
      title: '选择服务器',
      showDragHandle: true,
      scrollController: scrollController,
      contentPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      content: Column(
        children: [
          for (final (index, server) in servers.indexed)
            CoveCupertinoGroupedRow(
              first: index == 0,
              last: index == servers.length - 1,
              child: cupertino.CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                onPressed: () => Navigator.pop(sheetContext, server),
                child: Row(
                  children: [
                    _serverIcon(server, 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        server.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: CoveCupertinoColors.primaryText(sheetContext),
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (server.id == _selectedServer?.id)
                      Icon(
                        cupertino.CupertinoIcons.check_mark,
                        color: CoveCupertinoColors.selectionAccent(context),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    final selected = await showCoveAdaptiveSheet<Server>(
      context,
      barrierLabel: '关闭服务器选择',
      builder: (sheetContext) => buildPicker(sheetContext, null),
      snapBuilder: (sheetContext, controller) =>
          buildPicker(sheetContext, controller),
    );
    if (!mounted || selected == null) return;
    setState(() => _selectedServerId = selected.id);
  }

  Future<void> _open(
    Server server,
    MediaItem item, {
    bool resume = false,
    Rect? origin,
  }) async {
    if (resume && item.isPlayable) {
      if (_openingResume) return;
      _openingResume = true;
      try {
        await widget.onResume(server, item);
        if (mounted &&
            widget.session.servers.any(
              MediaChange(server, libraryChanged: false).matches,
            )) {
          _startSourceLoad(_CupertinoWatchingSection.continueWatching, server);
        }
      } finally {
        _openingResume = false;
      }
      return;
    }
    await Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: server,
        item: item,
        originRect: origin,
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    final requestAbort = _requestAbort;
    if (requestAbort != null && !requestAbort.isCompleted) {
      requestAbort.complete();
    }
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final servers = widget.session.servers;
    return CoveCupertinoPage(
      title: '',
      header: _header(context),
      onRefresh: _refresh,
      children: [
        if (_section == _CupertinoWatchingSection.following)
          TraktCalendarView(
            key: _calendarKey,
            trakt: widget.trakt,
            preferences: widget.preferences,
            serverShows: _calendarShows,
            playLibraryEpisode: servers.isEmpty ? null : _playCalendarEpisode,
          )
        else if (_section == _CupertinoWatchingSection.statistics) ...[
          WatchCalendar(
            key: ObjectKey(_statistics),
            servers: servers,
            onOpen: _open,
          ),
          const SizedBox(height: 16),
          _statisticsView(context),
        ] else if (servers.isEmpty)
          const CoveCupertinoStatus(message: '添加媒体来源后，这里会显示观看内容')
        else if (_section == _CupertinoWatchingSection.continueWatching &&
            (CoveCupertinoLayout.isAndroidPad(context) || !_grouped))
          _mergedContinueWatching(servers)
        else if (_section == _CupertinoWatchingSection.continueWatching)
          for (final server in servers) _serverGroup(context, server)
        else
          _selectedServerContent(context),
      ],
    );
  }
}
