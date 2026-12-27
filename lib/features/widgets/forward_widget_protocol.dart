import '../library/tmdb_api.dart';
import 'forward_widget_metadata.dart';

part 'forward_widget_detail_model.dart';

Uri? widgetVideoUri(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !{'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      value.contains(RegExp(r'[\r\n\\]'))) {
    return null;
  }
  return uri;
}

Map<String, String> widgetHeaders(dynamic input) {
  const blocked = {
    'host',
    'connection',
    'content-length',
    'transfer-encoding',
    'accept-encoding',
    'upgrade',
    'proxy-authorization',
    'proxy-connection',
    'te',
    'trailer',
  };
  return {
    if (input is Map)
      for (final e in input.entries)
        if (RegExp(r'^[A-Za-z0-9_-]+$').hasMatch('${e.key}') &&
            !blocked.contains('${e.key}'.toLowerCase()) &&
            e.value != null &&
            !RegExp(r'[\x00-\x1f\x7f]').hasMatch('${e.value}'))
          '${e.key}': '${e.value}',
  };
}

class ForwardPlaySource {
  ForwardPlaySource(this.uri, Map row, Map<String, String> inherited, int index)
    : id = field(row, 'id sourceId source_id', fallback: '$index'),
      title = field(row, 'title name label', fallback: '线路 ${index + 1}'),
      isDefault = {'true', '1'}.contains(field(row, 'isDefault is_default')),
      headers = {
        ...inherited,
        ...widgetHeaders(row['customHeaders'] ?? row['headers']),
      };
  final Uri uri;
  final String id, title;
  final bool isDefault;
  final Map<String, String> headers;
  static List<ForwardPlaySource> parse(
    dynamic rows, {
    Map<String, String> headers = const {},
    bool resources = false,
  }) {
    final result = <ForwardPlaySource>[];
    for (final row in objects(rows)) {
      final uri = widgetVideoUri(
        field(
          row,
          resources
              ? 'videoUrl video_url url'
              : 'videoUrl video_url url path link',
        ),
      );
      if (uri != null) {
        result.add(ForwardPlaySource(uri, row, headers, result.length));
      }
    }
    return result;
  }
}

class ForwardResource {
  ForwardResource(this.widgetId, this.name, this.source);
  final String widgetId, name;
  final ForwardPlaySource source;
  static List<ForwardResource> parse(dynamic data, String id, String name) => [
    for (final s in ForwardPlaySource.parse(data, resources: true))
      ForwardResource(id, name, s),
  ];
}

class ForwardMediaItem {
  ForwardMediaItem(
    Map data, {
    this.widgetId = '',
    bool episode = false,
    bool stream = false,
    Map<String, String> inherited = const {},
  }) {
    id = field(data, 'id mediaId');
    title = field(data, 'title name');
    link = field(data, 'link');
    mediaType = field(data, 'mediaType media_type');
    type = field(data, 'type').toLowerCase();
    final raw = field(
      data,
      episode || type == 'url'
          ? 'videoUrl video_url url'
          : 'videoUrl video_url',
    );
    if (type.isEmpty) {
      type = raw.isNotEmpty
          ? 'url'
          : link.isNotEmpty
          ? 'link'
          : '';
    }
    videoUrl = widgetVideoUri(
      raw.isNotEmpty
          ? raw
          : (episode ? !stream : type == 'url')
          ? link
          : '',
    );
    poster = field(data, 'posterUrl poster_url poster posterPath poster_path');
    backdrop = field(
      data,
      'backdropUrl backdrop_url backdrop coverUrl backdropPath backdrop_path',
    );
    date = field(data, 'releaseDate release_date date year');
    overview = field(data, 'description overview plot');
    rating = double.tryParse(field(data, 'rating'));
    headers = {
      ...inherited,
      ...widgetHeaders(data['customHeaders'] ?? data['headers']),
    };
    sources = ForwardPlaySource.parse(
      data['playSources'] ?? data['play_sources'],
      headers: headers,
    );
    if (videoUrl != null && !sources.any((s) => s.uri == videoUrl)) {
      sources.insert(0, ForwardPlaySource(videoUrl!, {}, headers, 0));
    }
    ids = {
      for (final provider in ['tmdb', 'imdb', 'tvdb', 'douban', 'bangumi'])
        if (field(
          data,
          '${provider}Id ${provider}_id',
          fallback: type == provider ? id : '',
        ).isNotEmpty)
          provider: field(
            data,
            '${provider}Id ${provider}_id',
            fallback: type == provider ? id : '',
          ),
    };
  }
  final String widgetId;
  late final String id,
      title,
      link,
      poster,
      backdrop,
      date,
      overview,
      mediaType;
  late String type;
  late final double? rating;
  late final Uri? videoUrl;
  late final Map<String, String> headers, ids;
  late final List<ForwardPlaySource> sources;
  bool get tv => {'tv', 'series', 'show'}.contains(mediaType);
  bool get hasProviderId =>
      (int.tryParse(ids['tmdb'] ?? '') ?? 0) > 0 ||
      (int.tryParse(ids['tvdb'] ?? '') ?? 0) > 0 ||
      RegExp(r'^(?:tt)?[0-9]*[1-9][0-9]*$').hasMatch(ids['imdb'] ?? '');
  bool get actionable =>
      type == 'tmdb' ||
      sources.isNotEmpty ||
      type == 'url' ||
      type == 'link' && link.isNotEmpty;
  ForwardMap params({
    required bool own,
    int? season,
    int? episode,
    String? episodeLink,
  }) => {
    'id': own ? id : ids['tmdb'] ?? '',
    if (own && (episodeLink ?? link).isNotEmpty) 'link': episodeLink ?? link,
    for (final key in ['tmdb', 'imdb', 'tvdb'])
      if (ids[key] != null) '${key}Id': ids[key],
    'seriesName': title,
    'type': tv || season != null ? 'tv' : 'movie',
    if (season != null) 'season': '$season',
    if (episode != null) 'episode': '$episode',
  };
}

class ForwardDiscovery extends TmdbDiscoveryItem {
  ForwardDiscovery(this.media)
    : super(
        id: int.tryParse(media.ids['tmdb'] ?? '') ?? 0,
        widgetProviderIds: media.ids,
        title: media.title,
        overview: media.overview,
        isMovie: !media.tv,
        hasKnownMediaType: media.tv || media.mediaType == 'movie',
        posterPath: media.poster,
        backdropPath: media.backdrop,
        date: media.date,
        rating: media.rating,
      );
  final ForwardMediaItem media;
}
