import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/app_preferences.dart';

import '../library/media_item.dart';
import '../library/media_server_repository.dart';
import '../servers/server.dart';
import '../servers/media_events.dart';
import '../servers/session_controller.dart';
import 'server_library_summary_controller.dart';
import 'cupertino_home_content_controller.dart';

enum CupertinoMediaSection { resume, featured, latest, libraries }

/// 首页与媒体库共同消费当前来源的请求，切换来源立即隔离旧结果。
class CupertinoLibraryController extends ChangeNotifier {
  CupertinoLibraryController(
    this.session, {
    this.preferences,
    this.loadHome = true,
  }) {
    _resumeSource = preferences?.resumeIdentity;
    preferences?.addListener(_syncResumeSource);
    session.addListener(_syncServer);
    _changes = MediaChange.events.listen((change) {
      if (!change.matches(server)) return;
      homeCache.clear();
      if (!_defaultHome) return;
      if (change.libraryChanged) {
        unawaited(refresh());
      } else {
        unawaited(load(CupertinoMediaSection.resume));
      }
    });
    _syncServer();
  }
  final SessionController session;
  final bool loadHome;
  final homeCache = HomeSnapshotCache();
  bool _defaultHome = false;

  bool get _needsDefaultHome =>
      loadHome &&
      preferences?.cupertinoHomePageSelection?.type !=
          CupertinoHomePageSelectionType.custom &&
      preferences?.cupertinoSourceHomePages.containsKey(server?.id) != true;

  List<MediaItem>? initialItems(
    Server target,
    CupertinoHomeDataSourceConfiguration source,
  ) {
    if (target.id != server?.id ||
        target.url != server?.url ||
        target.token != server?.token ||
        target.userId != server?.userId ||
        target.deviceId != server?.deviceId) {
      return null;
    }
    if (source.filterId != null) {
      return libraryPages[source.filterId]?.data?.items;
    }
    final section = switch (source.serverSource) {
      CupertinoHomeComponentSource.featured => CupertinoMediaSection.featured,
      CupertinoHomeComponentSource.libraries => CupertinoMediaSection.libraries,
      CupertinoHomeComponentSource.resume => CupertinoMediaSection.resume,
      CupertinoHomeComponentSource.latest => CupertinoMediaSection.latest,
      _ => null,
    };
    return sections[section]?.data;
  }

  late final StreamSubscription<MediaChange> _changes;
  final AppPreferences? preferences;
  (String, int?)? _resumeSource;
  late final repository = MediaServerRepository(
    activityPreferences: preferences,
    homeRequests: HomeRequestQueue.forSession(session),
  );

  void _syncResumeSource() {
    final previous = server;
    final wasDefault = _defaultHome;
    final resumeChanged = _resumeSource != preferences?.resumeIdentity;
    _resumeSource = preferences?.resumeIdentity;
    if (resumeChanged) sections.remove(CupertinoMediaSection.resume);
    _syncServer();
    if (resumeChanged &&
        wasDefault &&
        _defaultHome &&
        previous?.id == server?.id) {
      unawaited(load(CupertinoMediaSection.resume));
    }
  }

  Future<MediaItem>? heroMetadata(Server server, MediaItem item) =>
      repository.heroMetadata(server, item);

  final sections = <CupertinoMediaSection, AsyncSnapshot<List<MediaItem>>>{};
  final refreshErrors = <CupertinoMediaSection, Object>{};
  final libraryPages = <String, AsyncSnapshot<MediaItemPage>>{};
  final libraryRefreshErrors = <String, Object>{};
  final _structureSignal = ChangeNotifier();
  final _summarySignal = ChangeNotifier();
  final _sectionSignals = <CupertinoMediaSection, ChangeNotifier>{};
  final _librarySignals = <String, ChangeNotifier>{};
  ServerLibrarySummaryController? summary;
  Server? server;
  Completer<void>? _abort;
  bool? _sessionLoading;
  bool _disposed = false;

  List<Server> get sources => session.servers;
  Listenable get structureListenable => _structureSignal;
  Listenable get summaryListenable => _summarySignal;

