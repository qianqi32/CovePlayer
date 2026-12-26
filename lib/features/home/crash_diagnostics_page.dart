part of 'runtime_diagnostics_page.dart';

class _LogRow {
  const _LogRow(
    this.time,
    this.level,
    this.name,
    this.path,
    this.summary,
    this.full,
  );
  final DateTime time;
  final String level, name, path, summary, full;

  String get timestamp =>
      time.toLocal().toIso8601String().substring(5, 19).replaceFirst('T', ' ');

  Color get color => switch (level) {
    'CRASH' => const Color(0xFFAE1534),
    'ERROR' => const Color(0xFFFF3B30),
    'WARNING' => const Color(0xFFFF9500),
    _ => const Color(0xFF007AFF),
  };

  static Iterable<_LogRow> records(
    RuntimeDiagnosticLog log,
    CrashReporter reporter,
    bool detailed,
  ) sync* {
    for (final event in log.events) {
      final fields = event.fields;
      final path = [
        event.category.name,
        ?fields['engine'] ?? fields['method'],
      ].join(' · ');
      final text = fields.entries.map((e) => '${e.key}=${e.value}').join(' ');
      yield _LogRow(
        event.occurredAt,
        event.level.name.toUpperCase(),
        event.event,
        path,
        detailed ? text : fields['message'] ?? fields['error'] ?? text,
        event.toPlainText(),
      );
    }
    if (!detailed) return;
    for (final report in reporter.reports) {
      yield _LogRow(
        report.occurredAt,
        'CRASH',
        report.exceptionType,
        report.source.name,
        '${report.message}\n${report.stackTrace}',
        report.toPlainText(),
      );
    }
    final playback = PlaybackSupportBundle.captureForExport();
    if (playback != null) {
      final snapshot = playback.snapshot;
      yield _LogRow(
        snapshot.sampledAt ?? DateTime.now(),
        'INFO',
        '播放诊断',
        'playback · ${snapshot.engine}',
        playback.toPlainText(),
        playback.toPlainText(),
      );
    }
  }
}
