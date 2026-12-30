import 'dart:async';
import 'dart:io';

import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/scraped_library/scraped_library_pages.dart';
import 'package:cove_player/features/scraped_library/scraped_work_detail_page.dart';
import 'package:cove_player/features/scraped_library/scraped_library_models.dart';
import 'package:cove_player/features/scraped_library/scraped_library_store.dart';
import 'package:cove_player/features/scraped_library/scraped_wall_controller.dart';
import 'package:cove_player/features/scraped_library/scraped_wall_query.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show MaterialApp;
import 'package:flutter/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ScrapedLibraryStore store;
  Future<void> seed(String library, int count) async {
    final config = ScrapedLibraryConfig(
      id: library,
      name: library,
      sourceKind: ScrapedSourceKind.local,
      rootPath: root.path,
    );
    await store.save(config);
    final date = DateTime(2025);
    final works = List.generate(
      count,
      (i) => ScrapedWork(
        id: '$library-$i',
        libraryId: library,
        title: '影片 $i',
        originalTitle: i == 2 ? "Été 100%_d'été" : null,
        kind: i.isEven ? ScrapedKind.movie : ScrapedKind.series,
        year: 2000 + i,
        rating: i == 1 ? 9.8 : null,
        matchStatus: MatchStatus.matched,
        addedAt: date,
        updatedAt: date,
      ),
    );
    await store.apply(
      config,
      works: works,
      files: [
        for (final work in works)
          ScrapedMediaFile(
            id: 'file-${work.id}',
            libraryId: library,
            folderPath: '',
            sourcePath: work.id,
            fileName: work.id,
            workId: work.id,
            fileSize: 100,
            matchStatus: work.matchStatus,
          ),
      ],
    );
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wall-test-');
    store = ScrapedLibraryStore(await MediaDatabase.open(root));
    await seed('a', 108);
    await seed('b', 3);
  });
  tearDown(() async {
    await store.db.close();
    await root.delete(recursive: true);
  });

  testWidgets('海报墙首屏按需创建，滚动到底读取末页，搜索后回到顶部', (tester) async {
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => root.path,
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = AppPreferences();
    addTearDown(prefs.dispose);
    await tester.pumpWidget(MaterialApp(home: ScrapedLibraryPage(null, prefs)));
    Future<void> pumpStore() async {
      for (var i = 0; i < 50; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 20));
        if (find.byType(CupertinoActivityIndicator).evaluate().isEmpty) return;
      }
    }

    await pumpStore();
    expect(
      find.byType(ScrapedArtwork).evaluate().length,
      inExclusiveRange(0, 54),
    );
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    for (
      var i = 0;
      i < 10 && find.byKey(const ValueKey('poster-b-2')).evaluate().isEmpty;
      i++
    ) {
      scroll.jumpTo(scroll.maxScrollExtent);
      await tester.pump();
      await pumpStore();
    }
    expect(find.byKey(const ValueKey('poster-b-2')), findsOneWidget);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoSearchTextField), '影片 107');
    await tester.pump(const Duration(milliseconds: 200));
    await pumpStore();
    expect(find.byType(ScrapedArtwork), findsOneWidget);
    expect(find.text('影片 107'), findsNWidgets(2));
    await tester.tap(find.text('电影'));
    await tester.pump();
    await pumpStore();
    expect(find.text('暂无影片'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('相同添加时间跨页保持稳定，整页结束无需空请求', () async {
    const query = ScrapedWallQuery(libraryId: 'a');
    final first = await store.wallPage(query, offset: 0);
    final second = await store.wallPage(query, offset: 54);
    expect(first.hasMore, isTrue);
    expect(first.works, hasLength(54));
    expect(second.hasMore, isFalse);
    expect(
      [...first.works, ...second.works].map((w) => w.id),
      List.generate(108, (i) => 'a-$i')..sort(),
    );
  });
  test('全库原名支持非 ASCII 大小写、引号与字面通配符，组合筛选后再分页', () async {
    final matches = await store.wallPage(
      const ScrapedWallQuery(term: " été 100%_D'ÉTÉ "),
      offset: 0,
    );
    expect(matches.works.map((w) => w.id), ['a-2', 'b-2']);
    final wildcard = await store.wallPage(
      const ScrapedWallQuery(term: '%_'),
      offset: 0,
    );
    expect(wildcard.works, hasLength(2));
    final recent = await store.wallPage(
      const ScrapedWallQuery(
        libraryId: 'a',
        kind: ScrapedKind.series,
        term: '影片 1',
        sort: ScrapedWallSort.year,
      ),
      offset: 1,
      limit: 2,
    );
    expect(recent.works.map((w) => w.id), ['a-105', 'a-103']);
    final rated = await store.wallPage(
      const ScrapedWallQuery(sort: ScrapedWallSort.rating),
      offset: 0,
      limit: 2,
    );
    expect(rated.works.map((w) => w.id), ['a-1', 'b-1']);
    final titles = await store.wallPage(
      const ScrapedWallQuery(libraryId: 'a', sort: ScrapedWallSort.title),
      offset: 2,
      limit: 1,
    );
    expect(titles.works.single.title, '影片 10');
  });
  test('翻页失败保留首屏，重试后更新索引保留已浏览深度', () async {
    var fail = false;
    final wall = ScrapedWallController(
      const ScrapedWallQuery(),
      openStore: () async {
        if (fail) throw StateError('读取失败');
        return store;
      },
    );
    addTearDown(wall.dispose);
    await wall.refresh();
    fail = true;
    await wall.loadMore();
    expect(wall.error, isStateError);
    expect(wall.works, hasLength(54));
    fail = false;
    await wall.retry();
    expect(wall.works, hasLength(108));
    expect(wall.hasMore, isTrue);
    final updated = Completer<void>();
    wall.addListener(() {
      if (!wall.loading) updated.complete();
    });
    await store.remove('b');
    await updated.future;
    expect(wall.hasMore, isFalse);
    expect(wall.works, hasLength(108));
  });
  test('搜索切换忽略旧查询失败，离开页面后丢弃在途结果', () async {
    final pending = Completer<ScrapedLibraryStore>();
    var opening = pending.future;
    final wall = ScrapedWallController(
      const ScrapedWallQuery(),
      openStore: () => opening,
    );
    final first = wall.refresh();
    opening = Future.value(store);
    final changed = Completer<void>();
    wall.addListener(() {
      if (!wall.loading) changed.complete();
    });
    wall.changeQuery(const ScrapedWallQuery(term: '影片 107'), debounce: true);
    await changed.future;
    pending.completeError(StateError('旧请求'));
    await first;
    expect(wall.error, isNull);
    expect(wall.works.single.id, 'a-107');
    final last = wall.refresh();
    wall.dispose();
    await last;
  });
}
