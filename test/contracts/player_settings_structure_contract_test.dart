import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  final source = readDartLibrary('lib/features/home/home_page.dart');

  test('Cupertino settings keep five ordered groups and one playback page', () {
    final start = source.indexOf("title: context.l10n.text('外观'),");
    final root = source.substring(
      start,
      source.indexOf('if (!cupertino) return _CenteredSettingsContent', start),
    );
    final entries = RegExp(
      r"title: context\.l10n\.text\('(外观|播放|服务|数据|其他)'\)|destination\(\s*'([^']+)'",
    ).allMatches(root).map((match) => match[1] ?? match[2]);
    expect(entries, [
      '外观', '主题', '展示', '徽章', '组件', '语言',
      '播放', '播放', '网络', '字幕', '音频', '弹幕',
      '服务', '同步', 'MoviePilot', 'TMDB', 'AI 翻译',
      '数据', '隐私', '下载', '缓存', '备份',
      '其他', '通用', '诊断', '关于',
    ]);
    expect(source, contains("'trakt-sync' => l10n.text('服务 · 同步')"));
    expect(source, contains("'badges' => l10n.text('外观 · 徽章')"));
    expect(source, isNot(contains('_openCupertinoPlaybackSettings(context, behavior:')));
  });

  test('phone settings expose playback and network cleanly', () {
    expect(source, contains('void _openPlayerDirectory(BuildContext context)'));
    expect(source, contains('children: _playerDirectorySections(context)'));
    expect(source, contains("title: context.l10n.text('播放')"));
    expect(source, contains('_openCupertinoPlaybackSettings(context)'));
    expect(source, contains('_openNetworkSettings(context)'));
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
