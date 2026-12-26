import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('runtime diagnostics page exposes filtering and support actions', () {
    final page = File('lib/features/home/runtime_diagnostics_page.dart')
        .readAsStringSync();

    expect(page, contains('增强日志模式'));
    for (final entry in [
      '级别筛选',
      '解析视图',
      '自动换行',
      '运行日志',
      '详细日志',
      '立即清空日志',
      'prism.SearchField',
      'prism.SegmentedControl',
      'CRASH',
      '_copy(',
    ]) {
      expect(page, contains(entry));
    }
    expect(page, isNot(contains('AppleMaterialDiagnostics')));
    expect(page, contains('_exportSupportBundle'));
    expect(page, contains('exportDiagnosticText'));
    expect(page, contains('PlaybackSupportBundle.captureForExport()'));
    expect(page, contains('_reporter.exportPlainText()'));
    expect(page, contains('_clear()'));
  });
}
