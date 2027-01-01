import '../../core/trakt/trakt_service.dart';
import '../library/media_item.dart';
import '../library/episode_mapping.dart';
import '../servers/server.dart';

typedef TraktShowIds = ({int? tmdbId, String? imdbId, int? tvdbId});

class TraktPlaybackReporter {
  TraktPlaybackReporter({
    required this.trakt,
    this.serviceResolver,
    this.additionalServices,
    this.historyRecorded,
    this.resolveShowTmdbId,
    this.resolveShowIds,
    this.currentServer,
  });

  final TraktService trakt;
  final Server Function()? currentServer;
  final TraktService Function()? serviceResolver;
  final List<TraktService> Function()? additionalServices;
  final bool Function(TraktService)? historyRecorded;
  final Future<int?> Function(MediaItem)? resolveShowTmdbId;
  final Future<TraktShowIds> Function(MediaItem)? resolveShowIds;
  static const _refreshInterval = Duration(minutes: 1);

  final _operations = <TraktService, Future<void>>{};
  String? _itemId;
  bool? _lastPlaying;
  DateTime? _lastSent;

  TraktService get _service => serviceResolver?.call() ?? trakt;
  List<TraktService> get _services =>
      {_service, ...?additionalServices?.call()}.toList();

  Future<TraktShowIds> _resolveShowIdsFor(MediaItem item) async {
    if (resolveShowIds != null) {
      return resolveShowIds!(item);
    }
    if (resolveShowTmdbId != null) {
      return (
        tmdbId: await resolveShowTmdbId!(item),
        imdbId: null,
        tvdbId: null,
      );
    }
    return (tmdbId: null, imdbId: null, tvdbId: null);
  }

  void _enqueueScrobble({
    required MediaItem item,
    required bool playing,
    required bool stop,
    required Duration position,
    required Duration duration,
  }) {
    final progress = position.inMilliseconds * 100 / duration.inMilliseconds;
    if (item.type == 'Episode' && !item.hasUnambiguousEpisodeNumber) return;
    final tmdbId = int.tryParse(item.tmdbId ?? '');
    final imdbId = item.imdbId?.trim().isNotEmpty == true
        ? item.imdbId!.trim()
        : null;
    final tvdbId = int.tryParse(item.tvdbId ?? '');
    final hasEpisodeId = tmdbId != null || imdbId != null || tvdbId != null;
    final services = _services
        .where(
          (service) =>
              service.connected &&
              service.playbackSyncEnabled &&
              historyRecorded?.call(service) != true,
        )
        .toList();
    if (services.isEmpty) return;
    final server = currentServer?.call();
    final showIdRequest = item.type == 'Episode' && !hasEpisodeId
        ? _resolveShowIdsFor(item)
        : null;
    for (final service in services) {
      final revision = service.accountRevision;
      final previous = _operations[service];
      _operations[service] = () async {
        try {
          final results = await Future.wait<TraktShowIds?>([
            ?showIdRequest,
            if (previous != null) previous.then((_) => null),
          ]);
          final showIds = results.firstOrNull;
          if (revision != service.accountRevision) return;
          if (item.type == 'Movie') {
            if (tmdbId == null && imdbId == null) {
              throw StateError('电影缺少 TMDB / IMDB ID');
            }
            await service.scrobblePlayback(
              playing: playing,
              stop: stop,
              progress: progress,
              movieTmdbId: tmdbId,
              movieImdbId: imdbId,
            );
          } else {
            final hasShowId =
                showIds != null &&
                (showIds.tmdbId != null ||
                    (showIds.imdbId?.trim().isNotEmpty ?? false) ||
                    showIds.tvdbId != null);
            if (!hasEpisodeId && !hasShowId) {
              throw StateError('剧集缺少 TMDB / IMDB / TVDB ID');
            }
            final mapping = showIds?.tmdbId == null || server == null
                ? null
                : await EpisodeMapping(
                    server,
                    showIds!.tmdbId.toString(),
                  ).source(item);
            if (revision != service.accountRevision ||
                (showIds?.tmdbId != null &&
                    server != null &&
                    mapping == null)) {
              return;
            }
            await service.scrobblePlayback(
              playing: playing,
              stop: stop,
              progress: progress,
              episodeTmdbId: tmdbId,
              episodeImdbId: imdbId,
              episodeTvdbId: tvdbId,
              showTmdbId: showIds?.tmdbId,
              showImdbId: showIds?.imdbId,
              showTvdbId: showIds?.tvdbId,
              season: mapping?.season ?? item.parentIndexNumber,
              episode: mapping?.episode ?? item.indexNumber,
            );
          }
        } on Object catch (error) {
          if (revision == service.accountRevision) {
            service.reportSyncError(error);
          }
        }
      }();
    }
  }

  void update({
    required MediaItem? item,
    required bool playing,
    required bool buffering,
    required Duration position,
    required Duration duration,
  }) {
    if (!_services.any(
          (service) => service.connected && service.playbackSyncEnabled,
        ) ||
        item == null ||
        duration <= Duration.zero ||
        buffering ||
        (item.type != 'Episode' && item.type != 'Movie')) {
      return;
    }
    if (_itemId != item.id) {
      _itemId = item.id;
      _lastPlaying = null;
      _lastSent = null;
    }
    if (!playing && _lastPlaying != true) return;
    final now = DateTime.now();
    if (_lastPlaying == playing &&
        (!playing || now.difference(_lastSent!) < _refreshInterval)) {
      return;
    }
    _lastPlaying = playing;
    _lastSent = now;
    _enqueueScrobble(
      item: item,
      playing: playing,
      stop: false,
      position: position,
      duration: duration,
    );
  }

  /// Sends a final `/scrobble/stop` update and awaits completion when exiting.
  Future<void> flushStop({
    required MediaItem? item,
    required Duration position,
    required Duration duration,
  }) async {
    if (_services.any(
          (service) => service.connected && service.playbackSyncEnabled,
        ) &&
        item != null &&
        duration > Duration.zero &&
        (item.type == 'Episode' || item.type == 'Movie') &&
        _itemId == item.id &&
        _lastPlaying != null) {
      _lastPlaying = false;
      _lastSent = DateTime.now();
      _enqueueScrobble(
        item: item,
        playing: false,
        stop: true,
        position: position,
        duration: duration,
      );
    }
    _itemId = null;
    _lastPlaying = null;
    _lastSent = null;
    await Future.wait(_operations.values);
  }
}
