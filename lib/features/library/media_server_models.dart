part of 'media_server_repository.dart';

class MediaLibraryFacets {
  const MediaLibraryFacets({
    this.genres = const [],
    this.studios = const [],
    this.years = const [],
  });

  final List<String> genres;
  final List<String> studios;
  final List<int> years;
}

class MediaDownloadTarget {
  const MediaDownloadTarget({
    required this.source,
    required this.headers,
    this.contentLength,
  });

  final Uri source;
  final Map<String, String> headers;
  final int? contentLength;
}

List<String> _stringList(Object? value) => value is List
    ? value
          .whereType<String>()
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toList(growable: false)
    : const [];

List<int> _integerList(Object? value) => value is List
    ? value
          .map((item) => item is num ? item.toInt() : int.tryParse('$item'))
          .whereType<int>()
          .where((item) => item > 0)
          .toSet()
          .toList(growable: false)
    : const [];

int _byIndexNumber(MediaItem left, MediaItem right) =>
    (left.numbering.episode ?? 0).compareTo(right.numbering.episode ?? 0);

int _byEpisodeIndex(MediaItem left, MediaItem right) {
  final season = (left.numbering.season ?? 0).compareTo(
    right.numbering.season ?? 0,
  );
  if (season != 0) return season;
  final episode = (left.indexNumber ?? 0).compareTo(right.indexNumber ?? 0);
  return episode != 0 ? episode : left.name.compareTo(right.name);
}

String? _nonEmptyString(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

class _SeriesItems {
  const _SeriesItems({this.seasons = const [], required this.episodes});

  final List<MediaItem> seasons;
  final List<MediaItem> episodes;
}

class _LibraryCounts {
  const _LibraryCounts({
    required this.movies,
    required this.series,
    required this.episodes,
  });

  final int movies;
  final int series;
  final int episodes;

  bool get isEmpty => movies == 0 && series == 0 && episodes == 0;
}

class _ResolvedLibraryCounts {
  const _ResolvedLibraryCounts(this.counts, this.server);

  final _LibraryCounts counts;
  final Server server;
}

class _RepositorySessionAbort {
  _RepositorySessionAbort(this.fingerprint);

  final String fingerprint;
  final Completer<void> trigger = Completer<void>();
}

class ServerLibrarySummary {
  const ServerLibrarySummary({
    required this.isReachable,
    this.movies = 0,
    this.series = 0,
    this.episodes = 0,
  });

  final bool isReachable;
  final int movies;
  final int series;
  final int episodes;
}

class OtherPlaybackSource {
  const OtherPlaybackSource({
    required this.server,
    required this.item,
    required this.mediaSources,
    this.episodeCount,
    this.addedAt,
  });

  final Server server;
  final MediaItem item;
  final List<PlaybackMediaSource> mediaSources;
  final int? episodeCount;
  final DateTime? addedAt;
}

class OtherPlaybackSourceSearchResult {
  const OtherPlaybackSourceSearchResult({
    required this.entries,
    required this.completedServers,
    required this.totalServers,
    required this.unavailableServers,
  });

  final List<OtherPlaybackSource> entries;
  final int completedServers;
  final int totalServers;
  final int unavailableServers;

  bool get isComplete => completedServers == totalServers;
}

class MediaServerException implements Exception {
  const MediaServerException(
    this.message, {
    this.statusCode,
    this.isTransportFailure = false,
    this.retryAfter,
  });

  final String message;
  final int? statusCode;
  final bool isTransportFailure;
  final Duration? retryAfter;

  @override
  String toString() => message;

  bool get isUnsupportedRoute =>
      statusCode == 404 || statusCode == 405 || statusCode == 501;

  bool get isRouteCompatibilityFailure =>
      isUnsupportedRoute ||
      statusCode == 301 ||
      statusCode == 302 ||
      statusCode == 307 ||
      statusCode == 308;
}

class _LoadedDetail {
  const _LoadedDetail({required this.json, required this.server});

  final Map<String, dynamic> json;
  final Server server;
}

class _DetailChildren {
  const _DetailChildren({this.children = const [], this.seasons = const []});

  final List<MediaItem> children;
  final List<MediaItem> seasons;
}

class _DownloadCapabilityCache {
  const _DownloadCapabilityCache({
    required this.fetchedAt,
    required this.value,
  });

  final DateTime fetchedAt;
  final Future<bool?> value;
}
