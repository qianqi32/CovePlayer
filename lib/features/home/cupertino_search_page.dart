import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_motion.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../scraped_library/scraped_library_pages.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/search_history_store.dart';
import '../../ui/typography.dart';
import '../library/media_image_request.dart';
import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../library/cupertino_media_menu.dart';
import '../library/person_page.dart';
import '../library/tmdb_api.dart';
import '../widgets/forward_widget_search.dart';
import 'forward_widgets.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import 'cupertino_home_components.dart';
import 'cupertino_public_detail.dart';
import 'cupertino_search_components.dart';
part 'search_result_sections.dart';
part 'search_poster_results.dart';
part 'search_source_picker.dart';
part 'search_public_results.dart';

bool _useAndroidSearchPosters(BuildContext context) =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class CupertinoSearchPage extends StatefulWidget {
  const CupertinoSearchPage({
    super.key,
    required this.preferences,
    required this.session,
    this.client,
    this.initialQuery = '',
    this.initialWidgetItem,
    this.initialServerId,
    this.backgroundColor,
  });

  final http.Client? client;
  final AppPreferences preferences;
  final SessionController session;
  final String initialQuery;
  final TmdbDiscoveryItem? initialWidgetItem;
  final String? initialServerId;
  final Color? backgroundColor;

  @override
  State<CupertinoSearchPage> createState() => _CupertinoSearchPageState();
}

class _CupertinoSearchPageState extends State<CupertinoSearchPage> {
  static const _historyKey = '__cupertino_search__';
  static const _previousHistoryKey = '__tmdb_public__';

  late final _client = TmdbClient(
    client: widget.client,
    token: widget.preferences.tmdbReadAccessToken,
    preferences: widget.preferences,
  );
  late final _repository = MediaServerRepository(client: widget.client);
  final _historyStore = SearchHistoryStore();
  final _query = TextEditingController();
  Timer? _debounce;
  List<TmdbDiscoveryItem>? _mediaResults;
  List<TmdbPersonSearchItem>? _peopleResults;
  List<_ServerSearchResult> _serverResults = const [];
  List<_ServerPeopleSearchResult> _serverPeopleResults = const [];
  Object? _tmdbError;
  List<String> _history = const [];
  var _mode = _PublicSearchMode.titles;
  var _mediaType = CoveCupertinoSearchMediaType.all;
  var _searching = false;
  Object? _searchError;
  (
    String,
    _PublicSearchMode,
    CoveCupertinoSearchScope,
    CoveCupertinoSearchMediaType,
  )?
  _submitted;
  String get _submittedQuery => _submitted?.$1 ?? '';
  var _searchRevision = 0;
  var _lastQuery = '';
  String? _tmdbConfiguration;
  late CoveCupertinoSearchScope _scope;
  late Set<String> _selectedSourceIds;
  static const _tmdbSource = '__tmdb_public__';

  List<Server> get _servers => List<Server>.of(widget.session.servers);
  bool get _hasPrivateSearchScope => _servers.isNotEmpty;
  List<ForwardSearchGroup> _widgetGroups = const [];
  bool get _hasPublicSearchScope =>
      _client.isConfigured || forwardSearchSources.isNotEmpty;
  Set<String> get _availableSourceIds => switch (_scope) {
    CoveCupertinoSearchScope.myMedia => {
      for (final server in _servers) server.id,
    },
    CoveCupertinoSearchScope.publicContent => {
      if (_client.isConfigured) _CupertinoSearchPageState._tmdbSource,
      ...forwardSearchSources.keys,
    },
  };
  Set<String> get _defaultSourceIds => _sourceIdsForScope(_scope);

