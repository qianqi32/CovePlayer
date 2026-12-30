import 'dart:convert';
import 'dart:io';

import 'package:cove_player/app/app.dart';
import 'package:cove_player/core/cache/playback_cache.dart';
import 'package:cove_player/core/diagnostics/runtime_diagnostic_log.dart';
import 'package:cove_player/core/domain/media_source.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:cove_player/features/player/ai_subtitle_source_io.dart';
import 'package:cove_player/features/player/ai_subtitle_translator.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const cues = [
  MediaSubtitleCue(
    start: Duration.zero,
    end: Duration(seconds: 1),
    text: 'one',
  ),
  MediaSubtitleCue(
    start: Duration(seconds: 1),
    end: Duration(seconds: 2),
    text: 'two',
  ),
];

Future<List<MediaSubtitleCue>> translate(
  AiSubtitleTranslator translator, {
  String? track,
}) => translator.translate(
  cues: cues,
  cacheTrack: track,
  apiBaseUrl: Uri.parse('http://localhost/v1'),
  apiKey: '',
  model: 'local',
  targetLanguage: 'zh',
  bilingual: false,
  batchSize: 1,
);

http.Response translated(String text) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'choices': [
        {
          'message': {
            'content': jsonEncode({
              'translations': [text],
            }),
          },
        },
      ],
    }),
  ),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  late Directory root;
  late MediaDatabase db;
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('cove_v012_');
    messenger.setMockMethodCallHandler(paths, (_) async => root.path);
    db = await MediaDatabase.open(root);
  });
  tearDownAll(() async {
    messenger.setMockMethodCallHandler(paths, null);
    await db.close();
    await root.delete(recursive: true);
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('SRT 保存保留字面实体、反斜杠和样式文本', () {
    final source = AiSubtitleSource();
    addTearDown(source.dispose);
    final output = source.encodeSrt(const [
      MediaSubtitleCue(
        start: Duration.zero,
        end: Duration(seconds: 2),
        text: r'&lt; &#65; \n \N {\b1} <tag>',
      ),
    ]);
    expect(output, contains('&amp;lt; &amp;#65; &#92;n'));
  });

  test('会话失效后不再重试翻译请求', () async {
    var calls = 0;
    final translator = AiSubtitleTranslator(
      client: MockClient((_) async {
        calls++;
        return http.Response('', 503);
      }),
    );
    addTearDown(translator.dispose);
    await expectLater(
      translator.translate(
        cues: cues,
        apiBaseUrl: Uri.parse('http://localhost/v1'),
        apiKey: '',
        model: 'local',
        targetLanguage: 'zh',
        bilingual: false,
        batchSize: 1,
        isCurrent: () => calls == 0,
      ),
      throwsA(isA<AiSubtitleException>()),
    );
    expect(calls, 1);
  });

  test('翻译缓存按轨道隔离，支持覆盖、统计和清理', () async {
    await TranslationCache.save('a', {'cue': '一'});
    await TranslationCache.save('a', {'cue': '二'});
    expect(await TranslationCache.read('a'), {'cue': '二'});
    expect(await TranslationCache.read('b'), isEmpty);
    expect(await TranslationCache.usage(), 3);
    await TranslationCache.clear();
    expect(await TranslationCache.read('a'), isEmpty);
  });
  test('翻译中断后，新会话只请求剩余字幕', () async {
    final track = AiSubtitleTranslator.trackKey(cues);
    var calls = 0;
    final first = AiSubtitleTranslator(
      client: MockClient(
        (_) async => ++calls == 1 ? translated('一') : http.Response('', 402),
      ),
    );
    await expectLater(
      translate(first, track: track),
      throwsA(isA<AiSubtitleException>()),
    );
    first.dispose();
    final next = AiSubtitleTranslator(
      client: MockClient((request) async {
        calls++;
        expect(request.body, contains('two'));
        return translated('二');
      }),
    );
    addTearDown(next.dispose);
    final result = await translate(next, track: track);
    expect(result.map((cue) => cue.text), ['一', '二']);
    expect(calls, 3);
  });
  for (final entry in {401: 'API Key', 402: '额度不足', 429: '过于频繁'}.entries) {
    test('翻译服务 HTTP ${entry.key}', () async {
      final translator = AiSubtitleTranslator(
        client: MockClient((_) async => http.Response('', entry.key)),
      );
      addTearDown(translator.dispose);
      await expectLater(
        translate(translator),
        throwsA(
          isA<AiSubtitleException>().having(
            (e) => e.message,
            'message',
            contains(entry.value),
          ),
        ),
      );
    });
  }
  test('磁盘读写失败时记录警告并复用内存翻译', () async {
    await db.customStatement(
      'ALTER TABLE translation_cache RENAME TO unavailable',
    );
    addTearDown(
      () => db.customStatement(
        'ALTER TABLE unavailable RENAME TO translation_cache',
      ),
    );
    var calls = 0;
    final translator = AiSubtitleTranslator(
      client: MockClient((_) async {
        calls++;
        return translated('译文');
      }),
    );
    addTearDown(translator.dispose);
    for (var i = 0; i < 2; i++) {
      expect((await translate(translator, track: 'fault')).first.text, '译文');
    }
    expect(calls, 2);
    expect(
      RuntimeDiagnosticLog.instance.events
          .where((e) => e.level == RuntimeDiagnosticLevel.warning)
          .map((e) => e.event),
      containsAll([
        'translation_cache_read_failed',
        'translation_cache_write_failed',
      ]),
    );
  });
  test('分类文件缓存统计与并发清理', () async {
    const category = PlaybackFileCache.thumbnails;
    final dir = await Directory('${root.path}/${category.folder}').create();
    await File('${dir.path}/a').writeAsString('abc');
    await File('${dir.path}/b').writeAsString('def');
    expect(await category.usage(), 6);
    await Future.wait([category.clear(), category.clear()]);
    expect(await category.usage(), 0);
  });
  test('AI 多服务切换、持久化、删除', () async {
    final prefs = AppPreferences();
    for (final name in ['one', 'two']) {
      await prefs.setAiSubtitleTranslationService(
        add: true,
        apiBaseUrl: 'http://localhost/v1',
        model: name,
      );
    }
    expect(prefs.aiSubtitleModel, 'two');
    await prefs.selectAiProfile(1);
    final restored = AppPreferences();
    await restored.restore();
    expect(restored.aiSubtitleModel, 'one');
    expect(restored.aiProfileLabels, ['localhost · one', 'localhost · two']);
    await restored.selectAiProfile(1, remove: true);
    final last = AppPreferences();
    await last.restore();
    expect(last.aiProfileLabels, ['localhost · one']);
  });
  test('损坏的服务列表及非法地址不影响偏好恢复', () async {
    for (final raw in [
      '{',
      '{}',
      'null',
      '[1,[null], ["https://[","bad",""]]',
    ]) {
      FlutterSecureStorage.setMockInitialValues({
        'ai_subtitle_profiles_v1': raw,
        'ai_subtitle_api_base_url': 'http://localhost/v1',
        'ai_subtitle_model': 'old',
      });
      final prefs = AppPreferences();
      await prefs.restore();
      expect(prefs.aiProfileLabels, ['localhost · old']);
    }
    FlutterSecureStorage.setMockInitialValues({
      'ai_subtitle_api_base_url': 'https://[',
    });
    final prefs = AppPreferences();
    await prefs.restore();
    expect(prefs.aiProfileLabels.single, startsWith('未知服务'));
  });
  test('界面缩放、弹幕阈值和来源顺序持久化及非法值回落', () async {
    const ui = PlayerUiPreferences(
      interfaceScale: 115,
      danmakuSkipMinutes: 5,
      danmakuOrder: 'api,local,server',
    );
    await AppPreferences().setPlayerUiPreferences(ui);
    final restored = AppPreferences();
    await restored.restore();
    expect(restored.playerUiPreferences, ui);
    expect(
      PlayerUiPreferences.fromJson({
        ...ui.toJson(),
        'interfaceScale': 125.0,
        'danmakuSkipMinutes': -1,
        'danmakuOrder': 'api,api',
      }),
      const PlayerUiPreferences(),
    );
    expect(ui.danmakuSourcesFor(const Duration(minutes: 4)), isEmpty);
    for (final sources in [
      ui.danmakuSourcesFor(Duration.zero),
      ui.danmakuSourcesFor(const Duration(minutes: 5)),
      ui.danmakuSourcesFor(const Duration(minutes: 1), manual: true),
    ]) {
      expect(sources, ['api', 'local', 'server']);
    }
  });
  test('立即锁定隐藏空间，临时无痕偏好不会随启动恢复', () async {
    final sessions = SessionController(SessionStore(), ServerAuthenticator());
    addTearDown(sessions.dispose);
    expect(
      await sessions.authenticateSpace((_) async => '1234', setup: true),
      isTrue,
    );
    expect(sessions.spaceLocked, isFalse);
    expect(sessions.lockSpace(), isTrue);
    expect(sessions.spaceLocked, isTrue);
    final prefs = AppPreferences()..setPrivatePlayback(true);
    expect(prefs.privatePlayback, isTrue);
    final restored = AppPreferences();
    await restored.restore();
    expect(restored.privatePlayback, isFalse);
  });
  test('未传缓存轨道时不写翻译缓存', () async {
    await TranslationCache.clear();
    final translator = AiSubtitleTranslator(
      client: MockClient((_) async => translated('译文')),
    );
    addTearDown(translator.dispose);
    expect(await translate(translator), hasLength(2));
    expect(await TranslationCache.usage(), 0);
  });
  test('跨集记忆优先使用本季音轨、字幕和版本', () async {
    final prefs = AppPreferences();
    const selection = PlaybackSelectionPreference(
      source: PlaybackSourceFingerprint(height: 2160),
      audio: PlaybackTrackFingerprint(type: 'audio', language: 'jpn'),
      primarySubtitle: PlaybackTrackFingerprint(
        type: 'subtitle',
        language: 'zho',
      ),
    );
    await prefs.rememberScopedPlaybackSelection(
      serverId: 's',
      userId: 'u',
      itemId: 'e1',
      seriesId: 'series',
      seasonId: 'one',
      preference: selection,
    );
    await prefs.rememberScopedPlaybackSelection(
      serverId: 's',
      userId: 'u',
      itemId: 'e9',
      seriesId: 'series',
      seasonId: 'two',
      preference: const PlaybackSelectionPreference(
        subtitlesDisabled: true,
        audio: PlaybackTrackFingerprint(type: 'audio', language: 'eng'),
      ),
    );
    final saved = prefs.playbackSelection(
      's',
      'u',
      'e2',
      seriesId: 'series',
      seasonId: 'one',
    );
    expect(saved.audio?.language, 'jpn');
    expect(saved.primarySubtitle?.language, 'zho');
    expect(saved.source?.height, 2160);
  });
  testWidgets('100% 和空窗口直通，越界缩放夹紧并保留字体缩放', (tester) async {
    const key = ValueKey('content');
    for (final scale in [1.0, 1.0001, 0.5, 2.0]) {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(800, 600)),
          child: CoveScaledChild(
            scale: scale,
            factor: 1.2,
            child: const Placeholder(key: key),
          ),
        ),
      );
      final media = MediaQuery.of(tester.element(find.byKey(key)));
      expect(media.textScaler.scale(10), 12);
      expect(
        find.byType(FittedBox),
        scale < 1.001 && scale >= 1 ? findsNothing : findsOneWidget,
      );
      expect(
        media.size.width,
        closeTo(
          800 /
              (scale < 1
                  ? .85
                  : scale > 1.001
                  ? 1.25
                  : 1),
          .001,
        ),
      );
    }
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(),
        child: CoveScaledChild(scale: 1.2, factor: 1, child: Placeholder()),
      ),
    );
    expect(find.byType(FittedBox), findsNothing);
  });
}
