import 'dart:ui' as ui;

import 'package:cove_player/app/cove_cupertino_design.dart';
import 'package:cove_player/app/cove_cupertino_scope.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final mode in AppBackgroundMode.values) {
      testWidgets('$brightness $mode keeps backdrop continuous', (
        tester,
      ) async {
        FlutterSecureStorage.setMockInitialValues({});
        final preferences = AppPreferences();
        await preferences.setAppBackgroundMode(mode);
        final picture = ui.PictureRecorder();
        Canvas(picture).drawColor(Colors.teal, BlendMode.src);
        final bytes = await tester.runAsync(() async {
          final image = await picture.endRecording().toImage(8, 8);
          return (await image.toByteData(format: ui.ImageByteFormat.png))!;
        });
        final artwork = ValueNotifier(
          CoveCupertinoArtwork(
            MemoryImage(bytes!.buffer.asUint8List()),
            Colors.teal,
          ),
        );
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: CoveCupertinoGeneralScope(
              preferences: preferences,
              notifier: artwork,
              child: RepaintBoundary(
                key: key,
                child: const Stack(
                  fit: StackFit.expand,
                  children: [
                    CoveCupertinoBackdrop(),
                    CovePinnedHeader(
                      header: SizedBox(height: 48),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                          width: 20,
                          height: double.infinity,
                          child: ColoredBox(color: Colors.red),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => precacheImage(artwork.value.image!, key.currentContext!),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<ShaderMask>(find.byType(ShaderMask)).blendMode,
          BlendMode.dstIn,
        );
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final pixels = await tester.runAsync(
          () async => (await (await boundary.toImage()).toByteData())!,
        );
        int green(int x, int y) =>
            pixels!.getUint8((y * boundary.size.width.toInt() + x) * 4 + 1);
        expect(green(40, 48), closeTo(green(40, 47), 2));
        expect(
          green(10, 48),
          closeTo(green(40, 48) * 11.5 / 12 + Colors.red.g * 255 * .5 / 12, 2),
        );
        expect(green(10, 60), closeTo(Colors.red.g * 255, 1));
      });
    }
  }
}
