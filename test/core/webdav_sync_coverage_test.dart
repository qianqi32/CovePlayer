import 'dart:convert';

import 'package:cove_player/features/scraped_library/scraped_library_models.dart';

import 'package:cove_player/app/portable_catalog_sync.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:cove_player/features/player/video_quality_selector.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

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
