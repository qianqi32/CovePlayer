import '../../core/wetrakr/wetrakr_service.dart';
import '../library/media_item.dart';
import 'trakt_playback_reporter.dart';

Map<String, Object>? weTrakrMedia(
  MediaItem item, {
  TraktShowIds? series,
  MediaItem? parent,
}) {
  final movie = item.type == 'Movie';
  final episode = item.type == 'Episode';
  if (!movie && !episode && item.type != 'Series') return null;
  final source = episode ? parent : item;
  final title = episode ? parent?.name ?? item.seriesName : item.name;
  final ids = <String, Object>{
    if ((series?.tmdbId ?? int.tryParse(source?.tmdbId ?? ''))
        case final int id)
      'tmdb': id,
    if ((series?.tvdbId ?? int.tryParse(source?.tvdbId ?? ''))
        case final int id)
      'tvdb': id,
    if ((series?.imdbId ?? source?.imdbId) case final String id
        when id.isNotEmpty)
      'imdb': id,
  };
  if (ids.isEmpty && (title == null || title.isEmpty)) return null;
  final numbering = item.numbering;
  if (episode &&
      (numbering.season == null ||
          numbering.episode == null ||
          numbering.ambiguous)) {
    return null;
  }
  return {
    movie ? 'movie' : 'show': {
      if (ids.isNotEmpty) 'ids': ids,
      'title': ?title,
      if (source?.year != null) 'year': source!.year,
    },
    if (episode)
      'episode': {'season': numbering.season, 'number': numbering.episode},
  };
}

class WeTrakrPlaybackReporter {
  WeTrakrPlaybackReporter(
    this.service,
    this.resolve, {
    required this.incognito,
  });
  final WeTrakrService service;
  final Future<TraktShowIds> Function(MediaItem) resolve;
  final bool incognito;
  Future<Map?>? _media;
  Future<void> _queue = Future.value();
  String? _id;
  bool _playing = false;
  int? _revision;
  double _progress = 0;
  Future<void> get pending => _queue;
  Future<Map?> _resolve(MediaItem item) async {
    TraktShowIds? ids;
    if (item.type == 'Episode') {
      try {
        ids = await resolve(item);
      } catch (_) {
        return weTrakrMedia(item);
      }
    }
    return weTrakrMedia(item, series: ids);
  }

  void update(
    MediaItem item,
    bool playing,
    Duration position,
    Duration duration, {
    bool seek = false,
  }) {
    if (incognito ||
        !service.playbackSyncEnabled ||
        duration.inMilliseconds <= 0 ||
        !['Movie', 'Episode'].contains(item.type)) {
      return;
    }
    if (_revision != service.revision) {
      _media = null;
      _playing = false;
      _revision = service.revision;
    }
    if (_id != item.id) stop();
    if (_media == null) {
      if (!playing) return;
      _id = item.id;
      _media = _resolve(item);
    }
    _progress = position.inMilliseconds * 100 / duration.inMilliseconds;
    if (_playing == playing && !seek) return;
    _playing = playing;
    _send(playing ? 'start' : 'pause', _progress);
  }

  void stop({Duration? position, Duration? duration, bool completed = false}) {
    if (_media == null) return;
    if (position != null && duration != null && duration.inMilliseconds > 0) {
      _progress = position.inMilliseconds * 100 / duration.inMilliseconds;
    }
    _send('stop', completed ? 100 : _progress);
    _media = null;
    _id = null;
    _playing = false;
  }

  void _send(String action, double progress) {
    final request = _media!;
    final revision = _revision;
    _queue = _queue
        .then((_) async {
          final media = await request;
          if (media != null && revision == service.revision) {
            await service.scrobble(
              action,
              media,
              progress,
              incognito: incognito,
            );
          }
        })
        .catchError((Object error) {
          service.syncError = '播放记录保存失败';
        });
  }
}
