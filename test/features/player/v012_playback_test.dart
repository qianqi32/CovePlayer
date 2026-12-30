import 'dart:convert';
import 'dart:io';

import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/config/cove_app_config.dart';
import 'package:cove_player/features/home/cupertino_home_components.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/home/cupertino_search_page.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:cove_player/features/player/offline_playback_progress.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/player_page.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:cove_player/player/media3_video.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const server = Server(
  id: 's',
  kind: ServerKind.emby,
  url: 'https://one.invalid',
  token: 'test',
  userId: 'u',
  userName: 'user',
  deviceId: 'test',
  manualRoutes: [
    ServerRoutePreference(name: '备用', url: 'https://backup.invalid'),
  ],
  verifiedRouteUrls: ['https://backup.invalid'],
);

class _PublicSession extends Fake implements SessionController {
  @override
  List<Server> get servers => const [];
}

class _Session extends Fake implements SessionController {
  @override
  List<Server> get servers => [
    server,
    const Server(
      id: 'second',
      url: 'https://two.invalid',
      kind: ServerKind.emby,
      token: 'test',
      userId: 'u',
      userName: 'user',
      deviceId: 'test',
    ),
  ];
}

Widget app(AppPreferences prefs, Widget child) => AppDisplayLayoutScope(
  media: MediaBrowseLayout.fromPreferences(prefs),
  imageQuality: ImageQuality.standard,
  child: MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: CoveLocalizations.supportedLocales,
    localizationsDelegates: const [
      CoveLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  ),
);

