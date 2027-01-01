import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:cove_player/features/scraped_library/scraped_library_models.dart';
import 'package:cove_player/features/scraped_library/scraped_library_store.dart';
import 'package:cove_player/features/scraped_library/scraped_library_scanner.dart';
import 'package:cove_player/features/scraped_library/scraped_metadata.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ScrapedLibraryConfig config;
  late ScrapedLibraryStore store;
  late ScrapedLibraryScanner job;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('scraped-test-');
    store = ScrapedLibraryStore(await MediaDatabase.open(root));
    job = ScrapedLibraryScanner();
    config = ScrapedLibraryConfig(
      id: 'local',
      name: '测试',
      sourceKind: ScrapedSourceKind.local,
      rootPath: root.path,
    );
    await store.save(config);
  });
  tearDown(() async {
    job.dispose();
    await store.db.close();
    await root.delete(recursive: true);
  });
  Future<File> write(String name, [String body = 'abc']) async {
    final file = File('${root.path}/$name');
    await file.create(recursive: true);
    return file.writeAsString(body);
  }

  Future<void> scan({MockClient? client, bool refresh = false}) async {
    final api = TmdbClient(
      token: client == null ? '' : 'test',
      client:
          client ?? MockClient((_) async => throw StateError('离线扫描不应请求 TMDB')),
    );
    await job.scan(store, ScrapedMetadata(config, api), refresh: refresh);
  }

  test('编辑仅合并变动项，保留最新统计且不能恢复已删除库', () async {
    final edited = ScrapedLibraryConfig.fromJson({
      ...config.toJson(),
      'name': '新名称',
    });
    await store.save(
      ScrapedLibraryConfig.fromJson({
        ...config.toJson(),
        'recursive': false,
        'itemCount': 8,
      }),
    );
    final saved = await store.editSettings(config, edited);
    expect(saved.name, '新名称');
    expect(saved.recursive, isFalse);
    expect(saved.itemCount, 8);
    await store.remove(config.id);
    await expectLater(store.editSettings(config, edited), throwsStateError);
    expect(await store.library(config.id), isNull);
  });

  test('无 TMDB 编号的人工归属在清空扫描标记后保留', () async {
    await write('Film.mkv');
    await scan();
    final work = (await store.works(config.id)).single;
    final file = (await store.files(config.id)).single;
    await store.apply(
      (await store.library(config.id))!,
      works: [
        ScrapedWork.fromJson({...work.toJson(), 'title': '人工标题'}),
      ],
      files: [
        ScrapedMediaFile.fromJson({
          ...file.toJson(),
          'manual': true,
          'metadataStamp': null,
        }),
      ],
    );
    await scan();
    expect((await store.works(config.id)).single.title, '人工标题');
    expect((await store.files(config.id)).single.workId, work.id);
  });

  test('BDMV 与 VIDEO_TS 各自索引为一部，定位最大视频', () async {
    await write('Film.2023/BDMV/index.bdmv');
    await write('Film.2023/BDMV/STREAM/00001.m2ts');
    await write('Film.2023/BDMV/STREAM/00002.m2ts', 'longest');
    await write('DVD/VIDEO_TS/VTS_1.vob');
    await write('DVD/VIDEO_TS/VTS_2.vob');
    await scan();
    final files = await store.files(config.id);
    expect(files, hasLength(2));
    expect(files.every((f) => f.isDiscFolder), isTrue);
    expect(files.last.sourcePath, 'Film.2023');
    expect(files.last.playPath, endsWith('00002.m2ts'));
    expect(
      (await store.works(config.id)).map((w) => w.title),
      contains('Film'),
    );
  });
  test('SQLite 增量、NFO 优先、多版本、孤儿清理和移除索引保留原文件', () async {
    final first = await write('A/Title.1080p.mkv');
    final second = await write('A/Title.4K.mkv');
    await write(
      'A/movie.nfo',
      '<movie><title>作品</title><tmdbid>42</tmdbid></movie>',
    );
    await write('A/poster.jpg');
    await write('A/fanart.jpg');
    await scan();
    expect((await store.libraries()).single.itemCount, 1);
    expect(job.added, 2);
    final work = (await store.search('作品')).single;
    expect(work.localPosterPath, 'A/poster.jpg');
    expect(work.localBackdropPath, 'A/fanart.jpg');
    expect(await store.files(config.id, workId: work.id), hasLength(2));
    await scan();
    expect(job.added, 0);
    expect((await store.works(config.id)).single.updatedAt, work.updatedAt);
    await second.delete();
    await first.writeAsString('new size');
    await scan();
    expect((await store.files(config.id)).single.fileSize, 8);
    await store.db.customStatement(
      "INSERT INTO watch_stats_media (id,title) VALUES ('42','作品')",
    );
    await store.remove(config.id);
    expect(
      (await store.db
              .customSelect('SELECT id FROM watch_stats_media')
              .getSingle())
          .read<String>('id'),
      '42',
    );
    expect(await store.library(config.id), isNull);
    expect(await store.files(config.id), isEmpty);
    expect(await store.works(config.id), isEmpty);
    expect(await first.readAsString(), 'new size');
  });
  test('持久化目录规则应用于增量新增剧集，保留同季集版本', () async {
    final rule = ScrapedFolderRule(
      libraryId: config.id,
      folderPath: '动画',
      tmdbId: 22,
      startSeason: 2,
      episodeOffset: -124,
    );
    await store.apply(config, works: [], files: [], rule: rule);
    expect((await store.rules(config.id)).single.mapEpisode(125), 1);
    await write('动画/仙逆 - 125 [1080P].mkv');
    await scan();
    await write('动画/仙逆.第126集.4K.mp4');
    await write('动画/仙逆.第126集.1080p.mp4');
    await scan();
    final files = await store.files(config.id);
    expect(files.map((f) => f.episodeNumber), unorderedEquals([1, 2, 2]));
    expect(files.every((f) => f.seasonNumber == 2), isTrue);
    expect((await store.works(config.id)).single.tmdbId, 22);
    await store.remove(config.id);
    expect(await store.rules(config.id), isEmpty);
  });
  test('暂停后取消保留上次索引，恢复后正常清理', () async {
    final file = await write('Gone.mkv');
    await scan();
    await file.delete();
    final pending = scan();
    job.pause();
    expect(job.paused, isTrue);
    job.cancel();
    await pending;
    expect(await store.files(config.id), hasLength(1));
    final resumed = scan();
    job.pause();
    job.resume();
    await resumed;
    expect(await store.files(config.id), isEmpty);
    expect(await store.works(config.id), isEmpty);
  });
  test('超限 NFO 和单次 TMDB 故障仅影响对应文件，后续扫描可以恢复', () async {
    await write('Large.mkv');
    await write('Large.nfo', 'x' * (2 * 1024 * 1024 + 1));
    await write('Retry.mp4');
    await write('Local.mkv');
    await write('Local.nfo', '<movie><title>本地电影</title></movie>');
    var attempts = 0;
    final client = MockClient((request) async {
      final query = request.url.queryParameters['query'];
      if (query == 'Retry' && ++attempts == 1) {
        return http.Response('Unavailable', 503);
      }
      final movie = query == 'Large' || request.url.path.endsWith('/1')
          ? {'id': 1, 'title': 'Large'}
          : {'id': 2, 'title': 'Retry'};
      return http.Response(
        jsonEncode(
          query == null
              ? movie
              : {
                  'results': [movie],
                },
        ),
        200,
      );
    });
    await scan(client: client);
    final files = await store.files(config.id);
    expect(files, hasLength(3));
    expect(job.completed, 3);
    expect(job.unmatched, 1);
    final failed = files.singleWhere(
      (f) => f.matchStatus == MatchStatus.unmatched,
    );
    expect(failed.sourcePath, 'Retry.mp4');
    expect((await store.search('Retry')).single.id, failed.workId);
    expect((await store.search('Large')).single.tmdbId, 1);
    expect(
      (await store.search('本地电影')).single.matchStatus,
      MatchStatus.matched,
    );
    await scan(client: client);
    expect(attempts, 2);
    expect((await store.library(config.id))!.unmatchedCount, 0);
    expect(await store.works(config.id), hasLength(3));
  });
  test('人工修正剧集重扫失败保留季集与图片，下次增量扫描重试', () async {
    await write('Show.S01E01.mkv');
    await write(
      'tvshow.nfo',
      '<tvshow><title>旧名</title><tmdbid>42</tmdbid></tvshow>',
    );
    await scan();
    final work = (await store.works(config.id)).single;
    final file = (await store.files(config.id)).single;
    await store.apply(
      (await store.library(config.id))!,
      works: [work],
      files: [
        ScrapedMediaFile.fromJson({
          ...file.toJson(),
          'manual': true,
          'seasonNumber': 2,
          'episodeNumber': 5,
          'episodeTitle': '原分集名',
          'stillUrl': 'still.jpg',
        }),
      ],
    );
    await write('poster.jpg');
    await scan(client: MockClient((_) async => http.Response('', 503)));
    final saved = (await store.files(config.id)).single;
    expect(saved.workId, work.id);
    expect(saved.matchStatus, MatchStatus.matched);
    expect(saved.manual, isTrue);
    expect(saved.seasonNumber, 2);
    expect(saved.episodeNumber, 5);
    expect(saved.episodeTitle, '原分集名');
    expect(saved.stillUrl, 'still.jpg');
    expect((await store.library(config.id))!.unmatchedCount, 0);
    expect(job.error, contains('保留'));
    final requests = <String>[];
    await scan(
      client: MockClient((request) async {
        requests.add(request.url.path);
        final data = request.url.path.endsWith('/season/2')
            ? {
                'episodes': [
                  {'episode_number': 5, 'name': 'Updated'},
                ],
              }
            : {'id': 42, 'name': 'Show'};
        return http.Response(jsonEncode(data), 200);
      }),
    );
    expect(requests, contains(endsWith('/tv/42/season/2')));
    expect((await store.files(config.id)).single.episodeTitle, 'Updated');
    expect((await store.works(config.id)).single.localPosterPath, 'poster.jpg');
    expect(job.error, isEmpty);
  });

  test('强制刷新暂时失败时保留同一作品的所有版本，增量扫描可恢复', () async {
    await write('Film.4K.mkv');
    await write('Film.1080p.mkv');
    var title = 'Film';
    final client = MockClient((request) async {
      final movie = {'title': 'Film', 'id': 7, 'overview': title};
      return http.Response(
        jsonEncode(
          request.url.path.endsWith('/movie/7')
              ? movie
              : {
                  'results': [movie],
                },
        ),
        200,
      );
    });
    await scan(client: client);
    final original = (await store.works(config.id)).single;
    await scan(
      refresh: true,
      client: MockClient((_) async => http.Response('', 503)),
    );
    expect((await store.works(config.id)).single.id, original.id);
    expect(await store.files(config.id, workId: original.id), hasLength(2));
    expect(job.unmatched, 0);
    title = 'Updated';
    await scan(client: client);
    expect((await store.works(config.id)).single.overview, title);
  });

  test('TMDB 401 终止扫描并保留旧索引', () async {
    final old = await write('Old.mkv');
    await scan();
    await old.delete();
    await write('New.mkv');
    await expectLater(
      scan(client: MockClient((_) async => http.Response('Unauthorized', 401))),
      throwsA(
        isA<TmdbApiException>().having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
    expect((await store.files(config.id)).single.sourcePath, 'Old.mkv');
  });
  test('TMDB 搜索冲突保留五项，明确年份拉取详情，无匹配可复核', () async {
    await write('Film.mkv');
    await write('Film.2001.mkv');
    await write('Other.mp4');
    final client = MockClient((r) async {
      final data = r.url.path.endsWith('movie/1')
          ? {'id': 1, 'title': 'Film', 'overview': '介绍'}
          : {
              'results': [
                if (r.url.queryParameters['query'] == 'Film')
                  for (int i = 1; i <= 6; i++)
                    {
                      'title': 'Film',
                      'id': i,
                      'release_date': '${2000 + i}-01-01',
                    },
              ],
            };
      return http.Response.bytes(
        utf8.encode(jsonEncode(data)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    await scan(client: client);
    final works = await store.works(config.id);
    expect(works, hasLength(3));
    expect(
      works.singleWhere((w) => w.matchStatus == MatchStatus.matched).overview,
      '介绍',
    );
    expect(
      jsonDecode(
        works
            .singleWhere((w) => w.matchStatus == MatchStatus.conflict)
            .candidatesJson!,
      ),
      hasLength(5),
    );
    expect((await store.library(config.id))!.unmatchedCount, 1);
  });
}
