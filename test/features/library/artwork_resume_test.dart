import 'dart:io';

import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/cupertino_home_components.dart';
import 'package:cove_player/features/library/cupertino_artwork_viewer.dart';
import 'package:cove_player/features/library/cupertino_detail_components.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_image_request.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('相对观看时间使用本地日期并处理跨月跨年', () {
    const zh = CoveLocalizations(Locale('zh'));
    const en = CoveLocalizations(Locale('en'));
    final now = DateTime(2026, 3, 2, 12);
    String? label(DateTime? at) => resumeLastPlayedLabel(zh, at, now: now);
    expect(label(null), isNull);
    expect(label(now.subtract(const Duration(seconds: 59))), '刚刚');
    expect(label(now.subtract(const Duration(minutes: 1))), '1 分钟前');
    expect(label(now.subtract(const Duration(minutes: 59))), '59 分钟前');
    expect(label(now.subtract(const Duration(hours: 23))), '23 小时前');
    expect(label(DateTime(2026, 3, 1, 12)), '昨天');
    expect(label(DateTime(2026, 2, 28)), '2 天前');
    expect(label(DateTime(2026, 2, 23)), '2月23日');
    expect(label(DateTime(2025, 12, 31)), '2025/12/31');
    expect(
      resumeLastPlayedLabel(en, DateTime(2026, 3, 2, 10), now: now),
      '2 hr ago',
    );
  });
  test('多张背景图经快照保留索引和原图鉴权', () {
    final json = <String, dynamic>{
      'Id': 'movie',
      'Type': 'Movie',
      'Name': '电影',
      'BackdropImageTags': ['a', 'b'],
      'ParentBackdropImageTags': ['c', 'd'],
    };
    final detail = MediaDetail.fromJson(json, []);
    final item = MediaDetail.fromSnapshotJson(detail.toSnapshotJson());
    expect(item.backdropImageTag, 'a');
    expect(item.backdropImageTags, ['a', 'b']);
    expect(item.parentBackdropImageTags, ['c', 'd']);
    const server = Server(
      id: 's',
      kind: ServerKind.emby,
      url: 'https://media.example.org',
      token: '',
      userId: 'u',
      userName: '',
      deviceId: 'd',
      serverName: 'server',
    );
    final image = MediaImageRequest.backdrop(
      server,
      item,
      index: 1,
      role: MediaImageRole.detailHero,
      quality: ImageQuality.standard,
    );
    expect(image.uri.path, '/Items/movie/Images/Backdrop/1');
    expect(image.uri.queryParameters['tag'], 'b');
    expect(image.cacheKey, contains('idx:1'));
    expect(
      image.original.uri.queryParameters.containsKey('maxHeight'),
      isFalse,
    );
    expect(image.original.headers, image.headers);
    expect(image.original.cacheKey, isNot(image.cacheKey));
  });
  testWidgets('窄屏继续观看保留单条进度和续播点击', (tester) async {
    var resumed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Center(
            child: SizedBox(
              width: 194,
              height: 109,
              child: Stack(
                children: [
                  CoveResumeTime(
                    item: MediaItem(
                      id: 'm',
                      type: 'Movie',
                      name: 'movie',
                      isFolder: false,
                      resumeTicks: 39120000000,
                      runtimeTicks: 70000000000,
                      lastPlayedAt: DateTime.now().subtract(
                        const Duration(minutes: 59),
                      ),
                    ),
                    onResume: () => resumed = true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('1:05:12'), findsOneWidget);
    expect(find.text('59 分钟前'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.text('1:05:12'));
    expect(resumed, isTrue);
  });
  for (final brightness in Brightness.values) {
    testWidgets('详情胶囊滚动浮现并回顶 $brightness', (tester) async {
      final controller = CupertinoDetailScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: CupertinoDetailShell(
            controller: controller,
            title: '剧名',
            hasImage: false,
            pastArtwork: true,
            artwork: null,
            navigationThumbnail: const Icon(Icons.image),
            identity: (_) => SizedBox(key: controller.identityKey, height: 80),
            body: (_) => const SizedBox(height: 1800),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(CupertinoIcons.search), findsNothing);
      expect(find.byIcon(CupertinoIcons.ellipsis), findsOneWidget);
      controller.jumpTo(600);
      await tester.pumpAndSettle();
      expect(controller.titleProgress, 1);
      expect(find.byIcon(Icons.image).hitTestable(), findsOneWidget);
      await tester.tap(find.text('剧名'));
      await tester.pumpAndSettle();
      expect(controller.offset, 0);
    });
  }
  testWidgets('Windows 另存为保留原始 WebP 字节且取消不写入', (tester) async {
    const channel = MethodChannel('plugins.flutter.io/file_selector');
    final messenger = tester.binding.defaultBinaryMessenger;
    final dir = Directory.systemTemp.createTempSync('cove_art_save_');
    final output = File('${dir.path}/poster.webp');
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      dir.deleteSync(recursive: true);
    });
    final bytes = Uint8List.fromList([
      82,
      73,
      70,
      70,
      4,
      0,
      0,
      0,
      87,
      69,
      66,
      80,
    ]);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getSavePath');
      expect(call.arguments['suggestedName'], 'poster.webp');
      return null;
    });
    expect(await saveArtworkBytes(bytes, 'poster'), isNull);
    expect(output.existsSync(), isFalse);
    messenger.setMockMethodCallHandler(channel, (_) async => output.path);
    final saved = await tester.runAsync(
      () => saveArtworkBytes(bytes, 'poster'),
    );
    expect(saved, output.path);
    expect(output.readAsBytesSync(), bytes);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  testWidgets('艺术图横滑、页码和原始字节保存', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel(CovePlatformChannels.media3Control);
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final dir = Directory.systemTemp.createTempSync('cove_artwork_');
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(channel, null);
      dir.deleteSync(recursive: true);
    });
    MethodCall? saved;
    messenger.setMockMethodCallHandler(channel, (call) async {
      saved = call;
      return {'uri': 'content://media/1'};
    });
    final bytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 1]);
    expect(await saveArtworkBytes(bytes, 'a/b'), 'content://media/1');
    expect(saved!.method, 'saveGalleryImage');
    expect(saved!.arguments['bytes'], bytes);
    expect(saved!.arguments['fileName'], 'a_b.png');
    Widget page(int count) => MaterialApp(
      home: CoveArtworkViewerPage(
        key: ValueKey(count),
        images: List.generate(
          count,
          (i) => ArtworkViewerEntry(
            uri: Uri.parse('https://example.org/$i.jpg'),
            suggestedFileName: 'a$i',
          ),
        ),
        initialIndex: 0,
      ),
    );
    await tester.pumpWidget(page(3));
    expect(find.byType(AnimatedContainer), findsNWidgets(3));
    await tester.fling(find.byType(PageView), const Offset(-700, 0), 1500);
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 1);
    final center = tester.getCenter(find.byType(PageView));
    for (final expected in [2.0, 1.0]) {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 70));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<InteractiveViewer>(
              find.byType(InteractiveViewer).hitTestable().first,
            )
            .transformationController!
            .value
            .getMaxScaleOnAxis(),
        expected,
      );
    }
    await tester.pumpWidget(page(12));
    expect(find.text('1 / 12'), findsOneWidget);
  });
}
