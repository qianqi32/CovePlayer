import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/material.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart' as cove_modal;
import '../../app/cove_navigation.dart';
import '../../app/cove_motion.dart';
import '../../app/platform_interactions.dart';
import '../../app/device_layout.dart';
import '../../app/display_layout.dart';
import '../../app/router.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../core/storage/app_preferences.dart';
import '../player/wetrakr_playback_reporter.dart';
import '../../core/storage/library_display_preferences_store.dart';
import '../../ui/typography.dart';
import '../home/cupertino_home_components.dart';
import '../home/cupertino_search_components.dart';
import '../home/cupertino_search_page.dart';
import '../home/library_section.dart';
import '../home/media_rail.dart';
import '../servers/server.dart';
import '../servers/media_events.dart';
import '../servers/session_controller.dart';
import 'media_image_request.dart';
import 'cupertino_media_menu.dart';
import 'media_item.dart';
import 'media_server_repository.dart';

part 'library_page_cupertino.dart';
part 'library_page_refined.dart';
part 'library_page_filters.dart';
part 'library_page_windows.dart';

enum _LibraryType { all, movies, series }

enum _LibraryWatchState { all, unwatched, inProgress, watched, favorites }

enum _LibrarySort { name, added, year, rating }

enum _LibraryLayout { grid, list }

enum _LibraryCardOrientation { portrait, landscape }

