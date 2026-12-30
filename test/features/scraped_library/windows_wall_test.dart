import 'dart:io';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/scraped_library/scraped_library_models.dart';
import 'package:cove_player/features/scraped_library/scraped_library_pages.dart';
import 'package:cove_player/features/scraped_library/scraped_library_store.dart';
import 'package:cove_player/features/scraped_library/scraped_work_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late ScrapedLibraryStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('cove-wall-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => root.path,
        );
    store = await ScrapedLibraryStore.open();
    final config = ScrapedLibraryConfig(
      id: 'local',
      name: '测试库',
      rootPath: root.path,
      sourceKind: ScrapedSourceKind.local,
      autoUpdateOnOpen: false,
    );
    await store.save(config);
    await store.apply(
      config,
      works: [
        ScrapedWork(
          id: 'film',
          libraryId: 'local',
          title: '海岸',
          kind: ScrapedKind.movie,
          year: 2026,
          rating: 8.2,
          matchStatus: MatchStatus.matched,
          addedAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
      ],
      files: [
        for (final id in ['a', 'b'])
          ScrapedMediaFile(
            id: id,
            libraryId: 'local',
            folderPath: '',
            sourcePath: id,
            fileName: '$id.mkv',
            workId: 'film',
            fileSize: 10,
            matchStatus: MatchStatus.matched,
          ),
      ],
    );
  });
  tearDown(() async {
    await store.db.close();
    await root.delete(recursive: true);
  });
  testWidgets('Windows 窄窗口海报墙筛选、进入多版本详情再返回', (tester) async {
    tester.view.physicalSize = const Size(980, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = AppPreferences();
    addTearDown(prefs.dispose);
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 60 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(finder, findsWidgets);
    }

    await tester.pumpWidget(
      MaterialApp(home: ScrapedLibraryPage(null, prefs, showLibraries: true)),
    );
    final poster = find.byKey(const ValueKey('poster-film'));
    await waitFor(poster);
    expect(find.text('★ 8.2'), findsOneWidget);
    await tester.tap(find.text('剧集'));
    await waitFor(find.text('暂无影片'));
    await tester.tap(find.text('全部'));
    await waitFor(poster);
    await tester.tap(poster);
    await waitFor(find.text('b.mkv'));
    await tester.pumpAndSettle();
    expect(find.byType(ScrapedWorkDetailPage), findsOneWidget);
    await tester.tap(find.text('b.mkv').first);
    await tester.pumpAndSettle();
    expect(find.text('b.mkv'), findsNWidgets(2));
    expect(find.text('开始播放'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(poster, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
