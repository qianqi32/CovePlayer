part of 'trakt_service.dart';

class TraktRequestException implements Exception {
  const TraktRequestException(
    this.statusCode,
    this.message, {
    this.errorCode,
    this.retryAfter,
  });

  final int statusCode;
  final String message;
  final String? errorCode;
  final Duration? retryAfter;

  bool get isInvalidGrant =>
      statusCode == 400 && errorCode?.toLowerCase() == 'invalid_grant';

  bool get isRateLimited => statusCode == 429;

  @override
  String toString() =>
      'TraktRequestException($statusCode${errorCode == null ? '' : ', $errorCode'}, $message)';
}

class TraktEpisodeSummary {
  const TraktEpisodeSummary({
    required this.title,
    required this.season,
    required this.number,
    required this.firstAired,
    required this.episodeType,
  });

  final String title;
  final int season;
  final int number;
  final DateTime? firstAired;
  final String episodeType;

  factory TraktEpisodeSummary.fromJson(Map<String, dynamic> json) =>
      TraktEpisodeSummary(
        title: json['title'] as String? ?? '',
        season: _integer(json['season']) ?? 0,
        number: _integer(json['number']) ?? 0,
        firstAired: _dateTime(json['first_aired']),
        episodeType: json['episode_type'] as String? ?? '',
      );

  bool matches(TraktEpisode episode) =>
      season == episode.season && number == episode.number;

  bool get isPremiere => season == 1 && number == 1;
  bool get isSeasonFinale => episodeType.toLowerCase().contains('finale');

  static int? _integer(Object? value) => value is num ? value.toInt() : null;

  static DateTime? _dateTime(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
}

class TraktShowProgress {
  const TraktShowProgress({
    required this.completed,
    required this.aired,
    required this.lastEpisode,
    required this.nextEpisode,
    required this.watchedEpisodes,
  });

  final int completed;
  final int aired;
  final TraktEpisodeSummary? lastEpisode;
  final TraktEpisodeSummary? nextEpisode;
  final Set<String>? watchedEpisodes;

  factory TraktShowProgress.fromJson(Map<String, dynamic> json) =>
      TraktShowProgress(
        completed: _integer(json['completed']) ?? 0,
        aired: _integer(json['aired']) ?? 0,
        lastEpisode: _summary(json['last_episode']),
        nextEpisode: _summary(json['next_episode']),
        watchedEpisodes: _watchedEpisodes(json['seasons']),
      );

  static Set<String>? _watchedEpisodes(Object? seasons) {
    if (seasons is! List) return null;
    final watched = <String>{};
    for (final season in seasons) {
      if (season is! Map) continue;
      final seasonNumber = _integer(season['number']);
      final episodes = season['episodes'];
      if (seasonNumber == null || episodes is! List) continue;
      for (final episode in episodes) {
        if (episode is! Map || episode['completed'] != true) continue;
        final number = _integer(episode['number']);
        if (number != null) watched.add('$seasonNumber:$number');
      }
    }
    return watched;
  }

  bool get caughtUp => aired > 0 && completed >= aired && nextEpisode == null;

  double get completion =>
      aired <= 0 ? 0 : (completed / aired).clamp(0.0, 1.0).toDouble();

  static int? _integer(Object? value) => value is num ? value.toInt() : null;

  static TraktEpisodeSummary? _summary(Object? value) => value is Map
      ? TraktEpisodeSummary.fromJson(Map<String, dynamic>.from(value))
      : null;
}

class TraktEpisode {
  const TraktEpisode({
    required this.showId,
    required this.showTraktId,
    required this.showTitle,
    required this.showYear,
    required this.overview,
    required this.rating,
    required this.title,
    required this.season,
    required this.number,
    required this.firstAired,
    required this.episodeType,
    this.source = 'Trakt',
    this.sourceItemId,
    this.hasExactAirTime = true,
  });

  final int? showId;
  final int? showTraktId;
  final String showTitle;
  final int? showYear;
  final String overview;
  final double? rating;
  final String title;
  final int season;
  final int number;
  final DateTime firstAired;
  final String episodeType;
  final String source;
  final int? sourceItemId;
  final bool hasExactAirTime;

  bool get isPremiere => season == 1 && number == 1;
  bool get isSeasonFinale => episodeType.toLowerCase().contains('finale');

  TraktEpisode copyWithLocalized({
    String? showTitle,
    String? title,
    String? overview,
  }) => TraktEpisode(
    showId: showId,
    showTraktId: showTraktId,
    showTitle: showTitle ?? this.showTitle,
    showYear: showYear,
    overview: overview ?? this.overview,
    rating: rating,
    title: title ?? this.title,
    season: season,
    number: number,
    firstAired: firstAired,
    episodeType: episodeType,
    source: source,
    sourceItemId: sourceItemId,
    hasExactAirTime: hasExactAirTime,
  );

  factory TraktEpisode.fromJson(Map<String, dynamic> json) {
    final show = Map<String, dynamic>.from(json['show'] as Map);
    final episode = Map<String, dynamic>.from(json['episode'] as Map);
    final showIds = show['ids'] is Map
        ? Map<String, dynamic>.from(show['ids'] as Map)
        : const <String, dynamic>{};
    return TraktEpisode(
      showId: _integer(showIds['tmdb']),
      showTraktId: _integer(showIds['trakt']),
      showTitle: (show['title'] as String?)?.trim() ?? '',
      showYear: _integer(show['year']),
      overview: (show['overview'] as String?)?.trim() ?? '',
      rating: (show['rating'] as num?)?.toDouble(),
      title: episode['title'] as String? ?? '',
      season: _integer(episode['season']) ?? 0,
      number: _integer(episode['number']) ?? 0,
      firstAired: DateTime.parse(json['first_aired'] as String).toLocal(),
      episodeType: episode['episode_type'] as String? ?? '',
    );
  }