enum _LibraryView { programs, genres, folders }

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.server,
    required this.library,
    this.repository,
    this.displayPreferencesStore,
    this.preferences,
    this.session,
  });

  final Server server;
  final MediaItem library;
  final MediaServerRepository? repository;
  final LibraryDisplayPreferencesStore? displayPreferencesStore;
  final AppPreferences? preferences;
  final SessionController? session;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final MediaServerRepository _repository;
  late final bool _ownsRepository;
  late final _displayPreferencesStore = widget.displayPreferencesStore ?? LibraryDisplayPreferencesStore.shared;
  final _scrollController = ScrollController();
  Timer? _savePositionTimer;
  double _lastOffset = 0;
  bool _restoringOffset = false;
  MediaItemPage? _page;
  Object? _error;
  var _isLoading = true;
  var _isLoadingMore = false;
  var _type = _LibraryType.all;
  var _watchState = _LibraryWatchState.all;
  var _sort = _LibrarySort.name;
  bool _reverseSort = false;
  var _layout = _LibraryLayout.grid;
  var _cardOrientation = _LibraryCardOrientation.portrait;
  var _view = _LibraryView.programs;
  List<MediaItem> _programItems = const [];
  var _facets = const MediaLibraryFacets();
  var _facetsLoaded = false;
  Set<String> _genres = const {};
  Set<String> _studios = const {};
  int? _year;
  var _requestVersion = 0;
  var _displayPreferencesVersion = 0;
  late final StreamSubscription<MediaChange> _changes;
  Completer<void>? _requestAbort;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? MediaServerRepository();
    _ownsRepository = widget.repository == null;
    _scrollController.addListener(_onScroll);
    _changes = MediaChange.events.listen((change) {
      if (change.matches(widget.server) && _requestVersion > 0) {
        unawaited(_load(reset: true, preservePosition: true));
      }
    });
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final version = ++_displayPreferencesVersion;
    final serverId = widget.server.id;
    final libraryId = widget.library.id;
    LibraryDisplayPreferences saved;
    try {
      saved = await _displayPreferencesStore.read(
        serverId, libraryId, userId: widget.server.userId,
      );
    } on Object {
      saved = const LibraryDisplayPreferences();
    }
    if (!mounted || version != _displayPreferencesVersion) return;
    setState(() {
      if (widget.preferences?.rememberLibraryTab == true) {
        _view = _LibraryView.values.where((view) => view.name == saved.view)
            .firstOrNull ?? _LibraryView.programs;
      }
      _type = _libraryTypeFromValue(saved.type) ?? _type;
      _watchState =
          _libraryWatchStateFromValue(saved.watchState) ?? _watchState;
      _sort = _librarySortFromValue(saved.sort) ?? _sort;
      _reverseSort = saved.reverseSort && CoveCupertinoLayout.usesAndroidStyle(context) &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
      _layout = _libraryLayoutFromValue(saved.layout) ?? _layout;
      _cardOrientation =
          _libraryCardOrientationFromValue(saved.cardOrientation) ??
          _cardOrientation;
      _genres = saved.genres.toSet();
      _studios = saved.studios.toSet();
      _year = saved.year;
    });
    final request = _requestVersion + 1;
    await _load(reset: true);
    if (!mounted || request != _requestVersion || _error != null ||
        widget.preferences?.rememberLibraryPosition != true ||
        saved.view != _view.name || !saved.scrollOffset.isFinite ||
        saved.scrollOffset <= 0) {
      return;
    }
    _restoringOffset = true;
    try {
      while (mounted && _restoringOffset && request == _requestVersion) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || !_restoringOffset || request != _requestVersion ||
            !_scrollController.hasClients) {
          return;
        }
        final position = _scrollController.position;
        final count = _page?.items.length ?? 0;
        if (saved.scrollOffset <= position.maxScrollExtent ||
            count >= (_page?.total ?? 0) || _error != null) {
          _scrollController.jumpTo(math.min(saved.scrollOffset, position.maxScrollExtent));
          break;
        }
        await _loadMore();
        if ((_page?.items.length ?? 0) <= count) break;
      }
    } finally {
      if (mounted && request == _requestVersion) {
        _restoringOffset = false;
        _onScroll();
      }
    }
  }

  Future<void> _saveDisplayPreferences({
    bool saveOffset = false,
    LibraryPage? previous,
  }) => _displayPreferencesStore.write(
    (previous ?? widget).server.id,
    (previous ?? widget).library.id,
    userId: (previous ?? widget).server.userId,
    view: (previous ?? widget).preferences?.rememberLibraryTab == true ||
            (previous ?? widget).preferences?.rememberLibraryPosition == true
        ? _view.name : null,
    scrollOffset: saveOffset && (previous ?? widget).preferences?.rememberLibraryPosition == true
        ? _lastOffset : 0,
    type: _type.name,
    watchState: _watchState.name,
    sort: _sort.name,
    reverseSort: _reverseSort,
    layout: _layout.name,
    cardOrientation: _cardOrientation.name,
    genres: _genres,
    studios: _studios,
    year: _year,
  );

  void _selectCardOrientation(_LibraryCardOrientation orientation) {
    if (_cardOrientation == orientation) return;
    setState(() => _cardOrientation = orientation);
    unawaited(_saveDisplayPreferences());
  }

  Future<void> _selectSort(_LibrarySort sort, {bool toggle = false}) async {
    if (_sort == sort && !toggle) return;
    setState(() {
      _reverseSort = _sort == sort && !_reverseSort;
      _sort = sort;
    });
    unawaited(_saveDisplayPreferences());
    await _load(reset: true);
  }

  void _toggleLayout() {
    setState(() {
      _layout = _layout == _LibraryLayout.grid
          ? _LibraryLayout.list
          : _LibraryLayout.grid;
    });
    unawaited(_saveDisplayPreferences());
  }

  Future<void> _showSort() async {
    final sort = await cove_modal.showCoveChoiceDialog<_LibrarySort>(
      context,
      title: context.l10n.text('排序方式'),
      value: _sort,
      presentation: cove_modal.CoveChoicePresentation.adaptiveSheet,
      choices: [
        for (final value in _LibrarySort.values)
          cove_modal.CoveChoiceOption(
            value: value,
            label: _sortLabel(context, value),
          ),
      ],
    );
    if (sort != null && mounted) await _selectSort(sort);
  }

  void _openSearch() {
    final preferences = widget.preferences;
    final session = widget.session;
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino &&
        preferences != null &&
        session != null) {
      Navigator.of(context).push(
        cupertino.CupertinoPageRoute<void>(
          builder: (_) => CupertinoSearchPage(
            preferences: preferences,
            session: session,
            initialServerId: widget.server.id,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pushNamed(AppRoutes.search, arguments: widget.server);
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isLoading) return;
    if (_restoringOffset && _scrollController.position.isScrollingNotifier.value) {
      _restoringOffset = false;
    }
    if (_restoringOffset) return;
    if (widget.preferences?.rememberLibraryPosition == true) {
      _lastOffset = math.max(0, _scrollController.offset);
      _savePositionTimer?.cancel();
      _savePositionTimer = Timer(const Duration(milliseconds: 450), () {
        unawaited(_saveDisplayPreferences(saveOffset: true));
      });
    }
    if (_scrollController.position.extentAfter < 640) {
      _loadMore();
    }
  }

  String get _includeItemTypes => switch (_type) {
    _LibraryType.all => 'Movie,Series',
    _LibraryType.movies => 'Movie',
    _LibraryType.series => 'Series',
  };

  String? get _filters => switch (_watchState) {
    _LibraryWatchState.all => null,
    _LibraryWatchState.unwatched => 'IsUnplayed',
    _LibraryWatchState.inProgress => 'IsResumable',
    _LibraryWatchState.watched => 'IsPlayed',
    _LibraryWatchState.favorites => 'IsFavorite',
  };

  String get _sortBy => switch (_sort) {
    _LibrarySort.name => 'SortName',
    _LibrarySort.added => 'DateCreated',
    _LibrarySort.year => 'ProductionYear',
    _LibrarySort.rating => 'CommunityRating',
  };

  bool get _descending => (_sort != _LibrarySort.name) != _reverseSort;

  void _cancelActiveRequest() {
    final abort = _requestAbort;
    _requestAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  Future<void> _load({required bool reset, bool preservePosition = false}) async {
    // A new filter or sort must supersede an in-flight next page. Otherwise a
    // stale page can be appended after the visible query has already changed.
    if (!reset && (_isLoadingMore || _isLoading)) return;
    final requestVersion = reset ? ++_requestVersion : _requestVersion;
    if (reset) {
      _restoringOffset = false;
      if (!preservePosition) {
        _lastOffset = 0;
        _savePositionTimer?.cancel();
      }
      _cancelActiveRequest();
      _requestAbort = Completer<void>();
      if (!preservePosition && _scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.jumpTo(0);
      }
    }
    final abortTrigger = _requestAbort?.future;
    final startIndex = reset ? 0 : (_page?.items.length ?? 0);
    if (reset) {
      setState(() {
        _isLoading = true;
        _isLoadingMore = false;
        _error = null;
      });
    } else {
      setState(() => _isLoadingMore = true);
    }
    try {
      if (_view == _LibraryView.genres) {
        final itemTypes = widget.library.isMusicLibrary
            ? 'MusicAlbum'
            : _includeItemTypes;
        MediaLibraryFacets facets;
        try {
          facets = await _repository.libraryFacets(
            widget.server,
            widget.library.id,
            includeItemTypes: itemTypes,
            abortTrigger: abortTrigger,
          );
        } on Object catch (error) {
          if (!mounted || requestVersion != _requestVersion) return;
          if (error is MediaServerException && error.statusCode == 401) rethrow;
          // 直接恢复类型标签时，可能还没有可供提取类型的节目列表。
          if (_programItems.isEmpty) {
            final programs = await _repository.items(
              widget.server,
              widget.library.id,
              includeItemTypes: itemTypes,
              abortTrigger: abortTrigger,
            );
            if (!mounted || requestVersion != _requestVersion) return;
            _programItems = programs.items;
          }
          final genres =
              _programItems
                  .expand((item) => item.genres)
                  .where((genre) => genre.trim().isNotEmpty)
                  .toSet()
                  .toList()
                ..sort();
          if (genres.isEmpty) rethrow;
          facets = MediaLibraryFacets(genres: genres);
        }
        if (!mounted || requestVersion != _requestVersion) return;
        setState(() {
          _facets = facets;
          _facetsLoaded = true;
          _page = const MediaItemPage(items: [], total: 0);
          _error = null;
        });
        return;
      }
      final requestedPage = await _repository.items(
        widget.server,
        widget.library.id,
        includeItemTypes: _view == _LibraryView.folders
            ? 'Folder'
            : widget.library.isMusicLibrary
            ? 'MusicAlbum'
            : _includeItemTypes,
        recursive: _view != _LibraryView.folders,
        sortBy: _sortBy,
        descending: _descending,
        filters: _filters,
        genres: _genres.toList(growable: false),
        studios: _studios.toList(growable: false),
        year: _year,
        startIndex: startIndex,
        limit: preservePosition ? math.max(60, _page?.items.length ?? 0) : 60,
        abortTrigger: abortTrigger,
      );
      final folderItems = requestedPage.items
          .where(_isLibraryFolder)
          .toList(growable: false);
      final next = _view == _LibraryView.folders
          ? MediaItemPage(
              items: folderItems,
              total: folderItems.length == requestedPage.items.length
                  ? requestedPage.total
                  : folderItems.length,
            )
          : requestedPage;
      if (!mounted || requestVersion != _requestVersion) return;
      if (isWindowsDesktop) {
        widget.session?.reportLibraryAccess(widget.server, authorized: true);
      }
      setState(() {
        _page = reset
            ? next
            : MediaItemPage(
                items: [...?_page?.items, ...next.items],
                total: next.total,
              );
        _error = null;
        if (_view == _LibraryView.programs) {
          _programItems = _page?.items ?? const [];
        }
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      if (isWindowsDesktop && error is MediaServerException && error.statusCode == 401) {
        widget.session?.reportLibraryAccess(widget.server, authorized: false);
      }
      setState(() => _error = error);
    } finally {
      if (mounted && requestVersion == _requestVersion) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    final page = _page;
    if (page == null || page.items.length >= page.total || _isLoadingMore) {
      return;
    }
    await _load(reset: false);
  }

  Future<void> _reload() => _load(reset: true);

  Future<void> _showFilters() async {
    if (!_facetsLoaded) {
      final requestVersion = _requestVersion;
      try {
        final facets = await _repository.libraryFacets(
          widget.server,
          widget.library.id,
          includeItemTypes: widget.library.isMusicLibrary
              ? 'MusicAlbum'
              : _includeItemTypes,
          abortTrigger: _requestAbort?.future,
        );
        if (!mounted || requestVersion != _requestVersion) return;
        _facets = facets;
      } on Object {
        if (!mounted || requestVersion != _requestVersion) return;
        _facets = const MediaLibraryFacets();
      }
      _facetsLoaded = true;
    }
    if (!mounted) return;
    Widget filterSheet(ScrollController? scrollController) =>
        _LibraryFilterSheet(
          type: _type,
          watchState: _watchState,
          facets: _facets,
          genres: _genres,
          studios: _studios,
          year: _year,
          scrollController: scrollController,
        );
    final selected = await cove_modal
        .showCoveAdaptiveSheet<_LibraryFilterSelection>(
          context,
          builder: (context) => filterSheet(null),
          snapBuilder: (context, controller) => filterSheet(controller),
        );
    if (selected == null ||
        (selected.type == _type &&
            selected.watchState == _watchState &&
            selected.genres.length == _genres.length &&
            selected.genres.containsAll(_genres) &&
            selected.studios.length == _studios.length &&
            selected.studios.containsAll(_studios) &&
            selected.year == _year)) {
      return;
    }
    setState(() {
      final typeChanged = selected.type != _type;
      _type = selected.type;
      _watchState = selected.watchState;
      // Facets are scoped to the media type advertised to the server. Keep a
      // movie-only genre, studio, or year from silently filtering series.
      _genres = typeChanged ? const {} : selected.genres;
      _studios = typeChanged ? const {} : selected.studios;
      _year = typeChanged ? null : selected.year;
      if (typeChanged) {
        _facets = const MediaLibraryFacets();
        _facetsLoaded = false;
      }
    });
    unawaited(_saveDisplayPreferences());
    await _load(reset: true);
  }

  void _open(MediaItem item, {bool autoplay = false}) {
    if (_isLibraryFolder(item)) {
      Widget builder(BuildContext _) => LibraryPage(
        server: widget.server,
        library: item,
        preferences: widget.preferences,
        session: widget.session,
      );
      final route =
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino
          ? cupertino.CupertinoPageRoute<void>(builder: builder)
          : MaterialPageRoute<void>(builder: builder);
      Navigator.of(context).push(route);
      return;
    }
    Navigator.of(context).pushNamed(
      AppRoutes.detail,
      arguments: ServerMediaItemArguments(
        server: widget.server,
        item: item,
        autoplay: autoplay,
      ),
    );
  }

  bool _isLibraryFolder(MediaItem item) => item.type == 'Folder';

  void _selectView(_LibraryView view) {
    if (_view == view) return;
    setState(() {
      _view = view;
      _page = null;
      _error = null;
      _genres = const {};
    });
    _lastOffset = 0;
    unawaited(_saveDisplayPreferences());
    _load(reset: true);
  }

  void _openGenre(String genre) {
    setState(() {
      _view = _LibraryView.programs;
      _genres = {genre};
      _page = null;
    });
    unawaited(_saveDisplayPreferences());
    _load(reset: true);
  }

  Future<void> _toggleFavorite(MediaItem item) async {
    final favorite = !item.isFavorite;
    try {
      await _repository.setFavorite(widget.server, item.id, favorite);
      if (!mounted) return;
      showCoveFeedback(context, context.l10n.text(favorite ? '已收藏' : '已取消收藏'));
      await _load(reset: true);
    } on MediaServerException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _togglePlayed(MediaItem item) async {
    final played = !item.isPlayed;
    try {
      await _repository.setPlayed(widget.server, item.id, played);
      final prefs = widget.preferences;
      final media = weTrakrMedia(item);
      if (prefs != null && media != null && !prefs.privatePlayback) {
        unawaited(prefs.wetrakr.history([media], played, incognito: prefs.privatePlayback));
      }
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(played ? '已标记为已看' : '已标记为未看'),
      );
      await _load(reset: true);
    } on MediaServerException catch (error) {
      if (!mounted) return;
      showCoveFeedback(
        context,
        context.l10n.text(error.message),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Widget _withContextMenu(MediaItem item, Widget child) =>
      CoveWindowsContextFlyout(
        items: [
          if (item.isPlayable)
            CoveWindowsMenuItem(
              label: context.l10n.text('播放'),
              icon: Icons.play_arrow_rounded,
              onPressed: () => _open(item, autoplay: true),
            ),
          CoveWindowsMenuItem(
            label: context.l10n.text(item.isPlayed ? '标记为未看' : '标记为已看'),
            icon: item.isPlayed
                ? Icons.visibility_off_outlined
                : Icons.check_circle_outline_rounded,
            onPressed: () => unawaited(_togglePlayed(item)),
          ),
          CoveWindowsMenuItem(
            label: context.l10n.text(item.isFavorite ? '取消收藏' : '收藏'),
            icon: item.isFavorite
                ? Icons.favorite_border_rounded
                : Icons.favorite_rounded,
            onPressed: () => unawaited(_toggleFavorite(item)),
          ),
        ],
        child: child,
      );

  int get _activeFilterCount =>
      (_type == _LibraryType.all ? 0 : 1) +
      (_watchState == _LibraryWatchState.all ? 0 : 1) +
      _genres.length +
      _studios.length +
      (_year == null ? 0 : 1);

  int get _activeOptionCount =>
      _activeFilterCount + (_sort == _LibrarySort.name && !_reverseSort ? 0 : 1);

  List<String> _filterLabels(BuildContext context) => [
    if (_type != _LibraryType.all)
      context.l10n.text(switch (_type) {
        _LibraryType.all => '全部类型',
        _LibraryType.movies => '电影',
        _LibraryType.series => '剧集',
      }),
    if (_watchState != _LibraryWatchState.all)
      _watchStateLabel(context, _watchState),
    for (final genre in _genres) '${context.l10n.text('类型')} $genre',
    for (final studio in _studios) '${context.l10n.text('工作室')} $studio',
    if (_year != null) '${context.l10n.text('年份')} $_year',
    if (_sort != _LibrarySort.name || _reverseSort)
      '${context.l10n.text('排序')} ${_sortLabel(context, _sort)}${_reverseSort ? (_descending ? ' ↓' : ' ↑') : ''}',
  ];

  Future<void> _clearOptions() async {
    if (_activeOptionCount == 0) return;
    setState(() {
      _type = _LibraryType.all;
      _watchState = _LibraryWatchState.all;
      _sort = _LibrarySort.name;
      _reverseSort = false;
      _genres = const {};
      _studios = const {};
      _year = null;
      _facets = const MediaLibraryFacets();
      _facetsLoaded = false;
    });
    unawaited(_saveDisplayPreferences());
    await _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final serverChanged =
        oldWidget.server.id != widget.server.id ||
        oldWidget.server.url != widget.server.url ||
        oldWidget.server.userId != widget.server.userId ||
        oldWidget.server.token != widget.server.token;
    final libraryChanged =
        oldWidget.library.id != widget.library.id ||
        oldWidget.library.type != widget.library.type;
    if (!serverChanged && !libraryChanged) return;
    if (_savePositionTimer?.isActive == true) {
      _savePositionTimer?.cancel();
      unawaited(_saveDisplayPreferences(saveOffset: true, previous: oldWidget));
    }
    _lastOffset = 0;
    _page = null;
    _error = null;
    _requestVersion += 1;
    _cancelActiveRequest();
    _displayPreferencesVersion += 1;
    _type = _LibraryType.all;
    _watchState = _LibraryWatchState.all;
    _sort = _LibrarySort.name;
    _reverseSort = false;
    _layout = _LibraryLayout.grid;
    _cardOrientation = _LibraryCardOrientation.portrait;
    _facets = const MediaLibraryFacets();
    _facetsLoaded = false;
    _view = _LibraryView.programs;
    _programItems = const [];
    _genres = const {};
    _studios = const {};
    _year = null;
    unawaited(_initialize());
  }

  @override
  void dispose() {
    unawaited(_changes.cancel());
    if (_savePositionTimer?.isActive == true) {
      _savePositionTimer?.cancel();
      unawaited(_saveDisplayPreferences(saveOffset: true));
    }
    _requestVersion += 1;
    _cancelActiveRequest();
    if (_ownsRepository) _repository.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _update(VoidCallback change)=>setState(change);
  @override
  Widget build(BuildContext context)=>_libraryBody(context);
}
extension _LibraryBody on _LibraryPageState {
  Widget _libraryBody(BuildContext context) {
    final interfaceStyle = CoveDesignSystemScope.of(context);
    final isCupertino = interfaceStyle == CoveInterfaceStyle.cupertino;
    final fluentWindows =
        isWindowsDesktop && interfaceStyle == CoveInterfaceStyle.fluent;
    final horizontalPadding = isCupertino
        ? 12.0
        : fluentWindows && MediaQuery.widthOf(context) >= 1100
        ? CoveWindowsFluentTokens.pageGutter
        : 20.0;
    final usesPlatformPage =
        interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino;
    final actions = [
      if (fluentWindows || _error != null)
        CoveIconButton(
          onPressed: () => _reload(),
          icon: const Icon(Icons.refresh_rounded),
          tooltip: context.l10n.text('刷新媒体库'),
        ),
      CoveIconButton(
        onPressed: _showSort,
        icon: const Icon(Icons.sort_rounded),
        tooltip: context.l10n.format('排序：{sort}', {
          'sort': _sortLabel(context, _sort),
        }),
      ),
      CoveIconButton(
        onPressed: _showFilters,
        icon: Badge(
          isLabelVisible: _activeFilterCount > 0,
          label: Text('$_activeFilterCount'),
          child: const Icon(Icons.tune_rounded),
        ),
        tooltip: _activeFilterCount == 0
            ? context.l10n.text('筛选')
            : context.l10n.format('筛选，已选 {count} 项', {
                'count': _activeFilterCount,
              }),
      ),
      CoveIconButton(
        onPressed: _toggleLayout,
        icon: Icon(
          _layout == _LibraryLayout.grid
              ? Icons.view_list_rounded
              : Icons.grid_view_rounded,
        ),
        tooltip: context.l10n.text(
          _layout == _LibraryLayout.grid ? '切换为列表' : '切换为网格',
        ),
      ),
      CoveIconButton(
        onPressed: _openSearch,
        icon: const Icon(Icons.search),
        tooltip: context.l10n.text('搜索'),
      ),
    ];
    final content = FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: Builder(
        builder: (context) {
          final page = _page;
          final items = page?.items ?? const <MediaItem>[];
          final contentSlivers = <Widget>[
              if (!usesPlatformPage)
                SliverAppBar.medium(
                  title: Text(widget.library.name),
                  actions: [...actions, const SizedBox(width: 8)],
                ),
              if (isCupertino) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      CoveCupertinoTokens.pageHorizontalInset,
                      6,
                      CoveCupertinoTokens.pageHorizontalInset,
                      12,
                    ),
                    child: _cupertinoViewTabs(context),
                  ),
                ),
              ],
              if (isCupertino && page != null && _error != null && !_isLoading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: CoveCupertinoTokens.pageHorizontalInset,
                    ),
                    child: CoveCupertinoStatus(
                      message: _cupertinoLoadFailureMessage(),
                      onRetry: _reload,
                    ),
                  ),
                ),
              if (fluentWindows)
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _WindowsLibraryStickyHeaderDelegate(
                    hasActiveChips: _activeOptionCount > 0,
                    builder: (context) => _WindowsLibraryStickyToolbar(
                      title: widget.library.name,
                      view: _view,
                      onSelectView: _selectView,
                      total: page?.total,
                      isMusicLibrary: widget.library.isMusicLibrary,
                      type: _type,
                      onSelectType: (value) {
                        if (_type == value) return;
                        _update(() {
                          _type = value;
                          _genres = const {};
                          _studios = const {};
                          _year = null;
                          _facets = const MediaLibraryFacets();
                          _facetsLoaded = false;
                        });
                        unawaited(_saveDisplayPreferences());
                        unawaited(_load(reset: true));
                      },
                      watchState: _watchState,
                      onSelectWatchState: (value) {
                        if (_watchState == value) return;
                        _update(() => _watchState = value);
                        unawaited(_saveDisplayPreferences());
                        unawaited(_load(reset: true));
                      },
                      sort: _sort,
                      onSelectSort: (value) => unawaited(_selectSort(value)),
                      activeFilterCount: _activeFilterCount,
                      activeLabels: _filterLabels(context),
                      onOpenFilters: _showFilters,
                      onClearOptions: _clearOptions,
                      layout: _layout,
                      onToggleLayout: _toggleLayout,
                      onOpenSearch: _openSearch,
                      onRefresh: _reload,
                      horizontalPadding: horizontalPadding,
                    ),
                  ),
                ),
              if (!fluentWindows && _activeOptionCount > 0)
                SliverToBoxAdapter(
                  child: isCupertino
                      ? _refinedCupertinoFilterSummary(
                          context,
                          _filterLabels(context),
                        )
                      : _LibraryFilterSummary(
                          labels: _filterLabels(context),
                          onClear: _clearOptions,
                        ),
                ),
              if (isCupertino)
                _refinedCupertinoBodySliver(context, page, items)
              else if (_view == _LibraryView.genres &&
                  page != null &&
                  _facets.genres.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: Icons.category_outlined,
                    message: context.l10n.text('这个媒体库没有类型信息'),
                  ),
                )
              else if (_view == _LibraryView.genres && page != null)
                _cupertinoGenresSliver(context)
              else if (page == null && _isLoading)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: Icons.video_library_outlined,
                    message: context.l10n.text('正在加载媒体库'),
                    loading: true,
                  ),
                )
              else if ((fluentWindows, _error) case (true, MediaServerException(statusCode: 401)))
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 30),
                        const SizedBox(height: 12),
                        Text(context.l10n.text('登录已过期，请重新登录')),
                        const SizedBox(height: 16),
                        CoveButton(
                          onPressed: () => WindowsLoginRequested(widget.server).dispatch(context),
                          child: Text(context.l10n.text('重新登录')),
                        ),
                      ],
                    ),
                  ),
                )
              else if (page == null && _error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: Icons.cloud_off_outlined,
                    message: switch (_error) {
                      MediaServerException(:final message) => context.l10n.text(message),
                      FormatException() => context.l10n.text('服务器返回的数据格式异常'),
                      _ => context.l10n.text('无法加载媒体库'),
                    },
                    onRetry: _reload,
                  ),
                )
              else if (items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MediaContentState(
                    icon: _view == _LibraryView.folders
                        ? Icons.folder_open_outlined
                        : _activeFilterCount > 0
                        ? Icons.filter_alt_off_outlined
                        : Icons.video_library_outlined,
                    message: context.l10n.text(
                      _view == _LibraryView.folders
                          ? '这个媒体库没有文件夹'
                          : _activeFilterCount > 0
                          ? '没有符合筛选条件的内容'
                          : '这个媒体库还没有内容',
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    fluentWindows ? 4 : 8,
                    horizontalPadding,
                    32 + CoveFloatingNavigationInsets.bottomOf(context),
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final layout = AppDisplayLayoutScope.of(context);
                      if (_layout == _LibraryLayout.list) {
                        final itemCount =
                            items.length + (_isLoadingMore ? 1 : 0);
                        return SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            if (index == items.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            return Padding(
                              padding: EdgeInsets.only(
                                bottom: index == items.length - 1 ? 0 : 8,
                              ),
                              child: _withContextMenu(
                                items[index],
                                MediaListTile(
                                  server: widget.server,
                                  item: items[index],
                                  showProgress: items[index].hasResume,
                                  onTap: () => _open(items[index]),
                                ),
                              ),
                            );
                          }, childCount: itemCount),
                        );
                      }
                      final columns = layout.gridColumnsFor(
                        constraints.crossAxisExtent,
                      );
                      final itemWidth =
                          (constraints.crossAxisExtent -
                              (columns - 1) * layout.gridCrossAxisSpacing) /
                          columns;
                      return SliverGrid.builder(
                        itemCount: items.length + (_isLoadingMore ? 1 : 0),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisSpacing: layout.gridMainAxisSpacing,
                          crossAxisSpacing: layout.gridCrossAxisSpacing,
                          childAspectRatio: mediaPosterCardAspectRatioForWidth(
                            context,
                            itemWidth,
                          ),
                        ),
                        itemBuilder: (context, index) {
                          if (index == items.length) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return _withContextMenu(
                            items[index],
                            MediaPosterCard(
                              server: widget.server,
                              item: items[index],
                              showProgress: items[index].hasResume,
                              showFocus:
                                  isWindowsDesktop ||
                                  DeviceLayout.isWideLayout(context),
                              onTap: () => _open(items[index]),
                              onQuickPlay: items[index].isPlayable
                                  ? () => _open(items[index], autoplay: true)
                                  : null,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
          ];
          if (isCupertino) {
            return prism.RefreshScrollView(
              controller: _scrollController,
              padding: EdgeInsets.zero,
              scrollCacheExtent: CovePosterImage.railCacheExtent,
              onRefresh: _reload,
              headerSlivers: [_refinedCupertinoHeaderSliver(context)],
              sliver: SliverMainAxisGroup(slivers: contentSlivers),
            );
          }
          final scrollView = CustomScrollView(
            controller: _scrollController,
            physics: fluentWindows ? const ClampingScrollPhysics() : const AlwaysScrollableScrollPhysics(),
            slivers: contentSlivers,
          );
          if (fluentWindows) {
            return ColoredBox(
              color: CoveWindowsFluentTokens.pageBackground(
                Theme.of(context).brightness,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
                  ),
                  child: SizedBox.expand(child: scrollView),
                ),
              ),
            );
          }
          return RefreshIndicator.adaptive(
            onRefresh: _reload,
            triggerMode: RefreshIndicatorTriggerMode.anywhere,
            child: scrollView,
          );
        },
      ),
    );
    if (!usesPlatformPage) return Scaffold(body: content);
    if (isCupertino) {
      return _cupertinoPage(content);
    }
    if (fluentWindows) {
      return CoveWindowsFluentTheme(
        child: Builder(
          builder: (context) => Material(
            color: CoveWindowsFluentTokens.pageBackground(
              Theme.of(context).brightness,
            ),
            child: Padding(padding:const EdgeInsets.fromLTRB(70,64,0,0),child:content),
          ),
        ),
      );
    }
    return CovePageScaffold(
      title: widget.library.name,
      actions: actions,
      body: content,
    );
  }
}
