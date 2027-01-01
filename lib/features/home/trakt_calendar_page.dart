import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/router.dart';
import '../../core/trakt/trakt_service.dart';
import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';
import 'bangumi_calendar_client.dart';
import 'cupertino_home_components.dart';
import 'tvmaze_calendar_client.dart';

part 'trakt_calendar_view.dart';

class CalendarServerShows {
  const CalendarServerShows({required this.shows, required this.failedSources});

  final List<TraktTrackedShow> shows;
  final int failedSources;
}

class TraktCalendarPage extends StatelessWidget {
  const TraktCalendarPage({
    super.key,
    required this.trakt,
    required this.preferences,
  });

  final TraktService trakt;
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '追更',
    role: CoveCupertinoPageRole.standard,
    children: [TraktCalendarView(trakt: trakt, preferences: preferences)],
  );
}

class TraktCalendarView extends StatefulWidget {
  const TraktCalendarView({
    super.key,
    required this.trakt,
    required this.preferences,
    this.serverShows,
    this.playLibraryEpisode,
  });

  final TraktService trakt;
  final AppPreferences preferences;
  final Future<CalendarServerShows> Function(bool forceRefresh)? serverShows;
  final Future<void> Function(TraktEpisode episode, bool Function() isCurrent)?
  playLibraryEpisode;

  @override
  State<TraktCalendarView> createState() => TraktCalendarViewState();
}

class TraktCalendarViewState extends State<TraktCalendarView> {
  late DateTime _selectedDate;
  Future<List<TraktCalendarEntry>>? _request;
  Future<List<TraktCalendarEntry>>? _localizedRequest;
  Future<Map<int, List<BangumiScheduleItem>>>? _bangumiRequest;
  final _bangumiClient = BangumiCalendarClient();
  late final TmdbClient _tmdb;
  late final TvmazeCalendarClient _tvmaze;
  final Map<String, Future<List<TmdbCalendarEpisode>>> _tmdbCalendarCache = {};
  final Map<int, Future<List<TvmazeCalendarEpisode>>> _tvmazeCalendarCache = {};
  final Map<int, Future<List<TraktEpisode>>> _bangumiEpisodeCache = {};
  Set<int> _bangumiDatedSubjects = const {};
  var _language = 'zh-CN';
  bool _expanded = false;
  bool _storageReady = false;
  bool? _requestUsesAccount;
  late bool _lastHideWatched;
  late bool _lastBangumiEnabled;
  late String _lastPublicTraktUsername;
  late Set<CalendarServerSource> _lastServerSources;
  TraktService? _listenedCalendarService;
  late String _lastTmdbToken;
  Object? _storageError;
  Object? _calendarLoadError;
  int _tmdbFailures = 0;
  int _tvmazeFailures = 0;
  int _bangumiFailures = 0;
  int _serverSourceFailures = 0;
  bool _traktListUnavailable = false;
  bool _watchedProgressUnavailable = false;
  bool _enrichingCalendar = false;
  int _calendarGeneration = 0;
  TraktEpisode? _openingLibraryEpisode;

