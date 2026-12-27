import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/forward_widgets.dart';
import 'package:cove_player/features/widgets/forward_widget_cache.dart';
import 'package:cove_player/features/widgets/forward_widget_metadata.dart';
import 'package:cove_player/features/widgets/forward_widget_playback.dart';
import 'package:cove_player/features/widgets/forward_widget_protocol.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const meta = {
    'name': '片单',
    'iconUrl': 'cover',
    'globalParams': [
      {'name': 'region', 'value': 'CN'},
      {'name': 'limit', 'value': 10},
    ],
    'modules': [
      {
        'name': '列表',
        'functionName': 'listMovies',
        'type': 'list',
        'timeoutMs': 1500,
        'retry': 2,
        'params': [
          {'name': 'limit', 'value': 20},
          {'name': 'page', 'type': 'page', 'startPage': 0},
          {
            'name': 'sort',
            'title': '排序',
            'type': 'enumeration',
            'enumValues': ['hot', 'new'],
          },
        ],
      },
    ],
  };
  final base = ForwardMediaItem({
    'title': '剧集',
    'link': 'work',
    'id': 42,
    'tmdbId': 83,
  }, widgetId: 'demo');
  Future<Directory> temp() async {
    final root = await Directory.systemTemp.createTemp('forward_');
    addTearDown(() => root.delete(recursive: true));
    return root;
  }

  test('元数据别名、稳定来源标识及音频过滤', () {
    final data = normalizeWidget(
      meta,
      script: 'a',
      url: 'https://example.org/a',
    );
    expect(
      data['id'],
      normalizeWidget(meta, script: 'b', url: 'https://example.org/a')['id'],
    );
    expect(
      normalizeWidget(meta, script: 'a')['id'],
      isNot(normalizeWidget(meta, script: 'b')['id']),
    );
    expect(normalizeWidget({...meta, 'id': 'a/b'}, script: 'a')['id'], 'a_b');
    expect([data['title'], data['icon']], ['片单', 'cover']);
    final m = objects(data['modules']).single;
    expect(
      [m['id'], m['title'], m['type'], m['timeoutSeconds'], m['retryCount']],
      ['listMovies', '列表', 'media_list', 2, 2],
    );
    expect(m['params'][1]['startPage'], 0);
    expect(m['params'][2]['type'], 'enum');
    expect(m['params'][2]['label'], '排序');
    for (final type in ['music', 'audiobook']) {
      expect(
        () => normalizeWidget({...meta, 'contentType': type}, script: 'a'),
        throwsFormatException,
      );
    }
  });
  test('参数按全局默认、模块、运行时、已保存非空值合并，条件取首条', () {
    final data = normalizeWidget(meta, script: 'a');
    final m = objects(data['modules']).single;
    expect(mergeWidgetParams(data, m, {}, {}), {
      'region': 'CN',
      'limit': 20,
      'sort': 'hot',
    });
    final result = mergeWidgetParams(
      data,
      m,
      {'limit': 30, 'sort': 'new'},
      {'limit': 40, 'sort': ' '},
    );
    expect(result, {'region': 'CN', 'limit': 40, 'sort': 'new'});
    expect(
      visibleParameter({
        'belongTo': [
          {
            'paramName': 'limit',
            'value': ['40', '50'],
          },
          {'paramName': 'sort', 'value': 'hot'},
        ],
      }, result),
      isTrue,
    );
    expect(
      visibleParameter({
        'belongTo': {'paramName': 'sort', 'value': 'hot'},
      }, result),
      isFalse,
    );
  });
  test('条目优先级、媒体类型与直链推断', () {
    final m = ForwardMediaItem({
      'id': 12,
      'mediaId': 1,
      'name': 'n',
      'title': 't',
      'posterUrl': 'p',
      'poster': 'x',
      'backdrop_url': 'b',
      'coverUrl': 'x',
      'releaseDate': '2025',
      'year': 2023,
      'media_type': 'show',
      'link': 'detail',
      'video_url': 'https://example.org/a',
    });
    expect(
      [m.id, m.title, m.poster, m.backdrop, m.date, m.tv, m.type],
      ['12', 't', 'p', 'b', '2025', true, 'url'],
    );
    expect(m.sources.single.uri.path, '/a');
    expect(base.type, 'link');
    expect(base.params(own: false).containsKey('link'), isFalse);
    expect(base.params(own: false)['id'], '83');
    expect(ForwardMediaItem({'tmdbId': 0}).hasProviderId, isFalse);
  });
  test('空详情、单直链和顶层多线路保留独立请求头', () {
    expect(ForwardDetail(base, []).item, same(base));
    expect(
      ForwardDetail(base, {
        'videoUrl': 'https://example.org/v',
      }).item.sources.single.uri.path,
      '/v',
    );
    final sources = ForwardDetail(base, [
      {
        'source_id': 'a',
        'label': '高清',
        'path': 'https://example.org/a',
        'headers': {'Referer': 'a'},
      },
      {'link': 'https://example.org/b', 'is_default': 1},
    ]).item.sources;
    expect(
      [sources.first.id, sources.first.title, sources.last.isDefault],
      ['a', '高清', true],
    );
    expect(sources.last.headers, isEmpty);
  });
  test('嵌套季集与扁平分组支持按 ID 和编号定位', () {
    final d = ForwardDetail(base, {
      'seasonItems': [
        {
          'episodes': [
            {'videoUrl': 'https://example.org/a'},
          ],
        },
        {
          'id': 's2',
          'episode_items': [
            {'id': 'ep1'},
            {
              'episodeId': 'ep2',
              'playSources': [
                {'url': 'https://example.org/b'},
              ],
            },
          ],
        },
      ],
      'currentSeasonId': 's2',
      'currentEpisodeId': 'ep2',
    });
    expect(d.initialSeason?.number, 2);
    expect(d.initialEpisode?.item.sources.single.uri.path, '/b');
    final flat = ForwardDetail(base, {
      'episodeItems': [
        {'name': '一'},
        {'seasonNumber': 3, 'episodeNumber': 7},
      ],
      'currentSeason': 3,
      'currentEpisode': 7,
    });
    expect(flat.seasons.map((s) => s.number), [1, 3]);
    expect(flat.initialEpisode?.number, 7);
  });
  test('标签去重、演员过滤和单层相关推荐及预告上限', () {
    final rows = List.generate(
      35,
      (i) => {
        'name': '影片$i',
        'videoUrl': 'https://example.org/$i',
        'recommendations': [
          {'name': 'nested'},
        ],
      },
    );
    final d = ForwardDetail(base, {
      'tags': ['', 'a', 'a', for (var i = 0; i < 22; i++) '$i'],
      'actors': [
        {},
        {'name': 'A', 'source': 'tmdb', 'id': 1},
        {'name': 'B', 'id': 2},
        {'name': 'C', 'source': 'tmdb', 'id': 0},
      ],
      'similarItems': rows,
      'extras': rows,
    });
    expect(d.tags.toSet(), hasLength(20));
    expect(d.credits.map((c) => c.canOpen), [true, false, false]);
    expect(d.recommendations, hasLength(30));
    expect(d.videos, hasLength(30));
    expect(d.recommendations.last.title, '影片29');
  });
  test('资源过滤非网络地址和危险请求头', () {
    final resources = ForwardResource.parse(
      [
        for (final url in [
          'file:///a',
          'content://a',
          'javascript:alert(1)',
          'https://example.org/v',
        ])
          {
            'url': url,
            'customHeaders': {
              'Host': 'x',
              'CONNECTION': 'x',
              'content-length': 1,
              'Transfer-Encoding': 'x',
              'Referer': 'ok',
              'X': 'x\r\ny',
            },
          },
      ],
      'demo',
      '组件',
    );
    expect(resources.single.source.headers, {'Referer': 'ok'});
  });
  test('按集延迟取流并在切集时重新解析 HTTP 标识', () async {
    final root = await temp();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    void mock(String name, Future<String> Function(MethodCall) fn) {
      final channel = MethodChannel(name);
      messenger.setMockMethodCallHandler(channel, fn);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    mock('plugins.flutter.io/path_provider', (_) async => root.path);
    mock(
      'cove/forward/external',
      (_) async => ' {"data":{"id":"demo","title":"示例","modules":[{"functionName":"loadResource","type":"stream"}]}}',
    );
    final calls = <Map>[];
    for (var lane = 0; lane < 3; lane++) {
      mock('cove/forward/stream$lane', (call) async {
        final job = jsonDecode(call.arguments);
        calls.add(job['params']);
        return jsonEncode({
          'data': [
            {
              'url': 'https://example.org/stream/${calls.length}',
              'headers': {'Referer': 'ok'},
            },
          ],
        });
      });
    }
    await ForwardWidgets.instance.install('demo');
    final prefs = AppPreferences();
    addTearDown(prefs.dispose);
    final season = ForwardDetail(base, {
      'episodes': [
        for (final i in [1, 2])
          {'type': 'url', 'link': 'https://example.org/id/$i'},
      ],
    }, stream: true).seasons.single;
    expect(season.episodes.first.item.sources, isEmpty);
    expect(await widgetResources(base, prefs, season: 1, episode: 1), isEmpty);
    expect(calls, isEmpty);
    final source = ForwardPlaybackSource(base, prefs, season, null, 0);
    for (final i in [1, 2]) {
      final play = await source.resolvePlayback(source.resourceAt(i - 1).ref);
      expect(play.uri.path, '/stream/$i');
      expect(play.headers['Referer'], 'ok');
      expect(calls.last['link'], 'https://example.org/id/$i');
      expect(calls.last['season'], '1');
      expect(calls.last['episode'], '$i');
    }
  });
  test('敏感日志裁剪，跨组件共享缓存可持久化、删除并拒绝超限', () async {
    for (final key in [
      'Token',
      'Authorization',
      'cookie',
      'password',
      'https://example.org/a?x',
    ]) {
      expect(redactWidgetLog('info $key=value'), isNot(contains('value')));
    }
    final dir = await temp();
    final cache = ForwardSharedCache(dir);
    await cache.apply([
      ['a', 'x', 1],
      ['b', 'x', 2],
    ]);
    final reopened = ForwardSharedCache(dir);
    await reopened.read();
    expect(reopened.data['a']['x'], 1);
    await reopened.apply([
      ['a', 'x', null],
    ]);
    await expectLater(
      reopened.apply([
        ['a', 'x', 'x' * 524288],
      ]),
      throwsFormatException,
    );
    await cache.read();
    expect(cache.data, {
      'b': {'x': 2},
    });
  });
  test('失败按次重试、短期缓存失败、强制刷新绕开失败缓存', () async {
    final cache = ForwardResultCache();
    var count = 0;
    Future<dynamic> run(bool force) => cache.execute(
      'test',
      force: force,
      retries: 1,
      seconds: 30,
      run: () async {
        if (++count < 3) {
          throw const FormatException();
        }
        return 'ok';
      },
    );
    await expectLater(run(false), throwsFormatException);
    await expectLater(run(false), throwsFormatException);
    expect(count, 2);
    expect(await run(true), 'ok');
    expect(await run(false), 'ok');
    expect(count, 3);
  });
}