  Listenable sectionListenable(CupertinoMediaSection section) =>
      _sectionSignals.putIfAbsent(section, ChangeNotifier.new);

  Listenable libraryListenable(String libraryId) =>
      _librarySignals.putIfAbsent(libraryId, ChangeNotifier.new);

  void _syncServer() {
    final available = sources;
    final loadingChanged = _sessionLoading != session.isLoading;
    _sessionLoading = session.isLoading;
    final selected = preferences?.cupertinoHomePageSelection;
    final selectedId = selected?.type == CupertinoHomePageSelectionType.server
        ? selected?.id
        : null;
    final next =
        available.where((s) => s.id == selectedId).firstOrNull ??
        available.where((s) => s.id == server?.id).firstOrNull ??
        available.where((s) => s.id == session.activeServer?.id).firstOrNull ??
        available.firstOrNull;
    final previous = server;
    server = next;
    if (previous?.id != next?.id ||
        previous?.url != next?.url ||
        previous?.userId != next?.userId ||
        previous?.deviceId != next?.deviceId ||
        previous?.token != next?.token) {
      unawaited(refresh(clear: true));
    } else if (_defaultHome != _needsDefaultHome) {
      _defaultHome = _needsDefaultHome;
      if (_defaultHome) {
        unawaited(refresh());
      } else {
        _abort?.complete();
        _abort = null;
      }
      _notifyStructure();
    } else if (loadingChanged) {
      _notifyStructure();
    }
  }

  void select(Server value) {
    final current = sources.where((entry) => entry.id == value.id).firstOrNull;
    if (current == null || current.id == server?.id) return;
    server = current;
    unawaited(refresh(clear: true));
  }

  Future<void> refresh({bool clear = false}) async {
    _abort?.complete();
    final abort = Completer<void>();
    _abort = abort;
    _defaultHome = _needsDefaultHome;
    if (clear) {
      homeCache.clear();
      summary?.dispose();
      summary = null;
      sections.clear();
      libraryPages.clear();
      libraryRefreshErrors.clear();
    }
    refreshErrors.clear();
    if (clear) {
      _notifyStructure();
    } else {
      notifyListeners();
    }
    if (server == null || !loadHome) return;
    if (!_defaultHome &&
        (preferences?.showServerStatistics != true ||
            preferences?.cupertinoHomePageSelection?.type ==
                CupertinoHomePageSelectionType.custom)) {
      return;
    }
    if (summary == null) {
      final source = server!;
      summary = ServerLibrarySummaryController(
        source,
        () => repository.librarySummary(source),
        abortableFetch: (abortTrigger) =>
            repository.librarySummary(source, abortTrigger: abortTrigger),
      )..addListener(_onSummaryChanged);
      unawaited(summary!.load());
    } else {
      unawaited(summary!.refresh());
    }
    if (!_defaultHome) return;
    await Future.wait([
      load(CupertinoMediaSection.featured),
      load(CupertinoMediaSection.resume),
      load(CupertinoMediaSection.libraries),
      load(CupertinoMediaSection.latest),
    ]);
  }

