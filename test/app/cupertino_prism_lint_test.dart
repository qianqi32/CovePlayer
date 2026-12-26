import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Cupertino 控件和玻璃渲染统一走 Prism', () {
    final forbidden = RegExp(
      r'\bCupertino(?:Switch|AlertDialog)\b|liquid_'
      'glass_widgets',
    );
    final files = [
      File('pubspec.yaml'),
      ...Directory('lib')
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart')),
    ];
    final violations = <String>[];
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final match = forbidden.firstMatch(lines[i]);
        if (match != null) {
          violations.add('${file.path}:${i + 1} ${match[0]}');
        }
      }
    }
    expect(violations, isEmpty);
  });
}
