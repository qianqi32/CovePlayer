import 'dart:io';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/badges/badge_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('徽章跟随偏好兼容旧数据并持久化', () {
    final old = const PlayerUiPreferences().toJson()
      ..remove('badgesFollowControls');
    final prefs = PlayerUiPreferences.fromJson(old)!;
    expect(prefs.badgesFollowControls, isFalse);
    final saved = prefs.copyWith(badgesFollowControls: true).toJson();
    expect(PlayerUiPreferences.fromJson(saved)!.badgesFollowControls, isTrue);
  });
  test('自定义徽章名称独立于原始订阅', () {
    final pack = BadgePack.parse((
      'https://example.org/a.json',
      '{"filters":[{"name":"HD","pattern":"HD"}]}',
    ));
    expect(pack.name, 'a.json');
    pack.customName = '画质';
    expect(pack.stored['customName'], '画质');
    expect(pack.name, '画质');
    pack.customName = null;
    expect(pack.name, 'a.json');
  });
  test('HUD 只为匹配到的图标留位，规格只在底栏显示', () {
    final controls = File('lib/features/player/player_page_touch_chrome.dart')
        .readAsStringSync();
    expect(
      controls,
      contains(
        'BadgeCatalog.shared.match(_badgeSource, inspectorSnapshot).isNotEmpty',
      ),
    );
    expect(controls, isNot(contains('fallback: _technicalSummaryLabel')));
    expect(controls, contains('_showPlayingBadges ? 21 : 0'));
    expect(
      File('lib/features/player/player_page_view.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ''),
      contains('!widget.preferences.playerUiPreferences.badgesFollowControls'),
    );
  });
  test('搜索按钮和主胶囊共用实际高度', () {
    final dock = File('lib/ui/apple_navigation_dock.dart').readAsStringSync();
    expect(dock, contains('final orbSize = height;'));
    expect(dock, contains('height: orbSize,'));
    expect(dock, contains('width: orbSize,'));
  });
}