  Future<void> load(CupertinoMediaSection section) async {
    final source = server;
    if (source == null || _disposed || !_defaultHome) return;
    final abort = _abort;
    final previous = sections[section]?.data;
    refreshErrors.remove(section);
    final pending = previous == null
        ? AsyncSnapshot<List<MediaItem>>.waiting()
        : AsyncSnapshot.withData(ConnectionState.waiting, previous);
    sections[section] = pending;
    if (previous == null) _notifySection(section);
    try {
      final items = await switch (section) {
        CupertinoMediaSection.resume => repository.resumeItems(
          source,
          abortTrigger: abort?.future,
        ),
        CupertinoMediaSection.featured => repository.recommendedItems(
          source,
          abortTrigger: abort?.future,
        ),
        CupertinoMediaSection.latest => repository.latestItems(
          source,
          abortTrigger: abort?.future,
        ),
        CupertinoMediaSection.libraries => repository.libraries(
          source,
          abortTrigger: abort?.future,
        ),
      };
      if (_disposed ||
          abort != _abort ||
          !identical(sections[section], pending)) {
        return;
      }
      sections[section] = AsyncSnapshot.withData(ConnectionState.done, items);
      _notifySection(section);
      if (section == CupertinoMediaSection.libraries) {
        session.reportLibraryAccess(source, authorized: true);
        await Future.wait(items.map(_loadLibrary));
      }
      return;
    } catch (error, stack) {
      if (_disposed ||
          abort != _abort ||
          !identical(sections[section], pending)) {
        return;
      }
      if (section == CupertinoMediaSection.libraries &&
          error is MediaServerException &&
          error.statusCode == 401) {
        session.reportLibraryAccess(source, authorized: false);
      }
      if (previous != null) {
        sections[section] = AsyncSnapshot.withData(
          ConnectionState.done,
          previous,
        );
        refreshErrors[section] = error;
      } else {
        sections[section] = AsyncSnapshot.withError(
          ConnectionState.done,
          error,
          stack,
        );
      }
    }
    _notifySection(section);
  }

  Future<void> _loadLibrary(MediaItem library) async {
    final source = server;
    if (source == null || _disposed || !_defaultHome) return;
    final abort = _abort;
    final previous = libraryPages[library.id]?.data;
    libraryRefreshErrors.remove(library.id);
    final pending = previous == null
        ? AsyncSnapshot<MediaItemPage>.waiting()
        : AsyncSnapshot.withData(ConnectionState.waiting, previous);
    libraryPages[library.id] = pending;
    if (previous == null) _notifyLibrary(library.id);
    try {
      final page = library.isLiveTvLibrary
          ? await repository.liveChannels(
              source,
              limit: 12,
              abortTrigger: abort?.future,
            )
          : await repository.items(
              source,
              library.id,
              includeItemTypes: switch (library.collectionType) {
                'movies' => 'Movie',
                'tvshows' => 'Series',
                'music' => 'MusicAlbum',
                _ => 'Movie,Series',
              },
              sortBy: 'DateCreated',
              descending: true,
              limit: 12,
              abortTrigger: abort?.future,
            );
      if (_disposed ||
          abort != _abort ||
          !identical(libraryPages[library.id], pending)) {
        return;
      }
      libraryPages[library.id] = AsyncSnapshot.withData(
        ConnectionState.done,
        page,
      );
    } catch (error, stack) {
      if (_disposed ||
          abort != _abort ||
          !identical(libraryPages[library.id], pending)) {
        return;
      }
      libraryPages[library.id] = previous == null
          ? AsyncSnapshot.withError(ConnectionState.done, error, stack)
          : AsyncSnapshot.withData(ConnectionState.done, previous);
      if (previous != null) libraryRefreshErrors[library.id] = error;
    }
    _notifyLibrary(library.id);
  }

  Future<void> reloadLibrary(MediaItem library) => _loadLibrary(library);

  void _onSummaryChanged() {
    if (_disposed) return;
    _summarySignal.notifyListeners();
    notifyListeners();
  }

  void _notifyStructure() {
    if (_disposed) return;
    _structureSignal.notifyListeners();
    notifyListeners();
  }

  void _notifySection(CupertinoMediaSection section) {
    if (_disposed) return;
    (_sectionSignals[section] ??= ChangeNotifier()).notifyListeners();
    notifyListeners();
  }

  void _notifyLibrary(String libraryId) {
    if (_disposed) return;
    (_librarySignals[libraryId] ??= ChangeNotifier()).notifyListeners();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_syncServer);
    preferences?.removeListener(_syncResumeSource);
    unawaited(_changes.cancel());
    _abort?.complete();
    summary?.dispose();
    repository.dispose();
    _structureSignal.dispose();
    _summarySignal.dispose();
    for (final signal in _sectionSignals.values) {
      signal.dispose();
    }
    for (final signal in _librarySignals.values) {
      signal.dispose();
    }
    super.dispose();
  }
}
