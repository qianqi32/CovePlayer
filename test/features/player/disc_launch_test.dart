import 'package:cove_player/app/cove_motion.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/cove_disc_launch_transition.dart';
import 'package:cove_player/features/player/player_device_status.dart';
import 'package:cove_player/features/player/rolling_duration_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _Player extends StatefulWidget {
  const _Player(this.start, this.rotate, this.restore);
  final VoidCallback start;
  final VoidCallback rotate;
  final VoidCallback restore;
  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  @override
  void initState() {
    super.initState();
    widget.start();
    CoveDiscLaunchTransition.whenOrientationReady(
      context,
      widget.rotate,
      onExit: () async => widget.restore(),
    );
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.blue);
}

Widget _scope(Widget child, {bool disabled = false, bool reduced = false}) =>
    MediaQuery(
      data: MediaQueryData(
        size: const Size(390, 844),
        disableAnimations: disabled,
      ),
      child: CoveMotionScope(
        preference: reduced
            ? AppMotionPreference.reduced
            : AppMotionPreference.standard,
        pageTransition: AppPageTransition.system,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: child),
        ),
      ),
    );

void main() {
  test('两个动效默认开启，兼容旧配置，分别保存并参与值比较', () {
    const original = PlayerUiPreferences();
    expect(original.discLaunchTransition, isTrue);
    expect(original.rollingDurationDigits, isTrue);
    final old = original.toJson()
      ..remove('discLaunchTransition')
      ..remove('rollingDurationDigits');
    expect(PlayerUiPreferences.fromJson(old), original);
    for (final value in [
      original.copyWith(discLaunchTransition: false),
      original.copyWith(rollingDurationDigits: false),
    ]) {
      expect(value, isNot(original));
      final restored = PlayerUiPreferences.fromJson(value.toJson());
      expect(restored, value);
      expect(restored.hashCode, value.hashCode);
    }
  });

  for (final early in [false, true]) {
    testWidgets('无封面立即起播，黑场后转屏，完整出仓或提前取消 early=$early', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: nav, home: const SizedBox()),
      );
      var starts = 0, rotations = 0, blackouts = 0, exits = 0, restores = 0;
      final route = CovePlayerRoute<void>(
        preference: AppMotionPreference.standard,
        discLaunch: CoveDiscLaunchConfig(
          onBlackoutReady: () => blackouts++,
          onExitStarted: () => exits++,
        ),
        builder: (_) =>
            _Player(() => starts++, () => rotations++, () => restores++),
      );
      expect(route.transitionDuration.inMilliseconds, 840);
      expect(route.reverseTransitionDuration.inMilliseconds, 520);
      nav.currentState!.push(route);
      await tester.pump();
      expect(starts, 1);
      expect(rotations, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CoveDiscLaunchTransition), findsOneWidget);
      if (!early) {
        await tester.pump(const Duration(milliseconds: 370));
        expect(blackouts, 0);
        expect(rotations, 0);
        await tester.pump(const Duration(milliseconds: 10));
        await tester.pump();
        expect(blackouts, 1);
        expect(rotations, 1);
        await tester.pump(const Duration(milliseconds: 250));
      }
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(exits, early ? 0 : 1);
      expect(restores, 0);
      CoveDiscLaunchTransition.whenOrientationReady(
        tester.element(find.byType(_Player)),
        () => rotations++,
      );
      if (early) {
        expect(
          find.ancestor(
            of: find.byType(_Player),
            matching: find.byType(FadeTransition),
          ),
          findsWidgets,
        );
        await tester.pump(const Duration(milliseconds: 220));
        await tester.pump();
        expect(find.byType(_Player), findsNothing);
      } else {
        await tester.pump(const Duration(milliseconds: 80));
        expect(find.byType(CoveDiscLaunchTransition), findsOneWidget);
        expect(restores, 1);
        // 在圆角窗口展开时，播放层必须完全透明。
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(CoveDiscLaunchTransition), findsOneWidget);
        final layer = tester.widget<Opacity>(
          find
              .ancestor(
                of: find.byType(_Player),
                matching: find.byType(Opacity),
              )
              .first,
        );
        expect(layer.opacity, 0);
        final mask = find
            .descendant(
              of: find.byType(CoveDiscLaunchTransition),
              matching: find.byType(CustomPaint),
            )
            .first;
        expect(
          mask,
          paints..path(
            includes: const [Offset(2, 2)],
            excludes: const [Offset(195, 422)],
          ),
        );
      }
      expect(starts, 1);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      expect(rotations, early ? 0 : 1);
      expect(blackouts, early ? 0 : 1);
      expect(exits, early ? 0 : 1);
      expect(restores, early ? 0 : 1);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('关闭、音频、减少动态效果和 immediate 均不显示光盘', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = AppPreferences();
    expect(CoveDiscLaunchConfig.forVideo(prefs, audio: true), isNull);
    await prefs.setPlayerUiPreferences(
      const PlayerUiPreferences(discLaunchTransition: false),
    );
    final disabled = CoveDiscLaunchConfig.forVideo(prefs, audio: false);
    expect(disabled, isNull);
    const config = CoveDiscLaunchConfig();
    for (final mode in ['disabled', 'reduced', 'immediate', 'system']) {
      final route = CovePlayerRoute<void>(
        builder: (_) => const SizedBox(),
        preference: mode == 'reduced'
            ? AppMotionPreference.reduced
            : AppMotionPreference.standard,
        discLaunch: mode == 'disabled' ? disabled : config,
        immediate: mode == 'immediate',
      );
      await tester.pumpWidget(
        _scope(
          Builder(
            builder: (context) => route.buildTransitions(
              context,
              const AlwaysStoppedAnimation(.3),
              kAlwaysDismissedAnimation,
              const SizedBox(),
            ),
          ),
          disabled: mode == 'system',
        ),
      );
      expect(find.byType(CoveDiscLaunchTransition), findsNothing);
      if (mode != 'system') expect(find.byType(FadeTransition), findsOneWidget);
      route.dispose();
    }
  });

  testWidgets('放映光束和二次缓冲圆环保留网速，减少动态时停止循环', (tester) async {
    for (final startup in [true, false]) {
      final view = PlayerBufferingIndicator(
        status: const PlayerDeviceStatus(receiveBytesPerSecond: 2048),
        isStartup: startup,
      );
      await tester.pumpWidget(_scope(view));
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        tester.getSize(find.byType(CustomPaint)),
        startup ? const Size(120, 72) : const Size.square(34),
      );
      if (startup) {
        expect(
          find.byType(CustomPaint),
          paints..path(
            includes: const [Offset(30, 36), Offset(47, 45)],
            excludes: const [Offset(55, 37), Offset(25, 49)],
          ),
        );
      }
      expect(find.text('2 KB/s'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      for (final system in [true, false]) {
        await tester.pumpWidget(
          _scope(view, disabled: system, reduced: !system),
        );
        await tester.pump();
        expect(tester.binding.transientCallbackCount, 0);
      }
    }
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('只有变化的位上下滚动，拖动、隐藏或减少动态时立即切换', (tester) async {
    Future<void> show(
      String text, {
      bool seek = false,
      bool enabled = true,
      bool reduced = false,
      bool system = false,
    }) => tester.pumpWidget(
      _scope(
        RollingDurationText(
          text,
          style: const TextStyle(fontSize: 12),
          enabled: enabled,
          isSeeking: seek,
        ),
        reduced: reduced,
        disabled: system,
      ),
    );
    await show('01:29');
    await show('01:30');
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ClipRect), findsNWidgets(2));
    expect(find.text(':'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('3')).dy,
      greaterThan(tester.getTopLeft(find.text('2')).dy),
    );
    await tester.pumpAndSettle();
    await show('01:29');
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      tester.getTopLeft(find.text('2')).dy,
      lessThan(tester.getTopLeft(find.text('3')).dy),
    );
    await show('01:15', seek: true);
    expect(find.text('01:15'), findsOneWidget);
    await show('01:16', enabled: false);
    expect(find.text('01:16'), findsOneWidget);
    await show('-01:17', reduced: true);
    expect(find.text('-01:17'), findsOneWidget);
    await show('1:23:17', system: true);
    expect(find.text('1:23:17'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });
}