  static int? _integer(Object? value) => value is num ? value.toInt() : null;
}

class TraktLocalizedText {
  const TraktLocalizedText({required this.title, required this.overview});

  final String title;
  final String overview;
}

class TraktCalendarEntry {
  const TraktCalendarEntry({required this.episode, this.progress});

  final TraktEpisode episode;
  final TraktShowProgress? progress;

  bool get isNextEpisode => progress?.nextEpisode?.matches(episode) ?? false;
  bool get isCaughtUp => progress?.caughtUp ?? false;
  bool get isUpcoming => episode.firstAired.isAfter(DateTime.now());
  bool get isWatched =>
      progress?.watchedEpisodes?.contains(
        '${episode.season}:${episode.number}',
      ) ??
      false;
}

class TraktTrackedShow {
  const TraktTrackedShow({
    required this.tmdbId,
    required this.traktId,
    required this.title,
    this.year,
    this.tvdbId,
  });

  final int tmdbId;
  final int? traktId;
  final String title;
  final int? year;
  final int? tvdbId;
}

class _TimedCalendarValue {
  const _TimedCalendarValue(this.value, this.createdAt);

  final List<TraktEpisode> value;
  final DateTime createdAt;
}

class _TimedProgressValue {
  const _TimedProgressValue(this.value, this.createdAt);

  final TraktShowProgress value;
  final DateTime createdAt;
}

class _TimedProgressMapValue {
  const _TimedProgressMapValue(this.value, this.createdAt);

  final Map<int, TraktShowProgress> value;
  final DateTime createdAt;
}

class TraktDeviceCode {
  const TraktDeviceCode(
    this.code,
    this.userCode,
    this.url,
    this.interval,
    this.expiresIn,
  );
  final String code;
  final String userCode;
  final String url;
  final Duration interval;
  final Duration expiresIn;
}

extension _TraktProgress on TraktService {
  Future<TraktShowProgress> _showProgress(
    int showTraktId, {
    bool forceRefresh = false,
    bool requireEpisodes = false,
  }) async {
    final cached = _progressCache[showTraktId];
    if (!forceRefresh &&
        cached != null &&
        (!requireEpisodes || cached.value.watchedEpisodes != null) &&
        DateTime.now().difference(cached.createdAt) <
            TraktService._dataCacheDuration) {
      return cached.value;
    }
    final revision = accountRevision;
    final existing = _progressRequests[showTraktId];
    if (existing != null && !forceRefresh) return existing;
    final request = _loadShowProgress(showTraktId);
    _progressRequests[showTraktId] = request;
    try {
      final progress = await request;
      if (revision != accountRevision) throw StateError('$displayName 账号已变更');
      if (requireEpisodes && progress.watchedEpisodes == null) {
        throw const FormatException('Trakt 未返回分集观看状态');
      }
      _progressCache[showTraktId] = _TimedProgressValue(
        progress,
        DateTime.now(),
      );
      return progress;
    } finally {
      if (_progressRequests[showTraktId] == request) {
        _progressRequests.remove(showTraktId);
      }
    }
  }

  Future<TraktShowProgress> _loadShowProgress(int showTraktId) async {
    final uri = Uri.parse('$_apiBase/shows/$showTraktId/progress/watched')
        .replace(
          queryParameters: const {
            'hidden': 'false',
            'specials': 'false',
            'extended': 'full',
          },
        );
    final response = await _authorizedRequest(uri);
    _check(response);
    return TraktShowProgress.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<Map<int, TraktShowProgress>> _batchProgress({
    bool forceRefresh = false,
  }) async {
    final cached = _progressBatchCache;
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.createdAt) <
            TraktService._dataCacheDuration) {
      return cached.value;
    }
    final uri = Uri.parse(
      isDuckLog
          ? '$_apiBase/sync/watched/shows'
          : '$_apiBase/sync/progress/watched',
    ).replace(queryParameters: const {'extended': 'full'});
    final response = await _authorizedRequest(uri);
    _check(response);
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw FormatException('Trakt 批量进度响应无效');
    }
    final progress = <int, TraktShowProgress>{};
    for (final value in decoded) {
      if (value is! Map) continue;
      final json = Map<String, dynamic>.from(value);
      final show = json['show'];
      final ids = show is Map ? show['ids'] : null;
      final traktId = ids is Map ? (ids['trakt'] as num?)?.toInt() : null;
      if (traktId == null) continue;
      if (isDuckLog) {
        final seasons = json['seasons'];
        if (seasons is! List) throw const FormatException('DuckLog 未返回分集观看状态');
        final watched = <String>{};
        for (final season in seasons) {
          final number = season['number'] as int;
          for (final episode in season['episodes'] as List) {
            if (episode['plays'] == 0) continue;
            watched.add('$number:${episode['number'] as int}');
          }
        }
        progress[traktId] = TraktShowProgress(
          completed: watched.length,
          aired: 0,
          lastEpisode: null,
          nextEpisode: null,
          watchedEpisodes: watched,
        );
        _progressCache[traktId] = _TimedProgressValue(
          progress[traktId]!,
          DateTime.now(),
        );
        continue;
      }
      final data = json['progress'];
      if (data is! Map) continue;
      final item = TraktShowProgress.fromJson(Map<String, dynamic>.from(data));
      progress[traktId] = item;
      _progressCache[traktId] = _TimedProgressValue(item, DateTime.now());
    }
    final result = Map<int, TraktShowProgress>.unmodifiable(progress);
    _progressBatchCache = _TimedProgressMapValue(result, DateTime.now());
    return result;
  }
}