class _QueueSource extends Fake implements MediaSource {
  final saved = <String, MediaPlaybackProgress>{};
  final resolved = <String>[];
  @override
  MediaSourceDescriptor get descriptor => const MediaSourceDescriptor(
    id: 'files',
    name: 'Files',
    kind: MediaSourceKind.remote,
  );
  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    resolved.add(resource.resourceId);
    return MediaPlayback(
      resource: resource,
      uri: Uri.https('media.invalid', resource.resourceId),
      method: MediaPlaybackMethod.direct,
    );
  }

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {
    saved[resource.resourceId] = progress;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late Directory root;
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('v012_player_');
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => root.path,
    );
    FlutterSecureStorage.setMockInitialValues({});
    await OfflinePlaybackProgress.shared.hasPending(server, 'item');
  });
  tearDownAll(() async {
    await (await MediaDatabase.open(root)).close();
    if (await root.exists()) await root.delete(recursive: true);
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    calls.clear();
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => call.method == 'create' ? 1 : null,
    );
    messenger.setMockMethodCallHandler(Media3Video.control, (call) async {
      calls.add(call);
      return call.method == 'duration' ? 120000 : null;
    });
    messenger.setMockMethodCallHandler(
      MethodChannel(Media3Video.events.name),
      (_) async => null,
    );
  });
  testWidgets('跨服重试保留成功的空结果，仅请求失败的服务器', (tester) async {
    final prefs = AppPreferences();
    final hosts = <String>[];
    final client = MockClient((request) async {
      hosts.add(request.url.host);
      if (request.url.host == 'two.invalid' &&
          hosts.where((host) => host == 'two.invalid').length == 1) {
        return http.Response('', 403);
      }
      return http.Response('{"Items":[],"TotalRecordCount":0}', 200);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      app(
        prefs,
        CupertinoSearchPage(
          preferences: prefs,
          session: _Session(),
          initialQuery: 'sample',
          client: client,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(hosts, unorderedEquals(['one.invalid', 'two.invalid']));
    await tester.tap(find.text('重试').first);
    await tester.pump();
    expect(hosts.last, 'two.invalid');
    expect(hosts, hasLength(3));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
  testWidgets('TMDB 重试成功后复用已有空结果', (tester) async {
    final prefs = AppPreferences(
      config: const CoveAppConfig(tmdbReadAccessToken: 'test'),
    );
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return requests == 1
          ? http.Response('', 403)
          : http.Response('{"results":[]}', 200);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      app(
        prefs,
        CupertinoSearchPage(
          preferences: prefs,
          session: _PublicSession(),
          initialQuery: 'sample',
          client: client,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final retry = tester
        .widget<CoveCupertinoStatus>(find.byType(CoveCupertinoStatus).first)
        .onRetry!;
    retry();
    await tester.pump();
    expect(requests, 2);
    retry();
    await tester.pump();
    expect(requests, 2);
    await tester.pumpWidget(const SizedBox());
  });
  Future<void> event(WidgetTester tester, String type, [Object? value]) async {
    final view = tester.widget<Media3Video>(find.byType(Media3Video));
    await messenger.handlePlatformMessage(
      Media3Video.events.name,
      const StandardMethodCodec().encodeSuccessEnvelope({
        'sessionId': view.sessionId,
        'type': type,
        'value': value,
        if (type == 'playbackInfo') ...{
          'durationMs': 3600000,
          'positionMs': value,
          'canSeek': true,
        },
        if (type == 'error') 'category': 'unknown',
      }),
      (_) {},
    );
    await tester.pump();
  }

  Future<_QueueSource> startQueue(WidgetTester tester) async {
    tester.view.physicalSize = const Size(920, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = _QueueSource();
    final prefs = AppPreferences();
    final items = [
      for (final id in ['one', 'two'])
        MediaResource(
          ref: MediaResourceRef(sourceId: 'files', resourceId: id),
          title: id,
          kind: MediaResourceKind.video,
          duration: const Duration(hours: 1),
        ),
    ];
    await tester.pumpWidget(
      app(
        prefs,
        PlayerPage.local(
          session: LocalPlaybackSession(
            source: source,
            resource: items.first,
            playback: await source.resolvePlayback(items.first.ref),
            queue: MediaQueue(items: items, currentIndex: 0),
          ),
          preferences: prefs,
          explicitQueue: true,
          engine: PlayerEnginePreference.exoPlayer,
        ),
      ),
    );
    await tester.pump();
    await event(tester, 'firstFrame');
    await event(tester, 'state', 'ready');
    await event(tester, 'playing', true);
    await event(tester, 'playbackInfo', 1000);
    return source;
  }

  Slider timeline(WidgetTester tester) => tester
      .widgetList<Slider>(find.byType(Slider))
      .firstWhere((slider) => slider.max == 3600000);

  testWidgets('本地队列拖动至 35 分钟立即切集，进度归属第一集', (tester) async {
    final source = await startQueue(tester);
    timeline(tester).onChangeEnd!(2100000);
    await tester.pump();
    expect(source.saved['one']?.position, const Duration(minutes: 35));
    source.saved.clear();
    await tester.tap(find.byTooltip('下一集'));
    await tester.pump();
    expect(source.resolved, ['one', 'two']);
    expect(source.saved['one']?.position, const Duration(minutes: 35));
    expect(source.saved['two'], isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('系统拒绝 Media3 画中画时恢复控制层并提示失败', (tester) async {
    await startQueue(tester);
    messenger.setMockMethodCallHandler(Media3Video.control, (call) async {
      calls.add(call);
      if (call.method == 'enterPip') {
        throw PlatformException(code: 'pip_unavailable');
      }
      return null;
    });
    await tester.tap(find.byTooltip('画中画'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(calls.where((call) => call.method == 'enterPip'), hasLength(1));
    expect(find.text('无法进入画中画'), findsWidgets);
    expect(find.byTooltip('下一集').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 1));
  });

  for (final keyboard in [false, true]) {
    testWidgets('完播倒计时期间${keyboard ? "键盘回退" : "拖动进度条"}取消自动切集', (tester) async {
      final source = await startQueue(tester);
      await event(tester, 'playbackInfo', 3600000);
      await event(tester, 'state', 'completed');
      final countdown = find.textContaining('即将播放下一集');
      expect(countdown, findsOneWidget);
      if (keyboard) {
        tester
            .widgetList<Focus>(find.byType(Focus))
            .firstWhere(
              (focus) => focus.focusNode != null && focus.onKeyEvent != null,
            )
            .focusNode!
            .requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      } else {
        timeline(tester).onChangeStart!(3600000);
      }
      await tester.pump();
      expect(countdown, findsNothing);
      await tester.pump(const Duration(seconds: 9));
      expect(source.resolved, ['one']);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 1));
    });
  }

  Future<void> start(
    WidgetTester tester, {
    bool offline = false,
    bool automatic = true,
    bool season = false,
  }) async {
    tester.view.physicalSize = const Size(920, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prefs = AppPreferences()..setPrivatePlayback(true);
    await prefs.setIntroSkipPolicy(
      automatic ? SegmentSkipPolicy.automatic : SegmentSkipPolicy.showButton,
    );
    await prefs.setOutroSkipPolicy(SegmentSkipPolicy.showButton);
    if (season) {
      final key =
          'season-${base64Url.encode(utf8.encode(jsonEncode(['u', 'show', 'season'])))}';
      await prefs.setManualSkipMarker(
        's',
        key,
        introStartMs: 5000,
        introEndMs: 18000,
      );
    }
    final uri = Uri.parse('https://one.invalid/video');
    await tester.pumpWidget(
      app(
        prefs,
        PlayerPage(
          source: PlayerSource(url: uri, title: 'sample', offlineOnly: offline),
          server: server,
          preferences: prefs,
          playbackPreferences: prefs.playbackPreferences(),
          engine: PlayerEnginePreference.exoPlayer,
          initialDanmakuEnabled: false,
          mediaItem: season
              ? const MediaItem(
                  id: 'item',
                  name: 'episode',
                  type: 'Episode',
                  isFolder: false,
                  seasonId: 'season',
                  seriesId: 'show',
                )
              : const MediaItem(
                  id: 'item',
                  name: 'sample',
                  type: 'Movie',
                  isFolder: false,
                ),
          target: PlaybackTarget(
            itemId: 'item',
            mediaSourceId: 'a',
            playSessionId: 'session',
            playMethod: 'DirectPlay',
            source: uri,
            externalSubtitles: const [],
            mediaDuration: const Duration(minutes: 2),
            resumePosition: Duration.zero,
            mediaSources: const [
              PlaybackMediaSource(id: 'a', label: 'A'),
              PlaybackMediaSource(id: 'b', label: 'B'),
            ],
            mediaSegments: const [
              MediaSegment(
                type: 'Intro',
                start: Duration(seconds: 10),
                end: Duration(seconds: 30),
              ),
              MediaSegment(
                type: 'Outro',
                start: Duration(seconds: 100),
                end: Duration(seconds: 120),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 501));
    await tester.pump();
    await event(tester, 'firstFrame');
    await event(tester, 'state', 'ready');
    await event(tester, 'playing', true);
    expect(
      tester.widget<Media3Video>(find.byType(Media3Video)).reportContext,
      isNull,
    );
  }

  List<int> seeks() => [
    for (final call in calls)
      if (call.method == 'seekTo') call.arguments['positionMs'] as int,
  ];
  testWidgets('无痕自动跳过、撤销后不重复跳过，离线进度无待上报项', (tester) async {
    await start(tester, offline: true);
    await event(tester, 'position', 10000);
    expect(seeks(), [30000]);
    expect(find.textContaining('已跳过片头 · 撤销  5s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.textContaining('撤销  4s'));
    await tester.pump();
    await event(tester, 'position', 10000);
    await event(tester, 'position', 11000);
    expect(seeks(), [30000, 10000]);
    expect(find.textContaining('撤销'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(
      await tester.runAsync(
        () => OfflinePlaybackProgress.shared.hasPending(server, 'item'),
      ),
      isFalse,
    );
  });
  testWidgets('无痕手动跳过片尾，收到完播事件后仍可撤销', (tester) async {
    await start(tester, automatic: false);
    await event(tester, 'position', 101000);
    await tester.tap(find.text('跳过片尾'));
    await tester.pump();
    await event(tester, 'state', 'completed');
    await tester.tap(find.textContaining('已跳过片尾 · 撤销'));
    await tester.pump();
    expect(seeks(), [120000, 101000]);
    expect(calls.map((c) => c.method), contains('play'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
  testWidgets('整季手动标记优先于服务器片头，撤销恢复到原位置', (tester) async {
    await start(tester, season: true);
    await event(tester, 'position', 7000);
    expect(seeks(), [18000]);
    await tester.tap(find.textContaining('已跳过片头 · 撤销'));
    await tester.pump();
    expect(seeks(), [18000, 7000]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
  testWidgets('无痕会话完播并主动退出时跳过第三方上报', (tester) async {
    await start(tester);
    await event(tester, 'position', 120000);
    await event(tester, 'state', 'completed');
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(calls.map((call) => call.method), contains('stop'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
  testWidgets('五秒后关闭撤销提示，播放失败可选线路、版本和内核', (tester) async {
    await start(tester);
    await event(tester, 'position', 13000);
    expect(find.textContaining('撤销'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.textContaining('撤销'), findsNothing);
    await event(tester, 'error');
    for (final label in ['切换线路', '切换版本', '切换内核']) {
      expect(find.text(label), findsWidgets);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
}