  @override
  void initState() {
    super.initState();
    widget.preferences.addListener(_onTmdbPreferencesChanged);
    _tmdbConfiguration = _currentTmdbConfiguration;
    _scope = _servers.isEmpty
        ? CoveCupertinoSearchScope.publicContent
        : CoveCupertinoSearchScope.myMedia;
    final initialServerId = widget.initialServerId;
    _selectedSourceIds =
        initialServerId != null &&
            _servers.any((server) => server.id == initialServerId)
        ? {initialServerId}
        : _defaultSourceIds;
    if (defaultTargetPlatform == TargetPlatform.android) {
      ForwardWidgets.instance.ready.then(
        (_) {
          if (!mounted ||
              forwardSearchSources.isEmpty ||
              _selectedSourceIds.containsAll(forwardSearchSources.keys)) {
            return;
          }
          setState(() {
            if (_scope == CoveCupertinoSearchScope.publicContent) {
              _selectedSourceIds.addAll(forwardSearchSources.keys);
            }
          });
          if (_scope == CoveCupertinoSearchScope.publicContent &&
              _query.text.trim().isNotEmpty) {
            unawaited(_search());
          }
        },
        onError: (Object _) {
          if (mounted) showCoveFeedback(context, '组件搜索来源加载失败');
        },
      );
    }
    if (widget.preferences.searchHistoryEnabled) {
      unawaited(_loadHistory());
    }
    final initial = widget.initialQuery.trim();
    if (initial.isNotEmpty) {
      _query.text = initial;
      _lastQuery = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_search(widgetItem: widget.initialWidgetItem));
      });
    }
  }

  @override
  void dispose() {
    widget.preferences.removeListener(_onTmdbPreferencesChanged);
    _debounce?.cancel();
    _query.dispose();
    _client.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _onTmdbPreferencesChanged() {
    final configuration = _currentTmdbConfiguration;
    if (_tmdbConfiguration == configuration) return;
    _tmdbConfiguration = configuration;
    if (_scope == CoveCupertinoSearchScope.publicContent &&
        !_hasPublicSearchScope &&
        _hasPrivateSearchScope) {
      setState(() {
        _scope = CoveCupertinoSearchScope.myMedia;
        _selectedSourceIds = _defaultSourceIds;
      });
    } else if (_scope == CoveCupertinoSearchScope.publicContent &&
        _hasPublicSearchScope &&
        _selectedSourceIds.isEmpty) {
      setState(() => _selectedSourceIds = _defaultSourceIds);
    }
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  void _changed(String value) {
    if (_lastQuery == value) return;
    _lastQuery = value;
    _debounce?.cancel();
    _searchRevision++;
    setState(() {
      _searching = value.trim().isNotEmpty;
      if (_searching) return;
      _mediaResults = null;
      _peopleResults = null;
      _serverResults = const [];
      _serverPeopleResults = const [];
      _tmdbError = null;
      _searchError = null;
      _submitted = null;
    });
    if (value.trim().isEmpty) return;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_search()),
    );
  }

  Future<void> _search({
    TmdbDiscoveryItem? widgetItem,
    bool recordHistory = false,
    bool resetResults = false,
    bool retryFailed = false,
  }) async {
    if (retryFailed && _searching) return;
    _debounce?.cancel();
    final term = _query.text.trim();
    if (term.isEmpty) return;
    final revision = ++_searchRevision;
    final mode = _mode;
    final scope = _scope;
    final mediaType = _mediaType;
    final sourceIds = Set<String>.of(_selectedSourceIds);
    final includeTmdb =
        scope == CoveCupertinoSearchScope.publicContent &&
        sourceIds.contains(_tmdbSource);
    final query = (term, mode, scope, mediaType);
    final reuse = retryFailed && query == _submitted && !resetResults;
    final reuseTmdb = reuse && _tmdbError == null;
    final titles = {
      if (reuse)
        for (final result in _serverResults)
          if (result.error == null) result.server.id: result,
    };
    final peopleByServer = {
      if (reuse)
        for (final result in _serverPeopleResults)
          if (result.error == null) result.server.id: result,
    };
    final selectedServers = scope == CoveCupertinoSearchScope.myMedia
        ? _servers
              .where((server) => sourceIds.contains(server.id))
              .toList(growable: false)
        : const <Server>[];
    setState(() {
      _searching = true;
      _searchError = null;
      if (resetResults) {
        _submitted = null;
        _tmdbError = null;
        _mediaResults = null;
        _peopleResults = null;
        _serverResults = const [];
        _serverPeopleResults = const [];
      }
    });
    if (recordHistory && widget.preferences.searchHistoryEnabled) {
      unawaited(_recordHistory(term));
    }
    try {
      if (mode == _PublicSearchMode.titles) {
        final results = await Future.wait<Object>([
          searchForward(term, sourceIds, _client, force: retryFailed),
          if (includeTmdb)
            if (reuseTmdb && _mediaResults != null)
              Future<Object>.value(_mediaResults!)
            else
              _client
                  .search(term)
                  .then<Object>(
                    (items) => items,
                    onError: (Object error) => error,
                  ),
          Future.wait(
            selectedServers.map((server) async {
              try {
                final cached = titles[server.id];
                if (cached != null) return cached;
                final provider = widgetItem?.widgetProviderIds?.entries
                    .where((pair) => RegExp(r'^[1-9]\d*$').hasMatch(pair.value))
                    .firstOrNull;
                if (provider != null && widgetItem != null) {
                  try {
                    final exact = await _repository.searchByProvider(
                      server,
                      provider,
                      !widgetItem.hasKnownMediaType
                          ? 'Movie,Series'
                          : widgetItem.isMovie
                          ? 'Movie'
                          : 'Series',
                    );
                    if (exact.isNotEmpty) {
                      return _ServerSearchResult(server, exact);
                    }
                  } on MediaServerException catch (error) {
                    if (!error.isUnsupportedRoute && error.statusCode != 400) {
                      rethrow;
                    }
                  }
                }
                final items = await _repository.search(
                  server,
                  term,
                  includeItemTypes: switch (mediaType) {
                    CoveCupertinoSearchMediaType.all => 'Movie,Series,Episode',
                    CoveCupertinoSearchMediaType.movies => 'Movie',
                    CoveCupertinoSearchMediaType.series => 'Series',
                    CoveCupertinoSearchMediaType.episodes => 'Episode',
                    CoveCupertinoSearchMediaType.videoAudio =>
                      'Video,MusicVideo,Audio',
                    CoveCupertinoSearchMediaType.collections =>
                      'BoxSet,Playlist,MusicAlbum',
                  },
                );
                return _ServerSearchResult(server, items);
              } on Object catch (error) {
                return _ServerSearchResult(server, const [], error);
              }
            }),
          ),
        ]);
        if (!_isCurrentSearch(
          revision,
          term,
          mode,
          scope,
          mediaType,
          sourceIds,
        )) {
          return;
        }
        setState(() {
          _searching = false;
          _submitted = query;
          _widgetGroups = filterForwardSearch(
            results.first as List<ForwardSearchGroup>,
            movies: mediaType == CoveCupertinoSearchMediaType.movies,
            series: mediaType == CoveCupertinoSearchMediaType.series,
          );
          final tmdb = includeTmdb ? results[1] : null;
          _tmdbError = tmdb is Object && tmdb is! List ? tmdb : null;
          final publicItems = tmdb is List<TmdbDiscoveryItem>
              ? tmdb
              : const <TmdbDiscoveryItem>[];
          _mediaResults = switch (mediaType) {
            CoveCupertinoSearchMediaType.all => publicItems,
            CoveCupertinoSearchMediaType.movies =>
              publicItems.where((item) => item.isMovie).toList(growable: false),
            CoveCupertinoSearchMediaType.series =>
              publicItems
                  .where((item) => !item.isMovie)
                  .toList(growable: false),
            CoveCupertinoSearchMediaType.episodes ||
            CoveCupertinoSearchMediaType.videoAudio ||
            CoveCupertinoSearchMediaType.collections =>
              const <TmdbDiscoveryItem>[],
          };
          _serverResults = results.last as List<_ServerSearchResult>;
        });
        if (mounted &&
            widgetItem != null &&
            term == widgetItem.title.trim() &&
            scope == CoveCupertinoSearchScope.myMedia &&
            ModalRoute.of(context)?.isCurrent == true &&
            _serverResults.every((result) => result.items.length < 50)) {
          final ids = widgetItem.widgetProviderIds ?? const <String, String>{};
          final year = int.tryParse(widgetItem.date?.split('-').first ?? '');
          final matches = <(Server, MediaItem)>[];
          final titles = <(Server, MediaItem)>[];
          for (final result in _serverResults) {
            for (final item in result.items) {
              if (item.type != 'Movie' && !item.isSeries) continue;
              if (widgetItem.hasKnownMediaType &&
                  item.isSeries == widgetItem.isMovie) {
                continue;
              }
              final shared = item.providerIds.entries.where(
                (pair) =>
                    pair.value.isNotEmpty &&
                    ids.containsKey(pair.key.toLowerCase()),
              );
              if (shared.isNotEmpty) {
                if (shared.every(
                      (pair) => ids[pair.key.toLowerCase()] == pair.value,
                    ) &&
                    (widgetItem.hasKnownMediaType ||
                        shared.any(
                          (pair) => pair.key.toLowerCase() != 'tmdb',
                        ))) {
                  matches.add((result.server, item));
                }
              } else if (item.name.trim().toLowerCase() == term.toLowerCase() &&
                  (year == null || year == item.year) &&
                  _serverResults.every((result) => result.error == null)) {
                titles.add((result.server, item));
              }
            }
          }
          final candidates = matches.isEmpty ? titles : matches;
          if (candidates.length == 1) Navigator.pop(context, candidates.single);
        }
      } else {
        final results = await Future.wait<Object>([
          if (includeTmdb)
            if (reuseTmdb && _peopleResults != null)
              Future<Object>.value(_peopleResults!)
            else
              _client
                  .searchPeople(term)
                  .then<Object>(
                    (items) => items,
                    onError: (Object error) => error,
                  ),
          Future.wait(
            selectedServers.map((server) async {
              try {
                final cached = peopleByServer[server.id];
                if (cached != null) return cached;
                final people = await _repository.searchPeople(server, term);
                return _ServerPeopleSearchResult(server, people);
              } on Object catch (error) {
                return _ServerPeopleSearchResult(server, const [], error);
              }
            }),
          ),
        ]);
        if (!_isCurrentSearch(
          revision,
          term,
          mode,
          scope,
          mediaType,
          sourceIds,
        )) {
          return;
        }
        setState(() {
          _searching = false;
          _submitted = query;
          final tmdb = includeTmdb ? results.first : null;
          _tmdbError = tmdb is Object && tmdb is! List ? tmdb : null;
          _peopleResults = tmdb is List<TmdbPersonSearchItem> ? tmdb : const [];
          _serverPeopleResults =
              results.last as List<_ServerPeopleSearchResult>;
        });
      }
    } on Object catch (error) {
      if (!_isCurrentSearch(
        revision,
        term,
        mode,
        scope,
        mediaType,
        sourceIds,
      )) {
        return;
      }
      setState(() {
        _searching = false;
        _submitted = query;
        _searchError = error;
        _mediaResults = null;
        _peopleResults = null;
        _serverResults = const [];
        _serverPeopleResults = const [];
      });
    }
  }

  Future<void> _loadHistory() async {
    final histories = await Future.wait([
      _historyStore.read(_historyKey).catchError((Object _) => <String>[]),
      _historyStore
          .read(_previousHistoryKey)
          .catchError((Object _) => <String>[]),
      ..._servers.map(
        (server) =>
            _historyStore.read(server.id).catchError((Object _) => <String>[]),
      ),
    ]);
    if (!mounted) return;
    final seen = <String>{};
    setState(
      () => _history = [
        for (final term in histories.expand((history) => history))
          if (seen.add(term.toLowerCase())) term,
      ].take(8).toList(),
    );
  }

  Future<void> _recordHistory(String term) async {
    try {
      final history = await _historyStore.add(_historyKey, term);
      if (mounted && _query.text.trim() == term) {
        setState(() => _history = history);
      }
    } on Object {
      // 搜索历史不可用时仍允许正常搜索。
    }
  }

  void _useHistory(String term) {
    _query
      ..text = term
      ..selection = TextSelection.collapsed(offset: term.length);
    _lastQuery = term;
    _debounce?.cancel();
    unawaited(_search(recordHistory: true));
  }

  Future<void> _clearHistory() async {
    try {
      await Future.wait([
        _historyStore.clear(_historyKey),
        _historyStore.clear(_previousHistoryKey),
        ..._servers.map((server) => _historyStore.clear(server.id)),
      ]);
      if (mounted) setState(() => _history = const []);
    } on Object {
      // 保留当前历史，避免把清除失败显示成成功。
    }
  }

  Future<void> _showSourcePicker() async {
    Widget sourcePicker(ScrollController? scrollController) =>
        CupertinoSearchSourcePicker(
          servers: _scope == CoveCupertinoSearchScope.myMedia
              ? _servers
              : const <Server>[],
          includeTmdb:
              _scope == CoveCupertinoSearchScope.publicContent &&
              _client.isConfigured,
          widgets: _scope == CoveCupertinoSearchScope.publicContent
              ? forwardSearchSources
              : const {},
          selectedSourceIds: _selectedSourceIds,
          defaultSourceIds: _defaultSourceIds,
          tmdbSourceId: _tmdbSource,
          scrollController: scrollController,
        );
    final selected = await showCoveAdaptiveSheet<Set<String>>(
      context,
      barrierLabel: context.l10n.text('关闭来源选择'),
      builder: (sheetContext) => sourcePicker(null),
      snapBuilder: (sheetContext, controller) => sourcePicker(controller),
    );
    if (!mounted || selected == null || _sameSources(selected)) return;
    setState(() => _selectedSourceIds = selected);
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  void _switchMode(_PublicSearchMode mode) {
    if (_mode == mode) return;
    setState(() {
      _mode = mode;
    });
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  void _switchScope(CoveCupertinoSearchScope scope) {
    if (scope == _scope) return;
    if (scope == CoveCupertinoSearchScope.myMedia && !_hasPrivateSearchScope) {
      return;
    }
    if (scope == CoveCupertinoSearchScope.publicContent &&
        !_hasPublicSearchScope) {
      return;
    }
    setState(() {
      _scope = scope;
      _selectedSourceIds = _sourceIdsForScope(scope);
      if (scope == CoveCupertinoSearchScope.publicContent &&
          _mediaType != CoveCupertinoSearchMediaType.all &&
          _mediaType != CoveCupertinoSearchMediaType.movies &&
          _mediaType != CoveCupertinoSearchMediaType.series) {
        _mediaType = CoveCupertinoSearchMediaType.all;
      }
      _mediaResults = null;
      _peopleResults = null;
      _serverResults = const [];
      _serverPeopleResults = const [];
      _tmdbError = null;
      _searchError = null;
      _searching = false;
      _submitted = null;
    });
    if (_query.text.trim().isNotEmpty) unawaited(_search());
  }

  void _switchMediaType(CoveCupertinoSearchMediaType mediaType) {
    if (_mediaType == mediaType) return;
    setState(() => _mediaType = mediaType);
    if (_query.text.trim().isNotEmpty) unawaited(_search(resetResults: true));
  }

  Future<void> _showMoreMediaTypes() async {
    final type = await showCoveCupertinoPicker<CoveCupertinoSearchMediaType>(
      context,
      title: '内容类型',
      options: {
        CoveCupertinoSearchMediaType.all: context.l10n.text('全部'),
        CoveCupertinoSearchMediaType.movies: context.l10n.text('电影'),
        CoveCupertinoSearchMediaType.series: context.l10n.text('剧集'),
        if (_scope == CoveCupertinoSearchScope.myMedia) ...{
          CoveCupertinoSearchMediaType.episodes: context.l10n.text('单集'),
          CoveCupertinoSearchMediaType.videoAudio: context.l10n.text('视频与音频'),
          CoveCupertinoSearchMediaType.collections: context.l10n.text('合集与音乐'),
        },
      },
      selected: _mediaType,
    );
    if (mounted && type != null) {
      _switchMediaType(type);
    }
  }

  List<String> get _suggestions {
    if (!widget.preferences.searchHistoryEnabled) return const [];
    final term = _query.text.trim().toLowerCase();
    if (term.isEmpty) return const [];
    return _history
        .where((item) => item.toLowerCase().contains(term))
        .where((item) => item.toLowerCase() != term)
        .take(5)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoSearchFrame(
    title: '搜索',
    autofocus: !CoveCupertinoLayout.isAndroidPad(context),
    controller: _query,
    placeholder: '搜索影片、剧集或演员',
    inlineTitle: true,
    backgroundColor: widget.backgroundColor,
    onChanged: _changed,
    onSubmitted: (_) => unawaited(_search(recordHistory: true)),
    leading: CoveCupertinoGlassIconButton(
      icon: CupertinoIcons.back,
      label: '返回',
      onPressed: () => Navigator.maybePop(context),
    ),
    topActions: [
      if (CoveCupertinoLayout.isAndroidPad(context))
        CoveCupertinoFloatingSurface(
          borderRadius: BorderRadius.circular(22),
          child: Container(
            width: 160,
            padding: const EdgeInsets.all(4),
            child: prism.SegmentedControl<_PublicSearchMode>(
              value: _mode,
              onChanged: _switchMode,
              segments: [
                for (final mode in _PublicSearchMode.values)
                  (
                    mode,
                    context.l10n.text(
                      mode == _PublicSearchMode.titles ? '影视' : '演员',
                    ),
                  ),
              ],
            ),
          ),
        ),
      if (_hasPrivateSearchScope && _hasPublicSearchScope)
        Builder(
          builder: (anchor) => CoveCupertinoGlassIconButton(
            icon: _scope == CoveCupertinoSearchScope.myMedia
                ? CupertinoIcons.cloud
                : CupertinoIcons.globe,
            label: '搜索范围',
            onPressed: () async {
              final selected =
                  await showCoveCupertinoPicker<CoveCupertinoSearchScope>(
                    context,
                    anchorContext: anchor,
                    title: '搜索范围',
                    selected: _scope,
                    options: {
                      CoveCupertinoSearchScope.myMedia: context.l10n.text(
                        '我的媒体',
                      ),
                      CoveCupertinoSearchScope.publicContent: context.l10n.text(
                        '公开内容',
                      ),
                    },
                  );
              if (mounted && selected != null) _switchScope(selected);
            },
          ),
        ),
      if (_scope == CoveCupertinoSearchScope.myMedia ||
          forwardSearchSources.isNotEmpty)
        CoveCupertinoGlassIconButton(
          icon: CupertinoIcons.slider_horizontal_3,
          label: '选择搜索来源',
          onPressed: _availableSourceIds.isEmpty ? null : _showSourcePicker,
        )
      else if (CoveCupertinoLayout.isAndroidPad(context))
        CoveCupertinoGlassIconButton(
          icon: CupertinoIcons.slider_horizontal_3,
          label: context.l10n.text('内容类型'),
          onPressed: _mode == _PublicSearchMode.titles
              ? _showMoreMediaTypes
              : null,
        ),
    ],
    child: _content(context),
  );
}
