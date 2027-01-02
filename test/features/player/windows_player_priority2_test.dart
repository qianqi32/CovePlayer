import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/app/windows_window_controls.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/player_page.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/player/mdk_video.dart';
import 'package:cove_player/player/playback_video_state.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestMdkController extends MdkVideoController {
  _TestMdkController() : super.base() {
    textureId.value = 1;
  }

  final seeks = <Duration>[];

  @override
  bool get usesFlutterSubtitleOverlay => false;

  @override
  PlayerCapabilities get capabilities => const PlayerCapabilities(
    supportsFrameStep: true,
    supportsExternalAudio: true,
    supportsVolume: true,
  );

  @override
  Future<void> seek(Duration position) async => seeks.add(position);

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _RefreshingSource extends Fake implements MediaSource {
  var requests = 0;

  @override
  MediaSourceDescriptor get descriptor => const MediaSourceDescriptor(
    id: 'files',
    name: 'Files',
    kind: MediaSourceKind.remote,
  );

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) async {
    requests++;
    return MediaPlayback(
      resource: resource,
      uri: Uri.https('files.invalid', 'clip-$requests.mp4'),
      method: MediaPlaybackMethod.direct,
    );
  }
}

class _DrawerPreferences extends AppPreferences {
  @override
  PlaybackFallbackEngine get playbackFallbackEngine =>
      PlaybackFallbackEngine.off;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('原生文件地址 404 后重新解析一次，410 后展示手动重试', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final prefs = _DrawerPreferences();
      final source = _RefreshingSource();
      const item = MediaResource(
        ref: MediaResourceRef(sourceId: 'files', resourceId: 'clip'),
        title: '样片',
        kind: MediaResourceKind.video,
      );
      await tester.pumpWidget(
        CoveDesignSystemScope(
          style: CoveInterfaceStyle.fluent,
          child: AppDisplayLayoutScope(
            media: MediaBrowseLayout.fromPreferences(prefs),
            imageQuality: ImageQuality.standard,
            child: MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: const [
                CoveLocalizations.delegate,
                fluent.FluentLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: CoveLocalizations.supportedLocales,
              home: PlayerPage.local(
                preferences: prefs,
                engine: PlayerEnginePreference.mdk,
                mdkControllerFactory: _TestMdkController.new,
                session: LocalPlaybackSession(
                  source: source,
                  resource: item,
                  playback: await source.resolvePlayback(item.ref),
                  queue: const MediaQueue(items: [item], currentIndex: 0),
                ),
              ),
            ),
          ),
        ),
      );
      MdkVideo video() => tester.widget<MdkVideo>(find.byType(MdkVideo));
      video().onError('HTTP 404');
      await tester.pump();
      await tester.pump();
      expect(video().source.url.path, '/clip-2.mp4');
      video().onError('HTTP 410');
      await tester.pump();
      await tester.pump();
      expect(source.requests, 2);
      expect(find.text('重试播放'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(minutes: 1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'Windows PlayerPage supports frosted side drawer, timeline hover preview, and dark OSD pill',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final tempDir = Directory.systemTemp.createTempSync('cove_p2_player_');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final windowCalls = <MethodCall>[];
      const window = MethodChannel('cove_player/window_control');
      messenger.setMockMethodCallHandler(window, (call) async {
        windowCalls.add(call);
        return call.method != 'setFullscreen';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(window, null));
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tempDir.path,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (_) async => null,
      );
      addTearDown(() {
        tester.view.reset();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      try {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        const server = Server(
          id: 'srv-1',
          kind: ServerKind.emby,
          url: 'https://emby.example.com',
          token: 'token',
          userId: 'user-1',
          userName: 'Alice',
          deviceId: 'win-device',
        );
        final prefs = _DrawerPreferences();
        final controller = _TestMdkController();

        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: MediaBrowseLayout.fromPreferences(prefs),
              imageQuality: ImageQuality.standard,
              child: MaterialApp(
                locale: const Locale('zh'),
                theme: ThemeData.light(useMaterial3: true),
                localizationsDelegates: const [
                  CoveLocalizations.delegate,
                  fluent.FluentLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: CoveLocalizations.supportedLocales,
                home: PlayerPage(
                  server: server,
                  queue: [
                    const MediaItem(
                      id: 'item-1',
                      name: '第一集',
                      type: 'Episode',
                      isFolder: false,
                    ),
                    const MediaItem(
                      id: 'item-2',
                      name: '第二集',
                      type: 'Episode',
                      isFolder: false,
                    ),
                    for (var i = 3; i <= 40; i++)
                      MediaItem(
                        id: 'item-$i',
                        name: '第 $i 集',
                        type: 'Episode',
                        isFolder: false,
                      ),
                  ],
                  preferences: prefs,
                  playbackPreferences: prefs.playbackPreferences(),
                  engine: PlayerEnginePreference.mdk,
                  mdkControllerFactory: () => controller,
                  source: PlayerSource(
                    url: Uri.parse('http://127.0.0.1:0/test_mdk.mp4'),
                    title: 'Blade Runner 2049',
                    offlineOnly: true,
                  ),
                  target: PlaybackTarget(
                    itemId: 'item-1',
                    mediaSourceId: 'src-1',
                    playSessionId: 'sess-1',
                    playMethod: 'DirectPlay',
                    source: Uri.parse('http://127.0.0.1:0/test_mdk.mp4'),
                    externalSubtitles: const [],
                    mediaDuration: const Duration(minutes: 90),
                    resumePosition: Duration.zero,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.byKey(const ValueKey('windows-player-engine-switch')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('windows-player-side-drawer')),
          findsNothing,
        );
        expect(find.byIcon(Icons.fullscreen), findsOneWidget);
        expect(find.byTooltip('退出播放器'), findsOneWidget);
        final pin = find.byKey(const ValueKey('windows-player-pin-button'));
        await tester.tap(pin);
        await tester.pump();
        expect(CoveWindowsWindowControls.playerWindowAlwaysOnTop.value, isTrue);
        await tester.tap(pin);
        await tester.pump();
        expect(
          CoveWindowsWindowControls.playerWindowAlwaysOnTop.value,
          isFalse,
        );
        expect(
          find.byWidgetPredicate((w) => w is Slider && w.max == 100),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('windows-player-audio-video-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 320));
        expect(
          find.byKey(const ValueKey('windows-player-side-drawer')),
          findsOneWidget,
        );

        expect(
          tester
              .getSize(find.byKey(const ValueKey('windows-player-side-drawer')))
              .width,
          320,
        );
        for (final tab in ['audio-video', 'subtitle', 'danmaku', 'queue']) {
          final button = find.byKey(ValueKey('windows-drawer-tab-$tab'));
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getSize(button).width, greaterThan(50));
        }
        final shortcuts = ['audio-video', 'subtitle', 'danmaku', 'queue']
            .map((id) => find.byKey(ValueKey('windows-player-$id-button')))
            .toList();
        for (var i = 1; i < shortcuts.length; i++) {
          expect(
            tester.getCenter(shortcuts[i]).dx,
            greaterThan(tester.getCenter(shortcuts[i - 1]).dx),
          );
        }
        final row = [0.75, 1.0, 1.25, 1.5, 2.0].map(
          (value) =>
              tester.getCenter(find.byKey(ValueKey('speed-preset-$value'))).dy,
        );
        expect(row.toSet(), hasLength(1));
        await tester.tap(find.byKey(const ValueKey('speed-preset-1.5')));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('windows-player-osd-pill')),
          findsOneWidget,
        );
        await tester.tap(shortcuts[1]);
        await tester.pump();
        expect(find.text('字幕字号'), findsOneWidget);
        await tester.tap(shortcuts.last);
        await tester.pump();
        tester
            .widget<MdkVideo>(find.byType(MdkVideo))
            .onSnapshot(
              const PlaybackVideoSnapshot(
                position: Duration(minutes: 5),
                duration: Duration(minutes: 90),
                bufferedPosition: Duration(minutes: 6),
                playing: true,
                buffering: false,
                volume: 100,
                mediaReady: true,
              ),
            );
        await tester.pump();
        final list = find.descendant(
          of: find.byKey(const ValueKey('windows-player-side-drawer')),
          matching: find.byType(ListView),
        );
        final scroll = tester.state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        );
        double progress() => tester
            .widgetList<Slider>(find.byType(Slider))
            .firstWhere((slider) => slider.secondaryTrackValue != null)
            .value;
        final before = progress();
        expect(before, greaterThan(0));
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getCenter(list),
            scrollDelta: const Offset(0, 120),
          ),
        );
        await tester.pump();
        expect(scroll.position.pixels, greaterThan(0));
        expect(progress(), before);
        expect(controller.seeks, isEmpty);
        scroll.position.jumpTo(0);
        expect(find.text('播放器正在准备，请稍后重试'), findsNothing);

        // Hover the Windows interactive timeline -> shows floating timestamp preview.
        final sliderCenter = tester.getCenter(
          find.byWidgetPredicate(
            (w) => w is Slider && w.secondaryTrackValue != null,
          ),
        );
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await tester.pump();
        await gesture.moveTo(sliderCenter);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('windows-player-timeline-hover-preview')),
          findsOneWidget,
        );
        await gesture.moveTo(Offset.zero);
        await tester.pump();

        // Close drawer.
        await tester.tap(find.byKey(const ValueKey('windows-drawer-close')));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('windows-player-side-drawer')),
          findsNothing,
        );

        await tester.tap(shortcuts.last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('第二集'), findsWidgets);
        await tester.tap(shortcuts.last);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('windows-player-side-drawer')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const ValueKey('windows-player-speed-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        final input = find.byKey(const ValueKey('windows-speed-input'));
        await tester.enterText(input, '8.01');
        await tester.tap(find.text('应用'));
        await tester.pump();
        expect(find.text('请输入 0.25 至 8.0 之间的数字'), findsOneWidget);
        await tester.enterText(input, '1.35');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(find.text('请输入 0.25 至 8.0 之间的数字'), findsNothing);
        expect(find.textContaining('1.35'), findsWidgets);
        Navigator.of(tester.element(input)).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(
          find.byKey(const ValueKey('windows-player-media-info-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final stats = find.byKey(const ValueKey('playback-statistics-overlay'));
        for (final show in [true, false]) {
          final toggle = find.text(show ? '固定显示播放信息' : '隐藏常驻播放信息');
          await tester.ensureVisible(toggle);
          await tester.pump();
          await tester.tap(toggle);
          await tester.pump();
          expect(find.text(show ? '隐藏常驻播放信息' : '固定显示播放信息'), findsOneWidget);
          expect(stats, show ? findsOneWidget : findsNothing);
        }
        Navigator.of(tester.element(find.text('固定显示播放信息'))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final pip = find.byKey(const ValueKey('windows-player-pip-button'));
        await tester.tap(pip);
        await tester.pump();
        expect(CoveWindowsWindowControls.playerWindowAlwaysOnTop.value, isTrue);
        final close = find.byKey(const ValueKey('windows-player-pip-close'));
        for (final dpi in [1.0, 1.5, 2.0]) {
          tester.view.devicePixelRatio = dpi;
          tester.view.physicalSize = const Size(320, 220) * dpi;
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(pin, findsNothing);
          expect(pip.hitTestable(), findsOneWidget);
          expect(close.hitTestable(), findsOneWidget);
        }
        await tester.tap(close);
        await tester.pump();
        expect(windowCalls.last.method, 'close');
        await tester.tap(pip);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 760);
        await tester.pump();
        expect(
          CoveWindowsWindowControls.playerWindowMode.value,
          WindowsPlayerWindowMode.main,
        );
        await tester.tap(pin);
        await tester.pump();
        expect(CoveWindowsWindowControls.playerWindowAlwaysOnTop.value, isTrue);

        // 播放中取消已启动的计时器，再从常驻切回定时隐藏。
        Future<void> changeDuration(int seconds) async {
          final write = prefs.setControlOverlayDurationSeconds(seconds);
          await tester.pump(const Duration(milliseconds: 500));
          await write;
        }

        await changeDuration(3);
        await changeDuration(0);
        await tester.pump(const Duration(seconds: 9));
        expect(pin.hitTestable(), findsOneWidget);
        await changeDuration(3);
        await tester.pump(const Duration(seconds: 4));
        expect(pin.hitTestable(), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 2));
        expect(
          CoveWindowsWindowControls.playerWindowAlwaysOnTop.value,
          isFalse,
        );
        expect(
          windowCalls
              .where((call) => call.method == 'setPlayerWindowAlwaysOnTop')
              .map((call) => call.arguments),
          [true, false, true, false],
        );
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
