import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/badges/badge_catalog.dart';
import 'package:cove_player/features/home/forward_widgets.dart';
import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:cove_player/features/library/tmdb_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const removed = CupertinoHomeDataSourceConfiguration.server(
  CupertinoHomeComponentSource.latest,
  serverId: 'old',
);
const current = CupertinoHomeDataSourceConfiguration.server(
  CupertinoHomeComponentSource.latest,
);
const tmdb = CupertinoHomeDataSourceConfiguration.tmdb(
  CupertinoHomeTmdbQuery.movies,
);

CupertinoHomePageConfiguration page(
  String id,
  List<CupertinoHomeDataSourceConfiguration> sources, {
  CupertinoHomeDataSourceConfiguration? carousel,
}) => CupertinoHomePageConfiguration(
  id: id,
  name: id,
  icon: CupertinoHomePageIcon.film,
  carouselEnabled: carousel != null,
  carouselSource: carousel ?? current,
  components: [
    for (final (index, source) in sources.indexed)
      CupertinoHomeComponentConfiguration(
        id: 'item_$index',
        source: source.serverSource,
        view: CupertinoHomeComponentView.poster,
        dataSource: source,
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppPreferences prefs;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    prefs = AppPreferences();
    addTearDown(prefs.dispose);
  });
  test('聚合与三种分类视图保存后保留来源，删除服务器不扩大聚合范围', () async {
    const library = CupertinoHomeDataSourceConfiguration.server(
      CupertinoHomeComponentSource.library,
      serverId: 'old',
      filterId: 'movies',
    );
    const script = CupertinoHomeDataSourceConfiguration(
      provider: CupertinoHomeDataProvider.script,
      widgetId: 'demo',
      functionName: 'list',
      parameters: {'type': 'tv'},
    );
    final aggregate = CupertinoHomeComponentConfiguration(
      id: 'resume',
      source: CupertinoHomeComponentSource.resume,
      view: CupertinoHomeComponentView.resumeAggregate,
      aggregateServerIds: const ['old', 'live'],
    );
    final layout = page('cards', []).copyWith(
      components: [
        aggregate,
        for (final view in CupertinoHomeComponentView.values.where(
          (v) => v.isCategory,
        ))
          CupertinoHomeComponentConfiguration(
            id: view.name,
            source: CupertinoHomeComponentSource.libraries,
            view: view,
            categories: const [
              HomeCategory('电影', library),
              HomeCategory('精选', tmdb, icon: CupertinoHomePageIcon.star),
              HomeCategory('组件', script),
            ],
          ),
      ],
    );
    await prefs.saveCupertinoHomeLayout(layout);
    final saved = prefs.cupertinoHomePages.single;
    expect(saved.components, hasLength(4));
    expect(saved.components.last.categories.first.source.filterId, 'movies');
    await prefs.reconcileHomeReferences(['live', 'other']);
    final cleaned = prefs.cupertinoHomePages.single.components;
    expect(cleaned.first.aggregateServerIds, ['live']);
    for (final component in cleaned.skip(1)) {
      expect(component.categories.map((c) => c.title), ['精选', '组件']);
      expect(component.categories.first.icon, CupertinoHomePageIcon.star);
      expect(component.categories.last.source.parameters['type'], 'tv');
    }
    await prefs.reconcileHomeReferences(['other']);
    expect(prefs.cupertinoHomePages.single.components, hasLength(3));
  });

  test('媒体徽章默认关闭，启用后使用真实规则匹配并响应停用', () {
    final catalog = BadgeCatalog();
    addTearDown(catalog.dispose);
    const sample = PlaybackMediaSource(id: 'sample', label: '4K WEB-DL');
    const url = 'https://example.invalid/demo.json';
    final pack = BadgePack.parse((
      url,
      '{"filters":[{"name":"高清","pattern":"(?i)4k"}]}',
    ));
    catalog.packs[url] = pack;
    expect(catalog.enabled, isFalse);
    expect(catalog.match(sample, null), isEmpty);
    catalog.enabled = true;
    expect(catalog.match(sample, null).single.name, '高清');
    catalog.enabled = false;
    expect(catalog.match(sample, null), isEmpty);
  });

  test('来源页编辑始终按服务器原地保存，重置不影响同 ID 自定义页', () async {
    await prefs.saveCupertinoHomeLayout(page('same', []));
    await prefs.saveCupertinoHomeLayout(
      page('same', [removed]),
      sourceServerId: 'old',
    );
    await prefs.saveCupertinoHomeLayout(
      page('same', [removed, tmdb]),
      sourceServerId: 'old',
    );
    expect(prefs.cupertinoHomePages.single.components, isEmpty);
    expect(prefs.cupertinoSourceHomePages['old']!.components, hasLength(2));
    await prefs.setCupertinoSourceHomePage('old', null);
    expect(prefs.cupertinoSourceHomePages, isEmpty);
    expect(prefs.cupertinoHomePages.single.id, 'same');
  });
  test('服务器删除后切换列表排除克隆页，清理交叉引用并回退首个有效页面', () async {
    await prefs.setCupertinoHomePages([
      page('clone', [removed], carousel: removed),
      page('mixed', [removed, current, tmdb], carousel: removed),
      page('empty', []),
      page('independent', [removed], carousel: tmdb),
    ]);
    for (final id in ['old', 'other']) {
      await prefs.setCupertinoSourceHomePage(id, page(id, [removed, current]));
    }
    await prefs.setCupertinoHomePageSelection(
      const CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.custom,
        id: 'clone',
      ),
    );
    expect(prefs.availableHomePages({'other'}).map((p) => p.id), [
      'mixed',
      'empty',
      'independent',
    ]);
    await prefs.cleanupRemovedServerHomeReferences(
      'old',
      remainingServerIds: ['other'],
    );
    expect(prefs.cupertinoSourceHomePages.keys, ['other']);
    expect(
      prefs
          .cupertinoSourceHomePages['other']!
          .components
          .single
          .dataSource
          .serverId,
      isNull,
    );
    expect(prefs.cupertinoHomePageSelection?.id, 'mixed');
    final mixed = prefs.cupertinoHomePages.first;
    expect(mixed.components, hasLength(2));
    expect(mixed.carouselEnabled, isFalse);
    expect(mixed.carouselSource.serverId, isNull);
    expect(prefs.cupertinoHomePages.last.carouselEnabled, isTrue);
    await prefs.reconcileHomeReferences(['other']);
    expect(prefs.cupertinoHomePages.first, same(mixed));
  });
  test('启动恢复清理历史来源并依次回退到剩余服务器、空选择', () async {
    await prefs.setCupertinoHomePages([
      page('clone', [removed]),
    ]);
    await prefs.setCupertinoSourceHomePage('old', page('old', [removed]));
    await prefs.setCupertinoHomePageSelection(
      const CupertinoHomePageSelection(
        type: CupertinoHomePageSelectionType.server,
        id: 'old',
      ),
    );
    await prefs.reconcileHomeReferences(['live']);
    expect(prefs.cupertinoHomePages, isEmpty);
    expect(prefs.cupertinoSourceHomePages, isEmpty);
    expect(prefs.cupertinoHomePageSelection?.id, 'live');
    await prefs.cleanupRemovedServerHomeReferences(
      'live',
      remainingServerIds: [],
    );
    expect(prefs.cupertinoHomePageSelection, isNull);
  });
  test('脚本试跑记录限长、脱敏、失败与清空，禁用即从选择器移除并失效缓存', () async {
    final directory = await Directory('build').createTemp('home_widget_');
    addTearDown(() => directory.delete(recursive: true));
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final store = ForwardWidgets(directory: directory);
    addTearDown(store.dispose);
    final client = TmdbClient(token: '', preferences: prefs);
    addTearDown(client.dispose);
    const channel = MethodChannel('cove/forward/external');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var fail = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      final job = jsonDecode(call.arguments);
      if (job['fn'] == null) {
        return '{"data":{"id":"sample","title":"示例","modules":[{"functionName":"movies"}]}}';
      }
      return fail ? '{"error":"failed"}' : '{"data":[{"title":"示例"}]}';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await store.install('sample');
    expect(store.enabledEntries.single['meta']['id'], 'sample');
    const source = CupertinoHomeDataSourceConfiguration(
      provider: CupertinoHomeDataProvider.script,
      widgetId: 'sample',
      functionName: 'movies',
      parameters: {'token': 'sensitive-value', 'language': 'zh'},
    );
    for (var i = 0; i < 51; i++) {
      await store.load(source, client, force: true);
    }
    final logs = store.logs('sample');
    expect(logs, hasLength(50));
    expect(logs.first, contains('命中 1 条'));
    expect(logs.first, contains('language=zh'));
    expect(logs.first, isNot(contains('sensitive-value')));
    fail = true;
    await expectLater(
      store.load(source, client, force: true),
      throwsFormatException,
    );
    expect(store.logs('sample').first, contains('失败'));
    await store.change('sample', enabled: false);
    expect(store.enabledEntries, isEmpty);
    expect(store.entries, hasLength(1));
    await expectLater(
      store.load(source, client, force: false),
      throwsFormatException,
    );
    store.clearLogs('sample');
    expect(store.logs('sample'), isEmpty);
  });
}
