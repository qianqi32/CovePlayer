import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/player_orientation_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlayerOrientationController', () {
    test('仅显示顶部状态栏，恢复前台保留手动方向，退出恢复系统栏', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: true);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );
      await controller.setAlwaysShowStatusBar(true);
      expect(platform.systemUiModes, isEmpty);
      await controller.enter();
      expect(platform.overlays, [SystemUiOverlay.top]);
      await controller.setScreenOrientation(PlayerScreenOrientation.portrait);
      await controller.refreshAutomaticOrientation();
      expect(platform.orientationRequests, hasLength(1));
      expect(platform.overlays, [SystemUiOverlay.top]);
      await controller.setAlwaysShowStatusBar(false);
      expect(platform.overlays, isNull);
      await controller.setAlwaysShowStatusBar(true);
      expect(platform.overlays, [SystemUiOverlay.top]);
      await controller.dispose();
      expect(platform.overlays, isNull);
      expect(platform.systemUiModes, [
        SystemUiMode.manual,
        SystemUiMode.manual,
        SystemUiMode.immersiveSticky,
        SystemUiMode.manual,
        SystemUiMode.edgeToEdge,
      ]);
    });

    test('uses sensor landscape when Android is locked to portrait', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: false);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );

      await controller.enter();

      expect(platform.sensorLandscapeRequests, 1);
      expect(platform.orientationRequests, isEmpty);
      expect(platform.systemUiModes, [SystemUiMode.immersiveSticky]);
      expect(controller.landscapeLocked, isFalse);
    });

    test('uses sensor landscape by default', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: true);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );

      await controller.enter();

      expect(platform.sensorLandscapeRequests, 1);
    });

    test('applies every explicit default orientation policy', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: true);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );

      await controller.setDefaultOrientation(
        PlayerDefaultOrientation.landscape,
      );
      expect(platform.orientationRequests.last, const [
        DeviceOrientation.landscapeLeft,
      ]);

      await controller.setDefaultOrientation(
        PlayerDefaultOrientation.sensorLandscape,
      );
      expect(platform.sensorLandscapeRequests, 1);

      await controller.setDefaultOrientation(PlayerDefaultOrientation.portrait);
      expect(platform.orientationRequests.last, const [
        DeviceOrientation.portraitUp,
      ]);

      await controller.setDefaultOrientation(
        PlayerDefaultOrientation.sensorPortrait,
      );
      expect(platform.orientationRequests.last, const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);

      await controller.setDefaultOrientation(PlayerDefaultOrientation.sensor);
      expect(platform.orientationRequests.last, DeviceOrientation.values);
    });

    test('uses video dimensions and falls back to fixed landscape', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: true);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );

      await controller.setDefaultOrientation(
        PlayerDefaultOrientation.video,
        videoWidth: 1080,
        videoHeight: 1920,
      );
      expect(platform.orientationRequests.last, const [
        DeviceOrientation.portraitUp,
      ]);

      await controller.setDefaultOrientation(PlayerDefaultOrientation.video);
      expect(platform.orientationRequests.last, const [
        DeviceOrientation.landscapeLeft,
      ]);
    });

    test('manual landscape remains an explicit override', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: false);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );
      await controller.enter();

      await controller.setLandscapeLocked(true);
      expect(controller.landscapeLocked, isTrue);
      expect(platform.sensorLandscapeRequests, 2);

      await controller.setLandscapeLocked(false);
      expect(controller.landscapeLocked, isFalse);
      expect(platform.sensorLandscapeRequests, 3);
    });

    test('dispose wins over a pending automatic orientation request', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: true);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: true,
      );

      final entering = controller.enter();
      final disposing = controller.dispose();
      await Future.wait([entering, disposing]);

      expect(platform.browseOrientationRestoreRequests, 1);
      expect(platform.orientationRequests, isEmpty);
      expect(platform.systemUiModes, [SystemUiMode.edgeToEdge]);
    });

    test('does not invoke Android channels on unsupported platforms', () async {
      final platform = _FakeOrientationPlatform(autoRotateEnabled: true);
      final controller = PlayerOrientationController(
        platform: platform,
        isAndroid: false,
      );

      await controller.enter();
      await controller.setLandscapeLocked(true);
      await controller.dispose();

      expect(platform.autoRotateQueries, 0);
      expect(platform.browseOrientationRestoreRequests, 0);
      expect(platform.orientationRequests, isEmpty);
      expect(platform.systemUiModes, isEmpty);
    });
  });
}

class _FakeOrientationPlatform implements PlayerOrientationPlatform {
  _FakeOrientationPlatform({required this.autoRotateEnabled});

  final bool autoRotateEnabled;
  final orientationRequests = <List<DeviceOrientation>>[];
  final systemUiModes = <SystemUiMode>[];
  List<SystemUiOverlay>? overlays;
  var sensorLandscapeRequests = 0;
  var browseOrientationRestoreRequests = 0;
  var autoRotateQueries = 0;

  @override
  Future<bool> isAutoRotateEnabled() {
    autoRotateQueries++;
    return Future<bool>.value(autoRotateEnabled);
  }

  @override
  Future<void> setSensorLandscapeOrientation() async {
    sensorLandscapeRequests++;
  }

  @override
  Future<void> restoreBrowseOrientation() async {
    browseOrientationRestoreRequests++;
  }

  @override
  Future<void> setEnabledSystemUIMode(
    SystemUiMode mode, {
    List<SystemUiOverlay>? overlays,
  }) async {
    this.overlays = overlays;
    systemUiModes.add(mode);
  }

  @override
  Future<void> setPreferredOrientations(
    List<DeviceOrientation> orientations,
  ) async {
    orientationRequests.add(List<DeviceOrientation>.of(orientations));
  }
}
