import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../contracts/player_library_source.dart';

void main() {
  final playerPage = readPlayerLibrary();
  final menu = File('lib/features/player/player_page_control_visibility.dart')
      .readAsStringSync();
  final playerView = File('lib/features/player/player_page_view.dart')
      .readAsStringSync();
  final playerControls = File(
    'lib/features/player/player_page_control_layout.dart',
  ).readAsStringSync();
  final playerOptions = File(
    'lib/features/player/player_page_control_options.dart',
  ).readAsStringSync();
  final playerSurfaces = File(
    'lib/features/player/player_page_control_surfaces.dart',
  ).readAsStringSync();
  final playerActions = File(
    'lib/features/player/player_page_engine_switch.dart',
  ).readAsStringSync();
  final coveDesignSystem = File('lib/app/cove_design_system.dart')
      .readAsStringSync();
  final coveFluent = File('lib/app/cove_fluent.dart').readAsStringSync();

  test('Windows context menu and More menu share unified naming and avoid OSD mismatch', () {
    expect(menu, isNot(contains('显示 OSD 统计')));
    expect(menu, isNot(contains('隐藏 OSD 统计')));
    expect(menu, isNot(contains('开启全屏副屏遮黑')));
    expect(menu, isNot(contains('关闭全屏副屏遮黑')));
    expect(playerSurfaces, isNot(contains('OSD 统计')));

    expect(menu, contains("context.l10n.text('播放信息')"));
    expect(menu, contains("context.l10n.text('全屏时遮黑副屏')"));
    expect(menu, contains("context.l10n.text('播放内核')"));
    expect(playerOptions, contains("text.text('播放信息')"));
    expect(playerOptions, contains("text.text('全屏时遮黑副屏')"));
    expect(playerOptions, contains("text.text('播放内核')"));
  });

  test('Windows player allows in-session MDK/MPV switching for local, offline, and server media', () {
    expect(
      playerPage,
      contains('(_isWindows && _runtime != PlaybackRuntime.webBrowser)'),
    );
    expect(
      playerActions,
      contains('(_isLocalPlayback || _source.offlineOnly)'),
    );
    expect(playerSurfaces, contains("'windows-player-engine-switch'"));
    expect(playerControls, contains("'windows-player-pin-button'"));
  });

  test(
    'Windows player enforces dark cinema theme regardless of host app theme',
    () {
      expect(playerView, contains('_themedPlayer(context, playerBody)'));
      expect(playerSurfaces, contains('ThemeData.dark(useMaterial3: true)'));
      expect(
        playerSurfaces,
        contains('CoveWindowsFluentTheme(child: playerBody)'),
      );
      expect(coveDesignSystem, contains('showCoveDesktopPopoverMenu'));
      expect(coveFluent, contains('showCoveDesktopPopoverMenu'));
      expect(
        File('lib/app/desktop/popover_menu.dart').readAsStringSync(),
        contains('InheritedTheme.capture'),
      );
      expect(playerSurfaces, contains('inheritedTheme'));
      expect(playerActions, contains('ThemeData.dark(useMaterial3: true)'));
    },
  );

  test('Windows HUD provides a media drawer, volume pill and PiP', () {
    expect(playerPage, contains('windows-player-info-drawer'));
    expect(playerPage, contains('_VolumePill('));
    expect(playerControls, contains('windows-player-pip-button'));
  });
}
