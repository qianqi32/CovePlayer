import 'dart:async';
import 'dart:convert';

import 'playback_storage_fixture.dart';

import 'package:cove_player/features/player/watch_stats.dart';

import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_server_repository.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _emby = Server(
  id: 'emby-1',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

const _jellyfin = Server(
  id: 'jellyfin-1',
  kind: ServerKind.jellyfin,
  url: 'https://jellyfin.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Alice',
  deviceId: 'device-1',
);

void main() {
  usePlaybackStorage();
  test('剧集批量补充 Logo，保留已有父图，不增加请求', () async {
    final requests = <Uri>[];
    final repository = MediaServerRepository(
      client: MockClient((request) async {
        requests.add(request.url);
        final resume = request.url.path.endsWith('/Resume');
        return http.Response(
          jsonEncode({
            'Items': resume
                ? [
                    for (final id in ['a', 'b'])
                      {
                        'Id': id,
                        'Type': 'Episode',
                        'SeriesId': 'show',
                        'UserData': {'LastPlayedDate': '2026-04-21T12:30:00Z'},
                        if (id == 'b') ...{
                          'ParentLogoItemId': 'custom',
                          'ParentLogoImageTag': 'direct',
                        },
                      },
                  ]
                : [
                    {
                      'Id': 'show',
                      'Type': 'Series',
                      'ProviderIds': {'Tmdb': '99'},
                      'ImageTags': {'Logo': 'show-art'},
                    },
                  ],
          }),
          200,
        );
      }),
    );
    addTearDown(repository.dispose);
    final rows = await repository.resumeItems(_emby);
    expect(requests, hasLength(2));
    expect(requests.last.queryParameters['Fields'], 'ProviderIds,ImageTags');
    expect(requests.last.queryParameters['Ids'], 'show');
    expect(rows.first.seriesProviderIds['Tmdb'], '99');
    expect(rows.first.parentLogoItemId, 'show');
    expect(rows.first.parentLogoImageTag, 'show-art');
    expect(rows.last.parentLogoItemId, 'custom');
    expect(rows.last.parentLogoImageTag, 'direct');
  });
  test('本地观看时间按服务器和影片匹配，保留服务器时间及进度', () async {
    final recorder = WatchRecorder();
    final end = DateTime.utc(2026, 5, 2, 8);
    for (final id in ['local', 'dated', 'other']) {
      final item = MediaItem(id: id, name: id, type: 'Movie', isFolder: false);
      final server = id == 'other' ? _jellyfin : _emby;
      recorder.tick(
        server.id,
        item,
        0,
        20000,
        1,
        true,
        end.subtract(const Duration(seconds: 1)),
      );
      recorder.tick(server.id, item, 1000, 20000, 1, true, end);
      recorder.flush();
    }
    await recorder.pendingWrites;
    final client = _FakeClient(
      body: {
        'Items': [
          for (final id in ['local', 'dated', 'other'])
            {
              'Id': id,
              'Type': 'Movie',
              'UserData': {
                'PlaybackPositionTicks': 42,
                if (id == 'dated') 'LastPlayedDate': '2026-04-20T00:00:00Z',
              },
            },
        ],
      },
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);
    final rows = await repository.resumeItems(_emby);
    expect(rows.first.lastPlayedAt, end);
    expect(rows.first.resumeTicks, 42);
    expect(rows[1].lastPlayedAt, DateTime.utc(2026, 4, 20));
    expect(rows.last.lastPlayedAt, isNull);
  });

  for (final server in [_emby, _jellyfin]) {
    test('收藏分页去重与中途取消 ${server.kind}', () async {
      final offsets = <int>[];
      Completer<void>? cancel;
      final repository = MediaServerRepository(
        client: MockClient((request) async {
          final query = request.url.queryParameters;
          final offset = int.parse(query['StartIndex']!);
          offsets.add(offset);
          expect(query['Limit'], '100');
          expect(query['Filters'], 'IsFavorite');
          if (offset == 100) cancel?.complete();
          return http.Response(
            jsonEncode({
              'TotalRecordCount': 151,
              'Items': [
                for (var i = offset; i < offset + 100 && i < 151; i++)
                  {
                    'Id': '${i == 150 ? 0 : i}',
                    'Name': 'Movie $i',
                    'Type': 'Movie',
                  },
              ],
            }),
            200,
          );
        }),
      );
      addTearDown(repository.dispose);
      final items = await repository.favorites(server);
      expect(items, hasLength(150));
      expect(items.map((item) => item.id).toSet(), hasLength(150));
      expect(offsets, [0, 100]);
      cancel = Completer<void>();
      await expectLater(
        repository.favorites(server, abortTrigger: cancel.future),
        throwsA(isA<http.RequestAbortedException>()),
      );
      expect(offsets, [0, 100, 0, 100]);
    });
  }

  test('媒体用户数据与快照保留已看状态', () {
    final item = MediaItem.fromJson({
      'Id': 'item-1',
      'Name': '影片',
      'Type': 'Movie',
      'IsFolder': false,
      'UserData': {'Played': true},
    });

    expect(item.isPlayed, isTrue);
    expect(MediaItem.fromSnapshotJson(item.toSnapshotJson()).isPlayed, isTrue);
  });

  test('标为已看使用兼容的 PlayedItems POST', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.setPlayed(_emby, 'item-1', true);

    final request = client.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/Users/user-1/PlayedItems/item-1');
  });

  test('标为未看区分 Emby 和 Jellyfin 的兼容路由', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.setPlayed(_emby, 'item-1', false);
    await repository.setPlayed(_jellyfin, 'item-2', false);

    expect(client.requests[0].method, 'POST');
    expect(
      client.requests[0].url.path,
      '/Users/user-1/PlayedItems/item-1/Delete',
    );
    expect(client.requests[1].method, 'DELETE');
    expect(client.requests[1].url.path, '/UserPlayedItems/item-2');
  });

  test(
    'Jellyfin continue watching uses the dedicated resume endpoint',
    () async {
      final client = _FakeClient();
      final repository = MediaServerRepository(client: client);
      addTearDown(repository.dispose);

      await repository.resumeItems(_jellyfin);

      final request = client.requests.single;
      expect(request.method, 'GET');
      expect(request.url.path, '/UserItems/Resume');
      expect(request.url.queryParameters, {
        'userId': 'user-1',
        'ExcludeActiveSessions': 'true',
        'IncludeItemTypes': 'Movie,Series,Episode',
        'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,BackdropImageTags,ParentLogoItemId,ParentLogoImageTag,SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path,ProviderIds',
        'EnableImages': 'true',
        'EnableUserData': 'true',
        'EnableImageTypes': 'Primary,Backdrop,Logo',
        'ImageTypeLimit': '1',
        'Limit': '20',
      });
      expect(request.url.queryParameters.containsKey('IsResumable'), isFalse);
      expect(request.url.queryParameters.containsKey('SortBy'), isFalse);
    },
  );

  test('媒体库分面和筛选参数使用服务端字段', () async {
    final client = _FakeClient(
      body: {
        'Genres': ['Drama', 'Comedy'],
        'Studios': ['Studio A'],
        'Years': [2024, '2023', 0],
      },
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final facets = await repository.libraryFacets(_emby, 'library-1');
    expect(facets.genres, ['Drama', 'Comedy']);
    expect(facets.studios, ['Studio A']);
    expect(facets.years, [2024, 2023]);

    await repository.items(
      _emby,
      'library-1',
      genres: ['Drama', 'Comedy'],
      studios: ['Studio A'],
      year: 2024,
    );
    final request = client.requests.last;
    expect(request.url.queryParameters['Genres'], 'Drama|Comedy');
    expect(request.url.queryParameters['Studios'], 'Studio A');
    expect(request.url.queryParameters['Years'], '2024');
  });

  test('Emby continue watching uses the dedicated resume endpoint', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.resumeItems(_emby);

    final request = client.requests.single;
    expect(request.method, 'GET');
    expect(request.url.path, '/Users/user-1/Items/Resume');
    expect(request.url.queryParameters, {
      'ExcludeActiveSessions': 'true',
      'IncludeItemTypes': 'Movie,Series,Episode',
      'Fields': 'Overview,PrimaryImageAspectRatio,ProductionYear,CommunityRating,RecursiveItemCount,UserData,ImageTags,BackdropImageTags,ParentLogoItemId,ParentLogoImageTag,SeriesPrimaryImageTag,RunTimeTicks,SeriesName,SeriesId,SeasonId,IndexNumber,ParentIndexNumber,Path,ProviderIds',
      'EnableImages': 'true',
      'EnableUserData': 'true',
      'EnableImageTypes': 'Primary,Backdrop,Logo',
      'ImageTypeLimit': '1',
      'Limit': '20',
    });
  });

  test('收藏按类型和排序参数请求服务器', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.favorites(
      _emby,
      includeItemTypes: 'Series',
      sortBy: 'DateCreated',
      descending: true,
    );

    final query = client.requests.single.url.queryParameters;
    expect(query['Filters'], 'IsFavorite');
    expect(query['IncludeItemTypes'], 'Series');
    expect(query['SortBy'], 'DateCreated');
    expect(query['SortOrder'], 'Descending');
  });

  test('resume feed respects server progress and excludes finished items and folders', () async {
    final client = _FakeClient(
      body: {
        'Items': [
          {
            'Id': 'resume-movie',
            'Name': 'Resume movie',
            'Type': 'Movie',
            'IsFolder': false,
            'RunTimeTicks': 7200000000,
            'UserData': {'PlaybackPositionTicks': 1800000000, 'Played': false},
          },
          {
            'Id': 'unplayed',
            'Name': 'Unplayed',
            'Type': 'Movie',
            'IsFolder': false,
            'RunTimeTicks': 7200000000,
            'UserData': {'PlaybackPositionTicks': 0, 'Played': false},
          },
          {
            'Id': 'finished',
            'Name': 'Finished',
            'Type': 'Movie',
            'IsFolder': false,
            'RunTimeTicks': 7200000000,
            'UserData': {'PlaybackPositionTicks': 7000000000, 'Played': true},
          },
          {
            'Id': 'series-container',
            'Name': 'Series',
            'Type': 'Series',
            'IsFolder': true,
            'UserData': {'PlaybackPositionTicks': 1800000000, 'Played': false},
          },
          {
            'Id': 'near-end',
            'Name': 'Near end',
            'Type': 'Movie',
            'IsFolder': false,
            'RunTimeTicks': 7200000000,
            'UserData': {'PlaybackPositionTicks': 7000000000, 'Played': false},
          },
        ],
      },
    );
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    final items = await repository.resumeItems(_emby);

    expect(items.map((item) => item.id), [
      'resume-movie',
      'unplayed',
      'near-end',
    ]);
  });

  test('从继续观看移除仅发送 HideFromResume 命令', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.hideFromResume(_jellyfin, 'episode-1');

    final request = client.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/UserItems/episode-1/UserData');
    expect(request.url.queryParameters, {'userId': 'user-1'});
    expect(request.headers['content-type'], 'application/json');
    expect(jsonDecode(request.body), {'PlaybackPositionTicks': 0});
  });

  test('Emby retains the HideFromResume command', () async {
    final client = _FakeClient();
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    await repository.hideFromResume(_emby, 'episode-1');

    final request = client.requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/Users/user-1/Items/episode-1/HideFromResume');
    expect(request.url.queryParameters, {'Hide': 'true'});
    expect(request.body, isEmpty);
  });

  test('播放状态写入失败时向调用者返回领域错误', () async {
    final client = _FakeClient(statusCode: 500);
    final repository = MediaServerRepository(client: client);
    addTearDown(repository.dispose);

    expect(
      () => repository.setPlayed(_emby, 'item-1', true),
      throwsA(isA<MediaServerException>()),
    );
  });
}

class _FakeClient extends http.BaseClient {
  _FakeClient({this.statusCode = 200, this.body = const {}});

  final int statusCode;
  final Map<String, dynamic> body;
  final List<http.Request> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request as http.Request);
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(body))),
      statusCode,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
