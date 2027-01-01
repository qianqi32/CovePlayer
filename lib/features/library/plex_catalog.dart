part of 'media_server_repository.dart';

List<_Row> _rows(Object? value) => switch (value) {
  List list => list.whereType<_Row>().toList(),
  _Row row => [row],
  _ => [],
};
int? _integer(Object? v) => int.tryParse('$v');
String? _plexDate(Object? v) {
  final seconds = _integer(v);
  return seconds == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        ).toIso8601String();
}

String? _plexPath(Object? input) {
  if (input is! String || !input.startsWith('/') || input.startsWith('//')) {
    return null;
  }
  final uri = Uri.tryParse(input);
  if (uri == null || uri.hasAuthority || uri.hasScheme || uri.hasFragment) {
    return null;
  }
  return uri.path;
}

const _plexTypes = {
  'movie': 'Movie',
  'show': 'Series',
  'season': 'Season',
  'episode': 'Episode',
  'album': 'MusicAlbum',
  'track': 'Audio',
  'clip': 'Video',
  'collection': 'BoxSet',
  'playlist': 'Playlist',
};
const _typeNumbers = {
  'Movie': '1',
  'Series': '2',
  'Season': '3',
  'Episode': '4',
  'MusicAlbum': '9',
  'Audio': '10',
  'Video': '12',
  'BoxSet': '18',
};

class _Plex implements _MediaCatalog {
  _Plex(this.repo, this.server, [this.abort, this.sessionServer]);
  final Server? sessionServer;
  final MediaServerRepository repo;
  final Server server;
  final Future<void>? abort;

  Future<_Row> request(
    String path, {
    Map<String, String> query = const {},
    String method = 'GET',
    String? session,
    bool expectBody = true,
  }) async {
    if (_plexPath(path) == null) {
      throw const MediaServerException('无效的 Plex 资源地址');
    }
    final uri = Uri.parse('${server.url}$path')
        .replace(queryParameters: query.isEmpty ? null : query);
    final response = await repo._sendRequest(
      server: sessionServer ?? server,
      method: method,
      uri: uri,
      headers: {
        ...mediaServerAuthorizationHeaders(server),
        'X-Plex-Session-Identifier': ?session,
      },
      abortTrigger: repo._combinedAbort(
        abort,
        repo._sessionAbortFor(sessionServer ?? server),
      ),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw repo._responseException(response);
    }
    if (!expectBody) return const {};
    final value = repo._decode(response)['MediaContainer'];
    if (value is! _Row) throw const MediaServerException('Plex 未返回媒体容器');
    return value;
  }

  @override
  Future<_Row> libraries() async {
    final sections = await request('/library/sections');
    final libraries = <_Row>[];
    for (final row in _rows(sections['Directory'])) {
      final type = switch (row['type']) {
        'movie' => 'movies',
        'show' => 'tvshows',
        'artist' => 'music',
        _ => null,
      };
      if (type == null || row['key'] == null) continue;
      libraries.add({
        'Id': 'section:${row['key']}',
        'Name': row['title'],
        'Type': 'CollectionFolder',
        'IsFolder': true,
        'CollectionType': type,
        'ImageTags': <String, dynamic>{'Primary': ?_plexPath(row['thumb'])},
        'BackdropImageTags': [?_plexPath(row['art'])],
      });
    }
    try {
      final dvrs = await request('/livetv/dvrs');
      if (_rows(dvrs['Dvr']).isNotEmpty) {
        libraries.add({
          'Id': 'plex-live',
          'Name': '电视直播',
          'Type': 'CollectionFolder',
          'IsFolder': true,
          'CollectionType': 'livetv',
        });
      }
    } on MediaServerException catch (e) {
      if (e.statusCode == 401) rethrow;
      // DVR 属于可选服务，部分共享服务器只开放常规媒体库。
    }
    return {'Items': libraries};
  }

  Future<MediaLibraryFacets> facets(String id) async {
    if (!id.startsWith('section:')) return const MediaLibraryFacets();
    final base = '/library/sections/${Uri.encodeComponent(id.substring(8))}';
    Future<List<String>> load(String field) async {
      final data = await request('$base/$field');
      return _rows(data['Directory'])
          .map((e) => e['title'])
          .whereType<String>()
          .toList();
    }

    return MediaLibraryFacets(
      genres: await load('genre'),
      years: (await load('year')).map(int.tryParse).nonNulls.toList(),
    );
  }

