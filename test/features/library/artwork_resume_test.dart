import 'dart:io';

import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/cupertino_home_components.dart';
import 'package:cove_player/features/library/cupertino_artwork_viewer.dart';
import 'package:cove_player/features/library/cupertino_detail_components.dart';
import 'package:cove_player/features/library/media_detail_page.dart';
import 'package:cove_player/features/library/media_image_request.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:cove_player/ui/cove_poster_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const logoServer = Server(
    id: 'logo-server',
    kind: ServerKind.emby,
    url: 'https://images.example.org',
    token: '',
    userId: 'u',
    userName: '',
    deviceId: 'd',
  );
  test('继续观看兼容四个日期来源，父级 Logo 与快照往返', () {
    const iso = '2026-03-11T12:13:14.1234567Z';
    for (final source in [
      {
        'UserData': {'LastPlayedDate': iso},
      },
      {
        'UserData': {'LastPlayedDate': '', 'DatePlayed': iso},
      },
      {'LastPlayedDate': iso},
      {'DatePlayed': iso},
    ]) {
      final data = <String, dynamic>{
        'Id': 'ep',
        'Type': 'Episode',
        'SeriesId': 'series',
        'ParentLogoItemId': 'parent',
        'ParentLogoImageTag': 'logo',
        ...source,
      };
      final item = MediaItem.fromJson(data);
      final detail = MediaDetail.fromJson(data, []);
      for (final row in [
        MediaItem.fromSnapshotJson(item.toItemSnapshotJson()),
        MediaDetail.fromSnapshotJson(detail.toSnapshotJson()),
        item.withSeriesIds({}),
      ]) {
        expect(
          row.lastPlayedAt,
          DateTime.utc(2026, 3, 11, 12, 13, 14, 123, 456),
        );
        expect(row.parentLogoItemId, 'parent');
        expect(row.parentLogoImageTag, 'logo');
        expect(
          MediaImageRequest.bestLogo(
            logoServer,
            row,
            quality: ImageQuality.standard,
          )!.uri.path,
          '/Items/parent/Images/Logo',
        );
      }
      final own = MediaItem.fromJson({
        ...data,
        'ImageTags': {'Logo': 'own'},
      });
      expect(
        MediaImageRequest.bestLogo(
          logoServer,
          own,
          quality: ImageQuality.standard,
        )!.uri.path,
        '/Items/ep/Images/Logo',
      );
    }
  });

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
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final dir = Directory.systemTemp.createTempSync('cove_resume_');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => dir.path,
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        paths,
        null,
      );
      dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: AppDisplayLayoutScope(
          media: const MediaBrowseLayout(
            posterWidth: 120,
            railHeight: 230,
            railSpacing: 12,
            gridMainAxisSpacing: 18,
            gridCrossAxisSpacing: 12,
            posterSize: PosterSize.standard,
          ),
          imageQuality: ImageQuality.standard,
          child: MediaQuery(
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
                      server: logoServer,
                      item: MediaItem(
                        id: 'm',
                        seriesId: 'show',
                        parentLogoImageTag: 'logo',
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
      ),
    );
    expect(find.text('1:05:12'), findsOneWidget);
    expect(find.text('59 分钟前'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    final bar = find.byType(LinearProgressIndicator);
    final logo = find.byType(CovePosterImage);
    expect(tester.getSize(bar).width, inInclusiveRange(44, 62));
    expect(tester.getSize(bar).height, 4.5);
    expect(
      tester.getTopLeft(find.text('59 分钟前')).dx,
      greaterThan(tester.getTopRight(find.text('1:05:12')).dx),
    );
    expect(
      tester.widget<CovePosterImage>(logo).imageUrl,
      contains('/Items/show/Images/Logo'),
    );
    expect(tester.widget<CovePosterImage>(logo).fit, BoxFit.contain);
    expect(tester.getSize(logo).height, 28);
    expect(tester.getBottomLeft(logo).dy, lessThan(tester.getTopLeft(bar).dy));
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
