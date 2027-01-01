import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  test('媒体徽章显示、订阅和预览按顺序排列', () {
    final page = File('lib/features/badges/badge_settings.dart')
        .readAsStringSync();
    expect(page, contains('媒体徽章'));
    expect(page, contains('随播放控件显示或隐藏'));
    expect(page.indexOf("'徽章包'"), greaterThan(page.indexOf("'显示'")));
    expect(page.indexOf("'效果预览'"), greaterThan(page.indexOf("'徽章包'")));
    expect(page, contains('showCoveAdaptiveSheet'));
  });

  final source = readDartLibrary('lib/features/home/home_page.dart');

  test('Cupertino settings expose four ordered groups and 19 destinations', () {
    final start = source.indexOf("title: context.l10n.text('常规'),");
    final root = source.substring(
      start,
      source.indexOf('if (!cupertino) return _CenteredSettingsContent', start),
    );
    final entries = RegExp(
      r"title: context\.l10n\.text\('([^']+)'\)|destination\(\s*'([^']+)'",
    ).allMatches(root).map((match) => match[1] ?? match[2]);
    expect(entries, [
      '常规',
      '主题',
      '展示',
      '通用',
      '组件',
      '播放',
      '播放',
      '手势',
      '字幕',
      '音频',
      '弹幕',
      '服务',
      '同步',
      'MCP 远程控制（Agent）',
      'MoviePilot',
      '订阅 Webhook',
      'TMDB',
      'AI 翻译',
      '数据',
      '下载',
      '缓存',
      '备份',
      '关于',
    ]);
    expect(root, contains('() => _openDownloads(context)'));
    expect(root, contains('() => _openGestureSettings(context)'));
    expect(source, contains('setting.mobilePage.path'));
    expect(source, contains('switch (setting.mobilePage)'));
    for (final path in [
      '常规 · 通用',
      '常规 · 展示',
      '常规 · 组件',
      '播放 · 手势',
      '数据 · 下载',
      '数据 · 关于',
    ]) {
      expect(source, contains(path));
    }
  });

  test('playback and gestures have distinct sections', () {
    final gestureStart = source.indexOf('void _openGestureSettings(');
    final playback = source.substring(
      source.indexOf('void _openCupertinoPlaybackSettings('),
      gestureStart,
    );
    final gestures = source.substring(
      gestureStart,
      source.indexOf('void _openCupertinoCacheSettings('),
    );
    expect(playback, contains('_bitrateTiles(pageContext)'));
    expect(playback, contains('_playbackBehaviorTiles(pageContext)'));
    expect(playback, isNot(contains('_interactionTiles(')));
    for (final section in ['手势操控', '画中画', '画面方向', '控制栏']) {
      expect(gestures, contains(section));
    }
    expect(gestures, contains('_interactionTiles('));
  });

  test('download management owns the settings action for both routes', () {
    final downloads = readDartLibrary(
      'lib/features/player/offline_downloads_page.dart',
    );
    final router = readDartLibrary('lib/app/router.dart');
    expect(router, contains('downloads => OfflineDownloadsPage('));
    expect(
      source.substring(source.indexOf('void _openDownloads(')),
      contains('OfflineDownloadsPage('),
    );
    expect(downloads, contains('cupertino.CupertinoIcons.gear_solid'));
    expect(downloads, contains('onPressed: _openSettings'));
    expect(downloads, contains('builder: (_) => DownloadSettingsPage('));
    for (final label in ['自动下载下一集', '下载网络', '离线下载容量上限', '下载保留空间']) {
      expect(downloads, contains(label));
    }
  });

  test('phone settings expose playback and network cleanly', () {
    expect(source, contains('void _openPlayerDirectory(BuildContext context)'));
    expect(source, contains('children: _playerDirectorySections(context)'));
    expect(source, contains("title: context.l10n.text('播放')"));
    expect(source, contains('_openCupertinoPlaybackSettings(context)'));
    expect(source, contains('_proxyTiles(page)'));
    expect(source, contains('List<Widget> _playerDirectorySections'));
    expect(source, contains("title: context.l10n.text('播放器内核')"));

    final directory = source.substring(
      source.indexOf('void _openPlayerDirectory'),
      source.indexOf('List<Widget> _playerDirectorySections'),
    );
    expect(
      directory,
      contains('builder: (directoryContext) => AnimatedBuilder('),
    );
    expect(directory, contains('animation: preferences'));
  });

  test('player engine is a direct player option, not playback behavior', () {
    final playerDirectory = source.substring(
      source.indexOf('List<Widget> _playerDirectorySections'),
      source.indexOf('Widget _playerDirectoryTile'),
    );
    final playback = source.substring(
      source.indexOf('List<Widget> _playbackBehaviorTiles'),
      source.indexOf('List<Widget> _pictureTiles'),
    );

    expect(playerDirectory, contains("title: context.l10n.text('播放器内核')"));
    expect(playback, isNot(contains("title: context.l10n.text('播放器内核')")));
  });

  test('wide settings keep every player subpage in the master list', () {
    for (final destination in [
      'playback',
      'picture',
      'interaction',
      'tracks',
      'streaming',
      'mpv',
      'exoPlayer',
      'experiments',
    ]) {
      expect(
        source,
        contains('_SettingsDestination.$destination'),
        reason: 'Missing player settings destination: $destination',
      );
    }
    expect(
      source,
      contains('for (final destination in _wideSettingsDestinations)'),
    );
  });

  test('experiments wire real preferences and platform playback settings', () {
    final experiments = source.substring(
      source.indexOf('List<Widget> _experimentTiles('),
      source.indexOf('class _ImageCacheTile'),
    );
    expect(
      experiments,
      contains('value: preferences.ignoreInvalidCertificates'),
    );
    expect(
      experiments,
      contains('onChanged: preferences.setIgnoreInvalidCertificates'),
    );
    expect(
      experiments,
      contains('androidPlaybackPlatformSettings(context, preferences)'),
    );
  });
}
