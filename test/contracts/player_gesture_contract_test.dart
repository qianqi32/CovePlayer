import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  test('两侧双击总开关常驻，只有打开后才展开左右选项', () {
    final settings = File(
      'lib/features/home/player_gestures_settings_page.dart',
    ).readAsStringSync();
    expect(
      settings,
      isNot(contains('if (!preferences.sideDoubleTapSeekEnabled)')),
    );
    final toggle = settings.indexOf('两侧双击快进/快退');
    final expand = settings.indexOf(
      'if (preferences.sideDoubleTapSeekEnabled)',
    );
    expect(toggle, greaterThan(0));
    expect(expand, greaterThan(toggle));
    expect(settings.indexOf('左侧双击'), greaterThan(expand));
    expect(settings.indexOf('右侧双击'), greaterThan(expand));
    expect(settings, contains('无操作（防误触）'));
    expect(settings, contains('双指双击开关弹幕'));
    final desktop = File('lib/features/home/home_settings_playback.dart')
        .readAsStringSync();
    expect(desktop, contains('_openGestureSettings(context)'));
    expect(desktop, contains('触屏手势与操作'));
  });

  test('鼠标与触屏走统一入口，双指开关受锁屏及弹幕可用性约束', () {
    final source = readDartLibrary('lib/features/player/player_page.dart');
    expect(
      source,
      contains('PlayerGestureMath.fullscreen(_isWindows, details.kind)'),
    );
    expect(source, contains('_toggleWindowsFullscreen();'));
    final up = source.substring(
      source.indexOf('void _videoPointerUp('),
      source.indexOf('void _onPinchZoomStart('),
    );
    for (final expected in [
      '_twoFinger.up(event)',
      '_canUseTouchGestures',
      '_hasDanmaku',
      'twoFingerDanmaku',
      '_toggleSessionDanmaku()',
    ]) {
      expect(up, contains(expected));
    }
    expect(source, contains('_setVideoZoom(1);'));
    expect(source, contains('Duration(milliseconds: 750)'));
  });
  test(
    'player uses one scale recognizer for single and multi-pointer gestures',
    () {
      final source = readDartLibrary('lib/features/player/player_page.dart');

      expect(source, contains('_onUnifiedScaleStart'));
      expect(source, contains('_onUnifiedScaleUpdate'));
      expect(source, contains('_onUnifiedScaleEnd'));
      expect(source, contains('details.pointerCount >= 2'));
      expect(source, isNot(contains('onHorizontalDragStart:')));
      expect(source, isNot(contains('onVerticalDragStart:')));
    },
  );
}
