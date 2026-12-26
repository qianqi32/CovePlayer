import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('关于页合并连接检查，崩溃提示直达详细日志', () {
    String read(String file) =>
        File('lib/features/home/$file.dart').readAsStringSync();
    final about = read('about_page');
    expect(about, contains("title: '连接诊断'"));
    expect(about, contains("title: '日志'"));
    expect(about, isNot(contains('诊断中心')));
    expect(read('network_diagnostics_page'), contains('媒体库访问'));
    expect(
      read('network_diagnostics_page'),
      contains('runNetworkDiagnostics('),
    );
    expect(
      read('home_page'),
      contains('RuntimeDiagnosticsPage(detailed: true)'),
    );
    final runtime = read('runtime_diagnostics_page');
    expect(runtime, contains('markReviewed()'));
    expect(runtime, contains('_reporter.clearReports()'));
    expect(runtime, contains('_log.clear()'));
    expect(runtime, contains('_reporter.remoteAvailable'));
    expect(read('crash_diagnostics_page'), contains('report.stackTrace'));
  });
}