  Future<_Row> _searchItems(
    String term, {
    required String parent,
    required Set<String> types,
    required int start,
    required int limit,
  }) async {
    final hubs = await request(
      '/hubs/search',
      query: {
        'query': term,
        'limit': '${start + limit}',
        'includeGuids': '1',
      },
    );
    final results = <String, _Row>{};
    for (final hub in _rows(hubs['Hub'])) {
      for (final row in _rows(hub['Metadata'])) {
        if (!types.contains(_plexTypes[row['type']]) ||
            row['ratingKey'] == null) {
          continue;
        }
        if (parent.startsWith('section:') &&
            '${row['librarySectionID'] ?? hub['librarySectionID']}' !=
                parent.substring(8)) {
          continue;
        }
        final item = mapItem(row);
        results[item['Id']] = item;
      }
    }
    return {
      'Items': results.values.skip(start).take(limit).toList(),
      'TotalRecordCount': results.length,
    };
  }

  @override
  Future<_Row> items(Map<String, String> query) async {
    final parent = query['ParentId'] ?? '';
    final type = query['IncludeItemTypes'] ?? '';
    final types = type.split(',').toSet();
    final start = _integer(query['StartIndex']) ?? 0;
    final limit = _integer(query['Limit']) ?? 60;
    final ids = query['Ids'];
    final term = query['SearchTerm'];
    if (term != null) {
      return _searchItems(
        term,
        parent: parent,
        types: types,
        start: start,
        limit: limit,
      );
    }
    if (parent.isNotEmpty && !parent.startsWith('section:')) {
      return page(
        await request(
          '/library/metadata/${Uri.encodeComponent(parent)}/children',
          query: {'includeGuids': '1'},
        ),
      );
    }
    final sort = switch (query['SortBy']) {
      'DateCreated' => 'addedAt',
      'DatePlayed' => 'lastViewedAt',
      'Random' => 'random',
      'ProductionYear' => 'year',
      'CommunityRating' => 'rating',
      'PremiereDate' => 'originallyAvailableAt',
      'RunTimeTicks' => 'duration',
      _ => 'titleSort',
    };
    final path = ids != null
        ? '/library/metadata/${ids.split(',').map(Uri.encodeComponent).join(',')}'
        : type == 'Playlist'
        ? '/playlists'
        : parent.isNotEmpty
        ? '/library/sections/${Uri.encodeComponent(parent.substring(8))}/all'
        : '/library/all';
    final args = <String, String>{
      'includeGuids': '1',
      'X-Plex-Container-Start': '$start',
      'X-Plex-Container-Size': '${max(1, limit)}',
      if (ids == null && type != 'Playlist') ...{
        'type': ?_typeNumbers[type],
        'sort': sort == 'random'
            ? sort
            : '$sort:${query['SortOrder'] == 'Descending' ? 'desc' : 'asc'}',
        if (query['Filters'] == 'IsPlayed') 'unwatched': '0',
        if (query['Filters'] == 'IsUnplayed') 'unwatched': '1',
        if (query['Filters'] == 'IsResumable') 'inProgress': '1',
        'year': ?query['Years'],
        'genre': ?query['Genres']?.replaceAll('|', ','),
        'studio': ?query['Studios'],
        'actor': ?query['PersonIds'],
        if (query['AnyProviderIdEquals'] case final id?)
          'guid': id.replaceFirst('.', '://'),
      },
    };
    if (types.length > 1 && parent.isEmpty && ids == null) {
      final pages = await Future.wait(
        types
            .where(_typeNumbers.containsKey)
            .map(
              (t) => request(
                path,
                query: {
                  ...args,
                  'type': _typeNumbers[t]!,
                  'X-Plex-Container-Start': '0',
                  'X-Plex-Container-Size': '${max(1, start + limit)}',
                },
              ),
            ),
      );
      final rows = [for (final p in pages) ..._rows(p['Metadata'])];
      if (sort == 'random') {
        rows.shuffle();
      } else {
        rows.sort((a, b) {
          final x = a[sort] ?? a['title'] ?? '';
          final y = b[sort] ?? b['title'] ?? '';
          final order = x is num && y is num
              ? x.compareTo(y)
              : x.toString().compareTo(y.toString());
          return query['SortOrder'] == 'Descending' ? -order : order;
        });
      }
      return {
        'Items': rows.skip(start).take(limit).map(mapItem).toList(),
        'TotalRecordCount': pages.fold<int>(
          0,
          (n, p) => n + (_integer(p['totalSize'] ?? p['size']) ?? 0),
        ),
      };
    }
    return page(await request(path, query: args));
  }

