part of 'forward_widget_protocol.dart';

class ForwardCredit {
  ForwardCredit(Map row, this.role)
    : name = field(row, 'name title'),
      character = field(row, 'character role'),
      profile = field(row, 'profileUrl profilePath avatar'),
      tmdbId = row['source'] == 'tmdb' ? int.tryParse(field(row, 'id')) : null;
  final String name, character, role, profile;
  final int? tmdbId;
  bool get canOpen => (tmdbId ?? 0) > 0;
}

class ForwardEpisode {
  ForwardEpisode(this.item, this.number);
  final ForwardMediaItem item;
  final int number;
}

class ForwardSeason {
  ForwardSeason(this.id, this.number, this.title);
  final String id, title;
  final int number;
  final episodes = <ForwardEpisode>[];
}

List<ForwardMap> _rows(Map data, String keys) {
  for (final key in keys.split(' ')) {
    if (data[key] is List) return objects(data[key]);
  }
  return [];
}

class ForwardDetail {
  ForwardDetail(
    ForwardMediaItem base,
    dynamic response, {
    bool stream = false,
  }) {
    const episodeKeys = 'episodes episodeItems episode_items';
    const seasonKeys = 'seasons seasonItems season_items';
    final lines = objects(response);
    final Map row = response is Map
        ? response
        : lines.isEmpty
        ? {}
        : {
            'title': base.title,
            'id': base.id,
            'link': base.link,
            'playSources': lines,
          };
    item = row.isEmpty
        ? base
        : ForwardMediaItem(
            {
              ...row,
              'id': field(row, 'id mediaId', fallback: base.id),
              'title': field(row, 'title name', fallback: base.title),
              'mediaType': field(
                row,
                'mediaType media_type',
                fallback:
                    '$episodeKeys $seasonKeys'
                        .split(' ')
                        .any((k) => row[k] is List && row[k].isNotEmpty)
                    ? 'tv'
                    : base.mediaType,
              ),
              'link': field(row, 'link', fallback: base.link),
              'posterPath': row['posterPath'] ?? base.poster,
              'backdropPath': row['backdropPath'] ?? base.backdrop,
              'overview': row['overview'] ?? base.overview,
              'year': row['year'] ?? base.date,
              'rating': row['rating'] ?? base.rating,
              for (final e in base.ids.entries)
                if (!row.containsKey('${e.key}Id') &&
                    !row.containsKey('${e.key}_id'))
                  '${e.key}Id': e.value,
            },
            widgetId: base.widgetId,
            inherited: base.headers,
          );
    final rawTags = row['tags'];
    tags = {
      for (final t
          in rawTags is String
              ? rawTags.split(RegExp('[,，、|]'))
              : rawTags is List
              ? rawTags
              : [])
        if (t is String && t.trim().isNotEmpty) t.trim(),
    }.take(20).toList();
    final creditsMap = row['credits'] is Map ? row['credits'] as Map : {};
    for (final role in ['directors', 'writers', 'producers', 'cast']) {
      final entries = objects(creditsMap[role]);
      for (final c
          in entries.isEmpty
              ? _rows(row, role == 'cast' ? 'cast actors peoples' : role)
              : entries) {
        final credit = ForwardCredit(c, role);
        if (credit.name.isNotEmpty) credits.add(credit);
      }
    }
    List<ForwardMediaItem> related(String keys) => _rows(row, keys)
        .map((r) => ForwardMediaItem(r, widgetId: base.widgetId))
        .where(
          (m) =>
              m.title.isNotEmpty && (m.link.isNotEmpty || m.sources.isNotEmpty),
        )
        .take(30)
        .toList();
    recommendations = related('recommendations similarItems relatedItems');
    videos = related('relatedVideos extras videos');
    final groups = <int, ForwardSeason>{};
    void add(Map e, int number, Map parent) {
      final s = groups.putIfAbsent(
        number,
        () => ForwardSeason(
          field(parent, 'id seasonId season_id'),
          number,
          field(parent, 'title name', fallback: '第 $number 季'),
        ),
      );
      final n =
          int.tryParse(
            field(e, 'episodeNumber episode_number episode number'),
          ) ??
          s.episodes.length + 1;
      s.episodes.add(
        ForwardEpisode(
          ForwardMediaItem(
            {
              ...e,
              'id': field(e, 'id episodeId episode_id mediaId'),
              'title': field(e, 'title name', fallback: '第 $n 集'),
            },
            widgetId: base.widgetId,
            episode: true,
            stream: stream,
            inherited: item.headers,
          ),
          n,
        ),
      );
    }

    for (final (i, s) in _rows(row, seasonKeys).indexed) {
      for (final e in _rows(s, episodeKeys)) {
        add(
          e,
          int.tryParse(field(s, 'seasonNumber season_number season number')) ??
              i + 1,
          s,
        );
      }
    }
    if (groups.isEmpty) {
      for (final e in _rows(row, episodeKeys)) {
        add(
          e,
          int.tryParse(field(e, 'seasonNumber season_number season')) ?? 1,
          {},
        );
      }
    }
    seasons.addAll(groups.values);
    final sid = field(
      row,
      'currentSeasonId current_season_id seasonId season_id selectedSeasonId selected_season_id',
    );
    final eid = field(
      row,
      'currentEpisodeId current_episode_id episodeId episode_id selectedEpisodeId selected_episode_id',
    );
    final sn = int.tryParse(
      field(
        row,
        'currentSeason current_season season seasonNumber season_number',
      ),
    );
    final en = int.tryParse(
      field(row, 'currentEpisode current_episode episodeNumber episode_number'),
    );
    initialSeason =
        seasons.where((s) => sid.isNotEmpty && s.id == sid).firstOrNull ??
        seasons
            .where(
              (s) => eid.isNotEmpty && s.episodes.any((e) => e.item.id == eid),
            )
            .firstOrNull ??
        groups[sn] ??
        seasons.firstOrNull;
    final list = initialSeason?.episodes ?? <ForwardEpisode>[];
    initialEpisode =
        list.where((e) => eid.isNotEmpty && e.item.id == eid).firstOrNull ??
        list.where((e) => e.number == en).firstOrNull ??
        list.firstOrNull;
  }
  late final ForwardMediaItem item;
  late final List<String> tags;
  late final List<ForwardMediaItem> recommendations, videos;
  final credits = <ForwardCredit>[];
  final seasons = <ForwardSeason>[];
  late final ForwardSeason? initialSeason;
  late final ForwardEpisode? initialEpisode;
}
