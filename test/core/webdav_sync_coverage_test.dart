import 'dart:convert';
import 'dart:io';

import 'package:cove_player/features/badges/badge_catalog.dart';
import 'package:cove_player/features/scraped_library/scraped_library_store.dart';
import 'package:cove_player/features/servers/server_icon_catalog.dart';

import 'package:flutter/services.dart';
import 'package:cove_player/features/home/forward_widgets.dart';

import 'package:cove_player/features/scraped_library/scraped_library_models.dart';

import 'package:cove_player/app/portable_catalog_sync.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:cove_player/features/player/video_quality_selector.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Widgets extends ForwardWidgets {
  _Widgets(Directory root) : super(directory: root);
  int downloads = 0;
  @override
  Future<String> download(String url) async {
    downloads++;
    return 'demo';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('本地和 NAS 分集偏移只传相对目录并按目标目录还原', () {
    for (final kind in ScrapedSourceKind.values) {
      final root = switch (kind) {
        ScrapedSourceKind.local => 'Movies',
        ScrapedSourceKind.smb => '/video/Movies',
        ScrapedSourceKind.webdav => 'https://example.org/dav/Movies',
      };
      final source = ScrapedLibraryConfig(
        id: 'a',
        name: '影片',
        rootPath: root,
        sourceRoot: 'source',
        sourceKind: kind,
      );
      final rule = ScrapedFolderRule(
        libraryId: 'a',
        folderPath: '$root/Animation',
        tmdbId: 1,
        episodeOffset: -124,
      );
      final data = rule.portable(source)!;
      expect(data['folderPath'], 'Animation');
      final target = ScrapedLibraryConfig.fromJson({
        ...source.toJson(),
        'rootPath': 'new',
      });
      final restored = ScrapedFolderRule.fromPortable(data, target);
      expect(restored.folderPath, 'new/Animation');
      expect(restored.mapEpisode(125), 1);
    }
  });
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('旧服务迁移分离密钥，云端改模型、清空和重新添加均保留设备凭据', () async {
    final key = DateTime.now().microsecondsSinceEpoch.toString();
    const url = 'https://ai.example.org/v1';
    FlutterSecureStorage.setMockInitialValues({
      'ai_subtitle_profiles_v1': jsonEncode([
        [url, 'one', key],
      ]),
    });
    final prefs = AppPreferences();
    await prefs.restore();
    final snapshot = jsonDecode(jsonEncode(prefs.toSyncJson()));
    final profiles = snapshot['aiServices']['profiles'] as List;
    final profile = profiles.single as Map;
    expect(profile['id'], isNotEmpty);
    expect(jsonEncode(snapshot), isNot(contains(key)));
    expect(
      await const FlutterSecureStorage().read(key: 'ai_subtitle_profiles_v1'),
      isNot(contains(key)),
    );
    profile['model'] = 'two';
    await prefs.restoreSyncJson(snapshot);
    expect(prefs.aiSubtitleApiKey, key);
    profiles.clear();
    await prefs.restoreSyncJson(snapshot);
    final reopened = AppPreferences();
    await reopened.restore();
    expect(reopened.aiProfileLabels, isEmpty);
    expect(reopened.aiSubtitleApiKey, isEmpty);
    profiles.add({
      ...profile,
      'url': 'https://other.example.org',
      'name': 'other.example.org',
    });
    await reopened.restoreSyncJson(snapshot);
    expect(reopened.aiSubtitleApiKey, isEmpty);
    profiles[0] = profile..remove('id');
    await reopened.restoreSyncJson(snapshot);
    expect(reopened.aiSubtitleApiKey, key);
  });
  test('播放、外观、匹配与服务偏好同步且不携带凭据', () async {
    final source = AppPreferences();
    final privateValue = DateTime.now().microsecondsSinceEpoch.toString();
    await source.setCupertinoFont('/app_fonts/local.ttf', 'local');
    await source.setAppBackgroundMode(AppBackgroundMode.dynamicColor);
    await source.setPreferredVideoQuality(PreferredVideoQuality.preferHighFps);
    await source.setPlayerUiPreferences(
      source.playerUiPreferences.copyWith(
        playbackFallbackEngine: PlaybackFallbackEngine.mdk,
        episodePanelStyle: EpisodePanelStyle.side,
        showPipButton: false,
        leftDoubleTapAction: DoubleTapAction.off,
        danmakuSkipMinutes: 3,
      ),
    );
    await source.setManualSkipMarker('server', 'season-abc', introEndMs: 1000);
    await source.setTmdbApiBaseUrl('https://api.example.org');
    await source.setTmdbImageBaseUrl('https://img.example.org/t/p');
    await source.setAiSubtitleTranslationService(
      apiBaseUrl: 'https://ai.example.org/v1',
      model: 'translator',
      apiKey: privateValue,
    );
    await source.setAiSubtitleTranslationService(
      apiBaseUrl: 'https://example.org/v1',
      model: 'second',
      apiKey: privateValue,
      add: true,
    );
    await source.wetrakr.setSync(false);
    final snapshot = source.toSyncJson();
    final service = WebDavBackupService();
    addTearDown(service.dispose);
    for (final data in [
      jsonEncode(snapshot),
      service.buildLocalConfigurationExport(preferences: source),
      service.buildBackup(
        preferences: source,
        servers: [],
        includeLoginSessions: false,
        sections: {
          WebDavBackupSection.appPreferences,
          WebDavBackupSection.aiSubtitleService,
        },
      ),
    ]) {
      for (final blocked in [
        privateValue,
        'access_token',
        'refresh_token',
        'app_fonts',
        'apiKey',
        'translationKey',
      ]) {
        expect(data, isNot(contains(blocked)));
      }
    }
    FlutterSecureStorage.setMockInitialValues({});
    final target = AppPreferences();
    expect(
      await target.restoreSyncJson(jsonDecode(jsonEncode(snapshot))),
      true,
    );
    expect(target.preferredVideoQuality, source.preferredVideoQuality);
    expect(target.appBackgroundMode, source.appBackgroundMode);
    expect(target.playerUiPreferences, source.playerUiPreferences);
    expect(target.tmdbApiBaseUrl, source.tmdbApiBaseUrl);
    expect(target.tmdbImageBaseUrl, source.tmdbImageBaseUrl);
    expect(target.aiProfileLabels, source.aiProfileLabels);
    expect(target.aiSubtitleApiKey, isEmpty);
    expect(target.wetrakr.preferredSync, false);
    expect(
      (await target.manualSkipMarkers('server', 'season-abc')).introEndMs,
      1000,
    );
  });
  test('旧快照允许缺少新增字段，仍拒绝未知键与不完整基础字段', () async {
    final prefs = AppPreferences();
    await prefs.setTmdbApiBaseUrl('https://example.org');
    final old = {...prefs.toSyncJson()};
    for (final field in [
      'cupertinoBackgroundStyle',
      'tmdbApiBaseUrl',
      'tmdbImageBaseUrl',
      'aiServices',
      'weTrakrSyncEnabled',
      'seasonSkipRules',
      'scrapedLibraries',
      'forwardSubscriptions',
      'badgeSubscriptions',
      'iconSubscriptions',
    ]) {
      old.remove(field);
    }
    expect(await prefs.restoreSyncJson(old), true);
    expect(prefs.tmdbApiBaseUrl, 'https://example.org');
    expect(
      () => prefs.validateSyncJson({...old, 'unknown': false}),
      throwsFormatException,
    );
    expect(
      () => prefs.validateSyncJson(old..remove('themeMode')),
      throwsFormatException,
    );
  });
  test('同步只登记待安装组件，确认后才下载运行，失败可重试并支持移除', () async {
    final root = await Directory.systemTemp.createTemp();
    addTearDown(() => root.delete(recursive: true));
    const channel = MethodChannel('cove/forward/external');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var runs = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      runs++;
      return jsonEncode({
        'data': {
          'id': runs == 1 ? 'wrong' : 'demo',
          'title': '组件',
          'modules': [
            {'functionName': 'loadResource', 'type': 'stream'},
          ],
        },
      });
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final first = _Widgets(root);
    final row = {
      'id': 'demo',
      'url': 'https://example.org/a.js',
      'enabled': false,
      'globals': {'lang': 'zh'},
    };
    await first.restoreSubscription(row);
    expect(first.downloads, 0);
    expect(runs, 0);
    final store = _Widgets(root);
    await store.ready;
    expect(store.subscriptionSnapshot, [row]);
    await expectLater(
      store.installPending(store.pendingSubscriptions.single),
      throwsFormatException,
    );
    expect(store.pendingSubscriptions.single['lastError'], isNotEmpty);
    await store.installPending(store.pendingSubscriptions.single);
    expect(store.entries.single['enabled'], false);
    expect(store.pendingSubscriptions, isEmpty);
    expect(store.subscriptionSnapshot, [row]);
    await store.restoreSubscription({...row, 'enabled': true});
    expect(store.entries.single['enabled'], true);
    expect(store.downloads, 2);
    expect(runs, 2);
    await store.restoreSubscriptions([]);
    expect(store.subscriptionSnapshot, isEmpty);
  });
  test('云端删除订阅和媒体库，覆盖规则时保留原文件与非公开订阅', () async {
    final root = await Directory.systemTemp.createTemp();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => root.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = await ScrapedLibraryStore.open();
    addTearDown(() async {
      await store.db.close();
      await root.delete(recursive: true);
    });
    final video = await File('${root.path}/demo.mp4').create();
    final library = ScrapedLibraryConfig(
      id: 'demo',
      name: '电影',
      rootPath: root.path,
      sourceRoot: root.path,
      sourceKind: ScrapedSourceKind.local,
    );
    await store.restoreDefinition(library, [
      ScrapedFolderRule(libraryId: 'demo', folderPath: root.path, tmdbId: 1),
    ]);
    const url = 'https://example.org/demo';
    const private = 'https://example.org/private?local=1';
    final icons = ServerIconCatalog();
    addTearDown(icons.dispose);
    await icons.applySubscriptions({}, [
      for (final link in [url, private])
        ServerIconPack(
          sourceUrl: link,
          name: '包',
          description: '',
          icons: [const ServerIconEntry(name: '图标', url: url)],
        ),
    ]);
    final badges = BadgeCatalog.shared;
    await badges.ready;
    await badges.applySubscriptions({}, [BadgePack(url, '包', '{}')]);
    final prefs = AppPreferences();
    final catalogs = PortableCatalogSync(prefs);
    addTearDown(catalogs.dispose);
    await catalogs.refresh();
    expect(catalogs.snapshot['badgeSubscriptions'], [url]);
    expect(catalogs.snapshot['iconSubscriptions'], [url]);
    final definition = catalogs.snapshot['scrapedLibraries']!.single as Map;
    expect(definition['rules'], hasLength(1));
    await catalogs.apply({
      'scrapedLibraries': [
        <String, dynamic>{...definition.cast<String, dynamic>(), 'rules': []},
      ],
      'iconSubscriptions': [],
      'badgeSubscriptions': [],
    });
    expect(await store.rules('demo'), isEmpty);
    expect((await icons.load()).single.sourceUrl, private);
    expect(badges.packs, isEmpty);
    await catalogs.apply({'scrapedLibraries': []});
    expect(await store.libraries(), isEmpty);
    expect(await video.exists(), isTrue);
  });
  test('组件参数只同步允许的展示选项', () {
    expect(
      PortableCatalogSync.publicGlobals({
        'lang': 'zh',
        'apiKey': 1,
        'access_token': 2,
        'url': 'file:///private',
      }),
      {'lang': 'zh'},
    );
  });
}