  _Row page(_Row data) {
    final items = _rows(data['Metadata'])
        .where(
          (r) => r['ratingKey'] != null && _plexTypes.containsKey(r['type']),
        )
        .map(mapItem)
        .toList();
    return {
      'Items': items,
      'TotalRecordCount': _integer(data['totalSize']) ?? items.length,
    };
  }

  Future<List<MediaItem>> continueWatching({required bool resume}) async {
    final result = await request(
      '/hubs',
      query: {
        'identifier': 'home.continue,home.ondeck',
        'count': '50',
        'includeGuids': '1',
      },
    );
    final found = <String, MediaItem>{};
    for (final hub in _rows(result['Hub'])) {
      for (final item in repo._catalogPage(server, page(hub)).items) {
        if (item.isPlayable &&
            item.hasResume == resume &&
            (resume || !item.isPlayed)) {
          found[item.id] = item;
        }
      }
    }
    return found.values.toList();
  }

  Future<_Row> metadata(String id) async {
    final key = Uri.encodeComponent(id.split(':').last);
    final path = id.startsWith('playlist:')
        ? '/playlists/$key'
        : id.startsWith('collection:')
        ? '/library/collections/$key'
        : '/library/metadata/$key';
    final result = await request(
      path,
      query: {
        'includeGuids': '1',
        'includeMarkers': '1',
        'includeChapters': '1',
        'includeStreams': '1',
        'checkFiles': '1',
      },
    );
    final row = _rows(result['Metadata'])
        .where((r) => r['ratingKey']?.toString() == id.split(':').last)
        .firstOrNull;
    if (row == null) throw const MediaServerException('未找到对应的 Plex 媒体');
    return row;
  }

  @override
  Future<_Row> detail(String id) async {
    if (!id.startsWith('live:')) return mapItem(await metadata(id));
    final all = await channels(0, 0x7fffffff);
    final channel = all.items.where((item) => item.id == id).firstOrNull;
    if (channel == null) throw const MediaServerException('找不到 Plex 直播频道');
    return {
      'Id': id,
      'Name': channel.name,
      'Type': 'TvChannel',
      'CanDownload': false,
      'ImageTags': <String, dynamic>{'Primary': ?channel.primaryImageTag},
    };
  }

  Future<List<MediaItem>> collections() async {
    final sections = await request('/library/sections');
    final paths = [
      '/playlists',
      for (final section in _rows(sections['Directory']))
        if (section['key'] != null &&
            const {'movie', 'show'}.contains(section['type']))
          '/library/sections/${Uri.encodeComponent(section['key'].toString())}/collections',
    ];
    final pages = await Future.wait(paths.map(_all));
    return [for (final data in pages) ...repo._catalogPage(server, data).items];
  }

  Future<List<MediaItem>> ancestors(String id) async {
    if (id.contains(':')) return const [];
    final item = await metadata(id);
    final parents = [item['parentRatingKey'], item['grandparentRatingKey']];
    final rows = await Future.wait([
      for (final key in parents)
        if (key != null) detail(key.toString()),
    ]);
    return repo._catalogPage(server, {'Items': rows}).items;
  }

  Future<_Row> _all(String path) async {
    final items = <_Row>[];
    while (true) {
      final data = await request(
        path,
        query: {
          'includeGuids': '1',
          'X-Plex-Container-Start': '${items.length}',
          'X-Plex-Container-Size': '250',
        },
      );
      final batch = _rows(data['Metadata']);
      if (batch.isEmpty) break;
      if (data['offset'] != null && _integer(data['offset']) != items.length) {
        throw const MediaServerException('Plex 返回了错误的分页');
      }
      items.addAll(batch);
      if (items.length >= (_integer(data['totalSize']) ?? items.length)) break;
    }
    return page({'Metadata': items});
  }