  Future<void> _openLibraryEpisode(TraktEpisode episode) async {
    final play = widget.playLibraryEpisode;
    if (play == null || _openingLibraryEpisode != null) return;
    final date = _selectedDate;
    setState(() => _openingLibraryEpisode = episode);
    try {
      await play(episode, () => mounted && _selectedDate == date);
    } finally {
      if (mounted) setState(() => _openingLibraryEpisode = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = _dateOnly(DateTime.now());
    _lastHideWatched = widget.preferences.calendarHideWatched;
    _lastBangumiEnabled = widget.preferences.calendarBangumiEnabled;
    _lastPublicTraktUsername = widget.preferences.calendarPublicTraktUsername;
    _lastServerSources = widget.preferences.calendarServerSources;
    _lastTmdbToken = widget.preferences.tmdbReadAccessToken;
    if (_lastBangumiEnabled) _reloadBangumi();
    _tmdb = TmdbClient(
      token: widget.preferences.tmdbReadAccessToken,
      preferences: widget.preferences,
    );
    _tvmaze = TvmazeCalendarClient();
    _updateCalendarServiceListener();
    widget.preferences.addListener(_onCalendarPreferencesChanged);
    _initialize();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = context.l10n.isEnglish ? 'en-US' : 'zh-CN';
    if (_language == language) return;
    _language = language;
    final request = _request;
    if (request != null) {
      _localizedRequest = _localize(
        request,
        date: _selectedDate,
        language: language,
      );
    }
  }

  Future<void> _initialize() async {
    try {
      await widget.preferences.calendarSyncService?.load();
      if (!mounted) return;
      setState(() {
        _storageReady = true;
        _storageError = null;
        _reload();
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _storageError = error);
    }
  }

  void _onTraktChanged() {
    if (!mounted) return;
    if (_storageReady &&
        _requestUsesAccount !=
            (widget.preferences.calendarSyncService?.connected ?? false)) {
      setState(_reload);
    } else {
      setState(() {});
    }
  }

  void _updateCalendarServiceListener() {
    final service = widget.preferences.calendarSyncService;
    if (identical(_listenedCalendarService, service)) return;
    _listenedCalendarService?.removeListener(_onTraktChanged);
    _listenedCalendarService = service;
    service?.addListener(_onTraktChanged);
  }

  bool _dateInRange(DateTime date) {
    final today = _dateOnly(DateTime.now());
    return !date.isBefore(
          today.subtract(Duration(days: widget.preferences.calendarPastDays)),
        ) &&
        !date.isAfter(
          today.add(Duration(days: widget.preferences.calendarFutureDays)),
        );
  }

  void _onCalendarPreferencesChanged() {
    if (!mounted) return;
    if (_lastTmdbToken != widget.preferences.tmdbReadAccessToken) {
      _lastTmdbToken = widget.preferences.tmdbReadAccessToken;
      _tmdbCalendarCache.clear();
      setState(_reload);
      return;
    }
    if (_lastBangumiEnabled != widget.preferences.calendarBangumiEnabled) {
      _lastBangumiEnabled = widget.preferences.calendarBangumiEnabled;
      if (_lastBangumiEnabled) _reloadBangumi();
      setState(_reload);
      return;
    }
    final nextService = widget.preferences.calendarSyncService;
    if (!identical(_listenedCalendarService, nextService)) {
      _updateCalendarServiceListener();
      setState(_reload);
      return;
    }
    if (_lastPublicTraktUsername !=
        widget.preferences.calendarPublicTraktUsername) {
      _lastPublicTraktUsername = widget.preferences.calendarPublicTraktUsername;
      setState(_reload);
      return;
    }
    if (!setEquals(
      _lastServerSources,
      widget.preferences.calendarServerSources,
    )) {
      _lastServerSources = widget.preferences.calendarServerSources;
      setState(() => _reload(forceRefresh: true));
      return;
    }
    if (_lastHideWatched != widget.preferences.calendarHideWatched) {
      _lastHideWatched = widget.preferences.calendarHideWatched;
      setState(_reload);
      return;
    }
    final today = _dateOnly(DateTime.now());
    final earliest = today.subtract(
      Duration(days: widget.preferences.calendarPastDays),
    );
    final latest = today.add(
      Duration(days: widget.preferences.calendarFutureDays),
    );
    if (_selectedDate.isBefore(earliest) || _selectedDate.isAfter(latest)) {
      _selectDate(_selectedDate.isBefore(earliest) ? earliest : latest);
    } else {
      setState(() {});
    }
  }

  void _reload({bool forceRefresh = false}) {
    if (forceRefresh) {
      _tmdbCalendarCache.clear();
      _tvmazeCalendarCache.clear();
      _bangumiEpisodeCache.clear();
    }
    final generation = ++_calendarGeneration;
    _tmdbFailures = 0;
    _tvmazeFailures = 0;
    _bangumiFailures = 0;
    _bangumiDatedSubjects = const {};
    _serverSourceFailures = 0;
    _traktListUnavailable = false;
    _calendarLoadError = null;
    _watchedProgressUnavailable = false;
    _enrichingCalendar = false;
    final calendarService = widget.preferences.calendarSyncService;
    final hasTraktSource =
        calendarService != null &&
        (calendarService.connected ||
            (identical(calendarService, widget.trakt) &&
                widget.preferences.calendarPublicTraktUsername.isNotEmpty));
    final hasServerSource =
        widget.serverShows != null &&
        widget.preferences.calendarServerSources.isNotEmpty;
    if (!_storageReady ||
        (!hasTraktSource &&
            !hasServerSource &&
            !widget.preferences.calendarBangumiEnabled)) {
      _requestUsesAccount = calendarService?.connected ?? false;
      _request = null;
      _localizedRequest = null;
      return;
    }
    _requestUsesAccount = calendarService?.connected ?? false;
    final start = _startOfWeek(_selectedDate);
    final request = hasTraktSource && calendarService.connected
        ? calendarService.calendarEntries(
            start.subtract(const Duration(days: 7)),
            mine: true,
            days: 21,
            forceRefresh: forceRefresh,
            watchedDate: widget.preferences.calendarHideWatched
                ? _selectedDate
                : null,
          )
        : Future<List<TraktCalendarEntry>>.value(const []);
    _request = request;
    _localizedRequest = _localize(
      request,
      date: _selectedDate,
      language: _language,
    );
    _enrichingCalendar = true;
    _mergeCalendar(
      request,
      start: start,
      forceRefresh: forceRefresh,
      generation: generation,
    ).then(
      (entries) {
        if (!mounted || generation != _calendarGeneration) return;
        setState(() {
          _enrichingCalendar = false;
          _request = Future.value(entries);
          _localizedRequest = _localize(
            _request!,
            date: _selectedDate,
            language: _language,
          );
        });
      },
      onError: (Object error) {
        if (!mounted || generation != _calendarGeneration) return;
        setState(() {
          _enrichingCalendar = false;
          _calendarLoadError = error;
        });
      },
    );
  }

  Future<List<TraktCalendarEntry>> _mergeCalendar(
    Future<List<TraktCalendarEntry>> request, {
    required DateTime start,
    required bool forceRefresh,
    required int generation,
  }) async {
    final entries = await request;
    if (!mounted || generation != _calendarGeneration) return entries;
    final end = start.add(const Duration(days: 6));
    final calendarService = widget.preferences.calendarSyncService;
    final sources = await _trackedShows(calendarService, forceRefresh);
    if (!mounted || generation != _calendarGeneration) return entries;
    final progress = <int, TraktShowProgress>{
      for (final entry in entries)
        if (entry.episode.showTraktId != null && entry.progress != null)
          entry.episode.showTraktId!: entry.progress!,
    };
    var progressFailed = false;
    if (calendarService != null && calendarService.connected) {
      try {
        progress.addAll(
          await calendarService.watchedProgress(forceRefresh: forceRefresh),
        );
      } on Object {
        progressFailed = true;
      }
    }
    if (!mounted || generation != _calendarGeneration) return entries;
    final supplements = <TraktCalendarEntry>[];
    final failures = await _supplementTrackedShows(
      tracked: sources.shows,
      calendarService: calendarService,
      progress: progress,
      progressFailed: progressFailed,
      entries: entries,
      supplements: supplements,
      start: start,
      end: end,
      generation: generation,
    );
    if (!mounted || generation != _calendarGeneration) return entries;
    final bangumi = await _supplementBangumi(start, supplements, generation);
    if (mounted && generation == _calendarGeneration) {
      setState(() {
        _tmdbFailures = failures.tmdb;
        _tvmazeFailures = failures.tvmaze;
        _bangumiFailures = bangumi.failures;
        _bangumiDatedSubjects = bangumi.datedSubjects;
        _traktListUnavailable = sources.traktUnavailable;
        _serverSourceFailures = sources.serverFailures;
        _watchedProgressUnavailable =
            progressFailed && widget.preferences.calendarHideWatched;
      });
    }
    return [...entries, ...supplements]..sort(
      (left, right) =>
          left.episode.firstAired.compareTo(right.episode.firstAired),
    );
  }

  Future<
    ({List<TraktTrackedShow> shows, bool traktUnavailable, int serverFailures})
  >
  _trackedShows(TraktService? calendarService, bool forceRefresh) async {
    final view = widget;
    final trackedByTmdb = <int, TraktTrackedShow>{};
    var traktUnavailable = false;
    var serverFailures = 0;
    if (calendarService != null &&
        (calendarService.connected ||
            (identical(calendarService, view.trakt) &&
                view.preferences.calendarPublicTraktUsername.isNotEmpty))) {
      try {
        final traktShows = calendarService.connected
            ? await calendarService.trackedShows(forceRefresh: forceRefresh)
            : await calendarService.publicTrackedShows(
                view.preferences.calendarPublicTraktUsername,
                forceRefresh: forceRefresh,
              );
        for (final show in traktShows) {
          trackedByTmdb[show.tmdbId] = show;
        }
      } on Object {
        traktUnavailable = true;
        if (view.serverShows == null ||
            view.preferences.calendarServerSources.isEmpty) {
          rethrow;
        }
      }
    }
    if (mounted &&
        view.serverShows != null &&
        view.preferences.calendarServerSources.isNotEmpty) {
      final local = await view.serverShows!(forceRefresh);
      serverFailures = local.failedSources;
      for (final show in local.shows) {
        final existing = trackedByTmdb[show.tmdbId];
        if (existing == null) {
          trackedByTmdb[show.tmdbId] = show;
        } else if (existing.tvdbId == null && show.tvdbId != null) {
          trackedByTmdb[show.tmdbId] = TraktTrackedShow(
            tmdbId: existing.tmdbId,
            traktId: existing.traktId,
            title: existing.title,
            year: existing.year,
            tvdbId: show.tvdbId,
          );
        }
      }
    }
    return (
      shows: trackedByTmdb.values.toList(growable: false),
      traktUnavailable: traktUnavailable,
      serverFailures: serverFailures,
    );
  }

  Future<({int tmdb, int tvmaze})> _supplementTrackedShows({
    required List<TraktTrackedShow> tracked,
    required TraktService? calendarService,
    required Map<int, TraktShowProgress> progress,
    required bool progressFailed,
    required List<TraktCalendarEntry> entries,
    required List<TraktCalendarEntry> supplements,
    required DateTime start,
    required DateTime end,
    required int generation,
  }) async {
    final existing = {
      for (final entry in entries)
        '${entry.episode.showId}:${entry.episode.season}:${entry.episode.number}',
    };
    void addEpisode(TraktEpisode episode) {
      final key = '${episode.showId}:${episode.season}:${episode.number}';
      if (!existing.add(key)) return;
      supplements.add(
        TraktCalendarEntry(
          progress: progress[episode.showTraktId],
          episode: episode,
        ),
      );
    }

    var tmdbFailed = 0;
    var tvmazeFailed = 0;
    var next = 0;
    Future<void> loadNext() async {
      while (next < tracked.length) {
        if (!mounted || generation != _calendarGeneration) return;
        final show = tracked[next++];
        if (calendarService?.connected == true &&
            widget.preferences.calendarHideWatched &&
            progressFailed &&
            (show.traktId == null || !progress.containsKey(show.traktId))) {
          continue;
        }
        var hasTmdbEpisodes = false;
        var tmdbError = false;
        if (_tmdb.isConfigured) {
          try {
            final cacheKey = '${show.tmdbId}:${start.toIso8601String()}';
            final episodes = await (_tmdbCalendarCache[cacheKey] ??= _tmdb
                .calendarEpisodesForShow(show.tmdbId, start, end));
            hasTmdbEpisodes = episodes.isNotEmpty;
            for (final item in episodes) {
              addEpisode(_tmdbEpisode(show, item));
            }
          } on Object {
            tmdbError = true;
          }
        }
        if (hasTmdbEpisodes || show.tvdbId == null) {
          if (tmdbError) tmdbFailed++;
          continue;
        }
        if (!mounted || generation != _calendarGeneration) return;
        try {
          final episodes = await (_tvmazeCalendarCache[show.tvdbId!] ??= _tvmaze
              .episodesForTvdb(show.tvdbId!));
          for (final item in episodes) {
            if (item.firstAired.isBefore(start) ||
                !item.firstAired.isBefore(end.add(const Duration(days: 1)))) {
              continue;
            }
            addEpisode(_tvmazeEpisode(show, item));
          }
        } on Object {
          tvmazeFailed++;
          if (tmdbError) tmdbFailed++;
        }
      }
    }

    await Future.wait(
      List.generate(tracked.length.clamp(0, 4), (_) => loadNext()),
    );
    return (tmdb: tmdbFailed, tvmaze: tvmazeFailed);
  }

  TraktEpisode _tmdbEpisode(TraktTrackedShow show, TmdbCalendarEpisode item) =>
      TraktEpisode(
        showId: show.tmdbId,
        showTraktId: show.traktId,
        showTitle: item.showTitle.isEmpty ? show.title : item.showTitle,
        showYear: show.year,
        overview: item.episode.overview ?? '',
        rating: item.episode.rating,
        title: item.episode.name,
        season: item.season,
        number: item.episode.number,
        firstAired: item.day,
        episodeType: '',
        source: 'TMDB',
        hasExactAirTime: false,
      );

  TraktEpisode _tvmazeEpisode(
    TraktTrackedShow show,
    TvmazeCalendarEpisode item,
  ) => TraktEpisode(
    showId: show.tmdbId,
    showTraktId: show.traktId,
    showTitle: show.title,
    showYear: show.year,
    overview: '',
    rating: null,
    title: item.title,
    season: item.season,
    number: item.number,
    firstAired: item.firstAired,
    episodeType: '',
    source: 'TVmaze',
    hasExactAirTime: item.hasExactAirTime,
  );

  Future<({int failures, Set<int> datedSubjects})> _supplementBangumi(
    DateTime start,
    List<TraktCalendarEntry> supplements,
    int generation,
  ) async {
    var bangumiFailed = 0;
    final datedSubjects = <int>{};
    final selectedDay = _selectedDate;
    if (widget.preferences.calendarBangumiEnabled &&
        _sameDay(start, _startOfWeek(DateTime.now()))) {
      try {
        final schedule = await _bangumiRequest!;
        final subjects = schedule[selectedDay.weekday] ?? const [];
        var subjectIndex = 0;
        Future<void> loadBangumi() async {
          while (subjectIndex < subjects.length) {
            if (!mounted || generation != _calendarGeneration) return;
            final subject = subjects[subjectIndex++];
            final request = _bangumiEpisodeCache[subject.id] ??= _bangumiClient
                .episodesFor(subject);
            try {
              final episodes = await request;
              for (final episode in episodes) {
                if (!_sameDay(episode.firstAired, selectedDay)) continue;
                datedSubjects.add(subject.id);
                supplements.add(TraktCalendarEntry(episode: episode));
              }
            } on Object {
              if (identical(_bangumiEpisodeCache[subject.id], request)) {
                _bangumiEpisodeCache.remove(subject.id);
              }
              bangumiFailed++;
            }
          }
        }

        await Future.wait(
          List.generate(subjects.length.clamp(0, 3), (_) => loadBangumi()),
        );
      } on Object {
        bangumiFailed++;
      }
    }
    return (failures: bangumiFailed, datedSubjects: datedSubjects);
  }

  Future<void> _openTraktAccount() async {
    await Navigator.of(context).pushNamed(
      widget.preferences.syncCalendarSource == 'ducklog'
          ? AppRoutes.ducklogAccount
          : AppRoutes.traktAccount,
    );
    if (mounted) setState(_reload);
  }

  Future<List<TraktCalendarEntry>> _localize(
    Future<List<TraktCalendarEntry>> request, {
    required DateTime date,
    required String language,
  }) async {
    final entries = await request;
    if (language.startsWith('en')) return entries;

    final targets = <int, _CalendarLocalizationTarget>{};
    for (final entry in entries) {
      final episode = entry.episode;
      if (episode.source != 'Trakt') continue;
      if (!_sameDay(episode.firstAired, date)) continue;
      final traktId = episode.showTraktId;
      if (traktId == null) continue;
      targets
          .putIfAbsent(
            traktId,
            () => _CalendarLocalizationTarget(tmdbId: episode.showId),
          )
          .seasons
          .add(episode.season);
    }

    final shows = targets.entries.toList(growable: false);
    final showValues = <int, TraktLocalizedText?>{};
    final seasonValues = <String, Map<int, TmdbLocalizedText>>{};
    var nextShow = 0;
    Future<void> localizeNext() async {
      while (nextShow < shows.length) {
        final show = shows[nextShow++];
        try {
          showValues[show.key] = await widget.preferences.calendarSyncService
              ?.localizedShow(show.key, language: 'zh', country: 'cn');
        } on Object {
          showValues[show.key] = null;
        }
        final tmdbId = show.value.tmdbId;
        if (!_tmdb.isConfigured || tmdbId == null) continue;
        for (final season in show.value.seasons) {
          try {
            seasonValues['$tmdbId:$season'] = await _tmdb.localizedSeason(
              tmdbId,
              season,
              language: language,
            );
          } on Object {
            seasonValues['$tmdbId:$season'] = const {};
          }
        }
      }
    }

    final workerCount = shows.length < 4 ? shows.length : 4;
    await Future.wait(List.generate(workerCount, (_) => localizeNext()));

    return entries
        .map((entry) {
          final episode = entry.episode;
          if (episode.source != 'Trakt' ||
              !_sameDay(episode.firstAired, date)) {
            return entry;
          }
          final tmdbId = episode.showId;
          final localizedEpisode = tmdbId == null
              ? null
              : seasonValues['$tmdbId:${episode.season}']?[episode.number];
          final localizedShow = episode.showTraktId == null
              ? null
              : showValues[episode.showTraktId];
          final localized = episode.copyWithLocalized(
            showTitle: _preferred(localizedShow?.title, episode.showTitle),
            title: _preferred(localizedEpisode?.title, '第 ${episode.number} 集'),
            overview: _preferred(
              localizedEpisode?.overview,
              localizedShow?.overview ?? '',
            ),
          );
          return TraktCalendarEntry(
            progress: entry.progress,
            episode: localized,
          );
        })
        .toList(growable: false);
  }

  String _preferred(String? localized, String fallback) {
    final value = localized?.trim();
    return value == null || value.isEmpty ? fallback : value;
  }

  Future<void> refresh() async {
    if (widget.preferences.calendarBangumiEnabled) _reloadBangumi();
    if (!_storageReady) {
      await _initialize();
      return;
    }
    setState(() => _reload(forceRefresh: true));
    try {
      await _request;
    } on Object {
      // 错误由当前页面的错误状态显示。
    }
  }

  void _selectDate(DateTime value) {
    final next = _dateOnly(value);
    if (!_dateInRange(next)) return;
    if (_sameDay(next, _selectedDate)) return;
    final sameWeek = _sameDay(_startOfWeek(next), _startOfWeek(_selectedDate));
    setState(() {
      _selectedDate = next;
      if (sameWeek &&
          _request != null &&
          !widget.preferences.calendarHideWatched &&
          !widget.preferences.calendarBangumiEnabled) {
        _localizedRequest = _localize(
          _request!,
          date: next,
          language: _language,
        );
      } else {
        _reload();
      }
    });
  }

  void _shiftPeriod(int direction) {
    _selectDate(
      _expanded
          ? _shiftMonth(_selectedDate, direction)
          : _selectedDate.add(Duration(days: 7 * direction)),
    );
  }

  @override
  void dispose() {
    _listenedCalendarService?.removeListener(_onTraktChanged);
    widget.preferences.removeListener(_onCalendarPreferencesChanged);
    _tmdb.dispose();
    _tvmaze.dispose();
    _bangumiClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() < 180) return;
          _shiftPeriod(velocity < 0 ? 1 : -1);
        },
        child: _calendarSurface(context),
      ),
      const SizedBox(height: 24),
      if (widget.preferences.calendarBangumiEnabled) ...[
        _bangumiContent(context),
        const SizedBox(height: 24),
      ],
      _content(context),
    ],
  );

  void _toggleCalendar() => setState(() => _expanded = !_expanded);

  void _retryBangumi() {
    setState(() {
      _reloadBangumi();
      _reload(forceRefresh: true);
    });
  }

  void _reloadBangumi() {
    _bangumiRequest = _bangumiClient.schedule();
    _bangumiRequest!.ignore();
  }
}

class _CalendarLocalizationTarget {
  _CalendarLocalizationTarget({required this.tmdbId});

  final int? tmdbId;
  final Set<int> seasons = {};
}
