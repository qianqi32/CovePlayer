import 'dart:io';

import 'package:cove_player/app/cove_fluent.dart';
import 'package:cove_player/app/windows_window_controls.dart';
import 'package:cove_player/features/player/windows_player_window.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../contracts/player_library_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('cove_player/window_control');

  testWidgets('播放器窗控在宽窗和窄窗均贴紧右缘', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final size in [const Size(1280, 720), const Size(980, 680)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [fluent.FluentLocalizations.delegate],
          home: CoveWindowsFluentTheme(
            child: Scaffold(
              body: Align(
                alignment: Alignment.topCenter,
                child: WindowsPlayerChrome(
                  title: '长片名' * 48,
                  subtitle: '本地文件 · MPV',
                  trailing: const [Text('49 KB/s'), Icon(Icons.push_pin)],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.fullscreen), findsOneWidget);
      expect(find.text('本地文件 · MPV'), findsOneWidget);
      expect(find.text('MPV'), findsNothing);
      final pill = tester.getRect(find.byType(CoveDesktopWindowPill));
      expect(size.width - pill.right, closeTo(14, .01));
      expect(
        tester.getTopLeft(find.byIcon(Icons.push_pin)).dx -
            tester.getTopRight(find.text('49 KB/s')).dx,
        inInclusiveRange(6, 8),
      );
    }
  });
  test(
    'Flutter sends structured detached-window commands to the runner',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return true;
          });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        CoveWindowsWindowControls.playerWindowMode.value =
            WindowsPlayerWindowMode.main;
        CoveWindowsWindowControls.playerWindowAlwaysOnTop.value = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      expect(
        await CoveWindowsWindowControls.setPlayerWindowMode(
          WindowsPlayerWindowMode.detached,
        ),
        isTrue,
      );
      expect(
        await CoveWindowsWindowControls.setPlayerWindowAlwaysOnTop(true),
        isTrue,
      );

      expect(calls[0].method, 'setPlayerWindowMode');
      expect(calls[0].arguments, 'detached');
      expect(calls[1].method, 'setPlayerWindowAlwaysOnTop');
      expect(calls[1].arguments, isTrue);
    },
  );

  test('detached mode does not overwrite the native topmost state', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    CoveWindowsWindowControls.playerWindowAlwaysOnTop.value = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => true);
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      CoveWindowsWindowControls.playerWindowMode.value =
          WindowsPlayerWindowMode.main;
      CoveWindowsWindowControls.playerWindowAlwaysOnTop.value = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await CoveWindowsWindowControls.setPlayerWindowMode(
      WindowsPlayerWindowMode.detached,
    );

    expect(CoveWindowsWindowControls.playerWindowAlwaysOnTop.value, isTrue);
  });

  test('runner reuses one Flutter view and returns the session on close', () {
    final runner = File('windows/runner/flutter_window.cpp').readAsStringSync();
    final header = File('windows/runner/flutter_window.h').readAsStringSync();
    final player = readPlayerLibrary();

    expect(runner, contains('class PlayerHostWindow : public Win32Window'));
    expect(runner, contains('flutter_controller_->view()->GetNativeWindow()'));
    expect(runner, contains('player_host_->SetChildContent('));
    expect(runner, contains('ReturnPlayerViewToMain(true)'));
    expect(runner, contains('NotifyPlayerWindowCloseRequested()'));
    expect(runner, contains('MONITOR_DEFAULTTONEAREST'));
    expect(runner, contains('GetDpiForWindow(reference_window)'));
    expect(runner, contains('HWND_TOPMOST'));
    expect(
      runner,
      contains('ApplyWindowPlacement(host, hidden_placement, 640, 400)'),
    );
    expect(header, contains('WINDOWPLACEMENT detached_placement_'));
    expect(player, contains('_onWindowsPlayerWindowCloseRequested'));
    expect(
      player,
      contains('if (mounted && !_isLeaving) unawaited(_leavePlayer())'),
    );
    expect(player, contains('await _endCurrentPlayback(_position)'));
    expect(
      RegExp(r'std::make_unique<flutter::FlutterViewController>\(')
          .allMatches(runner),
      hasLength(1),
    );
  });
}