  Future<List<MediaItem>> children(
    String id, {
    bool playlist = false,
    bool collection = false,
  }) async {
    final key = Uri.encodeComponent(id.split(':').last);
    final path = playlist
        ? '/playlists/$key/items'
        : collection
        ? '/library/collections/$key/children'
        : '/library/metadata/$key/children';
    return repo._catalogPage(server, await _all(path)).items;
  }

  @override
  Future<_Row> episodes(
    String series, {
    String? seasonId,
    String? season,
  }) async {
    final path =
        '/library/metadata/${Uri.encodeComponent(seasonId ?? series)}/${seasonId == null ? 'allLeaves' : 'children'}';
    final data = await _all(path);
    if (season == null) return data;
    final filtered = _rows(data['Items'])
        .where((r) => r['ParentIndexNumber']?.toString() == season)
        .toList();
    return {'Items': filtered, 'TotalRecordCount': filtered.length};
  }

  _Row mapItem(_Row row) {
    final type = _plexTypes[row['type']];
    final episode = type == 'Episode';
    final season = type == 'Season';
    final viewed = _integer(row['viewedLeafCount']) ?? 0;
    final count = _integer(row['leafCount']);
    final providers = <String, String>{};
    for (final guid in [
      row['guid'],
      for (final g in _rows(row['Guid'])) g['id'],
    ]) {
      if (guid is! String) continue;
      final match = RegExp(r'^(imdb|tmdb|tvdb)://([a-zA-Z0-9]+)$')
          .firstMatch(guid);
      if (match != null) providers[match[1]!] = match[2]!;
    }
    return {
      'Id': switch (row['type']) {
        'playlist' || 'collection' => '${row['type']}:${row['ratingKey']}',
        _ => row['ratingKey'].toString(),
      },
      'Name': row['title'],
      'Type': type,
      'IsFolder': const {
        'Series',
        'Season',
        'Playlist',
        'BoxSet',
        'MusicAlbum',
      }.contains(type),
      'Overview': row['summary'],
      'ProductionYear': _integer(row['year']),
      'PremiereDate': row['originallyAvailableAt'],
      'CommunityRating': num.tryParse(
        '${row['audienceRating'] ?? row['rating']}',
      ),
      'OfficialRating': row['contentRating'],
      'DateCreated': _plexDate(row['addedAt']),
      'ProviderIds': providers,
      'RecursiveItemCount': count,
      'RunTimeTicks': (_integer(row['duration']) ?? 0) * 10000,
      'UserData': <String, dynamic>{
        'Played':
            (_integer(row['viewCount']) ?? 0) > 0 ||
            (count != null && count > 0 && viewed >= count),
        'PlaybackPositionTicks': (_integer(row['viewOffset']) ?? 0) * 10000,
        'LastPlayedDate': _plexDate(row['lastViewedAt']),
        if (count != null) 'UnplayedItemCount': max(0, count - viewed),
      },
      'ImageTags': <String, dynamic>{'Primary': ?_plexPath(row['thumb'])},
      'BackdropImageTags': [?_plexPath(row['art'] ?? row['grandparentArt'])],
      if (episode || season) ...{
        'SeriesId': row[episode ? 'grandparentRatingKey' : 'parentRatingKey']
            ?.toString(),
        'SeriesName': row[episode ? 'grandparentTitle' : 'parentTitle'],
        'SeriesPrimaryImageTag': _plexPath(
          row[episode ? 'grandparentThumb' : 'parentThumb'],
        ),
      },
      if (episode) 'SeasonId': row['parentRatingKey']?.toString(),
      'IndexNumber': _integer(row['index']),
      'ParentIndexNumber': _integer(row['parentIndex']),
      'Genres': [for (final g in _rows(row['Genre'])) g['tag']],
      'Studios': [
        if (row['studio'] != null) {'Name': row['studio']},
      ],
      'People': [
        for (final r in _rows(row['Role']))
          {
            'Id': r['id']?.toString(),
            'Name': r['tag'],
            'Role': r['role'],
            'Type': 'Actor',
          },
      ],
      'CanDownload': server.allowDownloads == true,
      'MediaSources': sources(row),
    };
  }
}
