import 'dart:convert';

import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';
import 'scraped_library_models.dart';

typedef ScrapedMatch = ({ScrapedWork work, ScrapedMediaFile file});

class ScrapedMetadata {
  ScrapedMetadata(this.config, this.client);
  factory ScrapedMetadata.forLibrary(
    ScrapedLibraryConfig library,
    AppPreferences prefs,
  ) => ScrapedMetadata(
    library,
    TmdbClient(token: prefs.tmdbReadAccessToken, preferences: prefs),
  );
  final ScrapedLibraryConfig config;
  final TmdbClient client;
  final _requests = <String, Future<Json>>{};
  String _type(ScrapedKind kind) => kind == ScrapedKind.movie ? 'movie' : 'tv';
  Future<Json> _get(String path, [String? term]) {
    final key = '$path:$term';
    return _requests.putIfAbsent(key, () async {
      try {
        for (var attempt = 0; ; attempt++) {
          try {
            return await client.widgetQuery(path, {
              'language': config.metadataLanguage,
              'query': ?term,
            }, usePersistentCache: false);
          } on TmdbApiException catch (e) {
            if (e.statusCode != 429 || attempt >= 2) rethrow;
            await Future<void>.delayed(Duration(seconds: 1 << attempt));
          }
        }
      } catch (_) {
        _requests.remove(key);
        rethrow;
      }
    });
  }

  Json _summary(Json data) {
    final date = data['release_date'] ?? data['first_air_date'] ?? '';
    return {
      'tmdbId': data['id'],
      'title': data['title'] ?? data['name'],
      'originalTitle': data['original_title'] ?? data['original_name'],
      'year': int.tryParse(date.toString().split('-').first),
      'posterUrl': client.imageUrl(data['poster_path']),
      'overview': data['overview'],
      'rating': data['vote_average'],
      'backdropUrl': client.imageUrl(data['backdrop_path'], size: 'w1280'),
      'imdbId': data['imdb_id'],
      'genres': [for (final g in data['genres'] ?? []) g['name']],
    };
  }

  Future<Json> details(ScrapedKind kind, int id) async =>
      _summary(await _get('${_type(kind)}/$id'));
  Future<List<Json>> search(ScrapedKind kind, String title) async {
    final data = await _get('search/${_type(kind)}', title);
    return (data['results'] as List).cast<Json>().map(_summary).toList();
  }

  static String _normalize(String? title) =>
      (title ?? '').toLowerCase().replaceAll(RegExp(r'[\s.\-_:：·]'), '');
  Future<ScrapedMatch> match(
    ScrapedMediaFile file,
    ScrapedKind kind,
    String title,
    int? year, {
    Json local = const {},
    int? forcedId,
    DateTime? added,
  }) async {
    final series = kind == ScrapedKind.series;
    final episode = file.episodeNumber;
    final season = series ? file.seasonNumber ?? 1 : null;
    final missing = series && (episode == null || episode < 1);
    var id = forcedId ?? local['tmdbId'] as int?;
    var status = MatchStatus.unmatched;
    String? candidates;
    Json info = {'title': title, 'year': year, 'genres': <String>[]};
    if (!missing &&
        id == null &&
        local['title'] == null &&
        client.isConfigured &&
        title.isNotEmpty) {
      final results = await search(kind, title);
      int score(Json item) {
        final exact =
            _normalize(title) == _normalize(item['title']) ||
            _normalize(title) == _normalize(item['originalTitle']);
        return (exact ? 4 : 0) +
            (year == null
                ? 0
                : item['year'] == year
                ? 2
                : -2);
      }

      results.sort((a, b) => score(b).compareTo(score(a)));
      if (results.isNotEmpty) {
        final best = score(results.first);
        if (best >= 4 && (results.length == 1 || score(results[1]) < best)) {
          id = results.first['tmdbId'];
        } else {
          candidates = jsonEncode(results.take(5).toList());
          if (best >= 4) status = MatchStatus.conflict;
        }
      }
    }
    Json? episodeInfo;
    if (!missing &&
        id != null &&
        client.isConfigured &&
        (forcedId != null || local['title'] == null)) {
      info = await details(kind, id);
      if (series) {
        try {
          final entries = await _get('tv/$id/season/$season');
          episodeInfo = (entries['episodes'] as List)
              .cast<Json>()
              .where((e) => e['episode_number'] == episode)
              .firstOrNull;
        } on TmdbApiException catch (e) {
          if (e.statusCode != 404) rethrow;
        }
      }
    }
    if (forcedId == null || !client.isConfigured) {
      info.addAll(local);
    } else {
      for (final key in ['localPosterPath', 'localBackdropPath']) {
        if (local[key] != null) info[key] = local[key];
      }
    }
    if (!missing && (id != null || local['title'] != null)) {
      status = MatchStatus.matched;
    }
    final identity = id ?? [info['title'], info['year']];
    final key = status != MatchStatus.matched
        ? file.sourcePath
        : config.autoGroupVersions
        ? identity
        : series
        ? [identity, file.folderPath, file.versionLabel]
        : file.sourcePath;
    final now = DateTime.now();
    final work = ScrapedWork.fromJson({
      ...info,
      'id': jsonEncode([config.id, kind.name, key]),
      'libraryId': config.id,
      'kind': kind.name,
      'tmdbId': id,
      'matchStatus': status.name,
      'candidatesJson': candidates,
      'addedAt': (added ?? now).millisecondsSinceEpoch,
      'updatedAt': now.millisecondsSinceEpoch,
    });
    return (
      work: work,
      file: ScrapedMediaFile.fromJson({
        ...file.toJson(),
        'workId': work.id,
        'matchStatus': status.name,
        'seasonNumber': season,
        'episodeNumber': series ? episode : null,
        'episodeTitle': series
            ? (file.episodeTitle ?? episodeInfo?['name'])
            : null,
        'episodeOverview': series
            ? (file.episodeOverview ?? episodeInfo?['overview'])
            : null,
        'stillUrl': client.imageUrl(episodeInfo?['still_path']),
      }),
    );
  }
}
