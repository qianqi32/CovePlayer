import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/diagnostics/crash_report.dart';
import '../core/storage/app_data_directory.dart';

class MpvLogRotation {
  MpvLogRotation(this.directory);
  final Directory directory;
  static Future<MpvLogRotation> open() async {
    final root = await AppDataDirectory.shared.root();
    return MpvLogRotation(Directory('${root.cacheDirectory.path}/mpv-logs'));
  }

  static const maxBytes = 20 * 1024 * 1024;
  static const maxFiles = 10;

  Future<List<File>> files() async {
    if (!await directory.exists()) return [];
    final items = <(File, DateTime)>[];
    await for (final item in directory.list(followLinks: false)) {
      if (item is File &&
          RegExp(r'^mpv-\d+\.log$').hasMatch(item.uri.pathSegments.last)) {
        items.add((item, await item.lastModified()));
      }
    }
    items.sort((a, b) {
      final time = b.$2.compareTo(a.$2);
      return time != 0 ? time : b.$1.path.compareTo(a.$1.path);
    });
    return items.map((row) => row.$1).toList();
  }

  Future<void> rotate() async {
    int count = 0, total = 0;
    for (final file in await files()) {
      total += await file.length();
      if (++count > maxFiles || total > maxBytes) await file.delete();
    }
  }

  Future<void> clear() async {
    for (final file in await files()) {
      await file.delete();
    }
  }

  Future<String> read() async {
    await rotate();
    final buffer = StringBuffer();
    for (final file in await files()) {
      buffer.writeln(file.uri.pathSegments.last);
      for (final line in await file.readAsLines()) {
        buffer.writeln(_safe(line));
      }
    }
    return buffer.toString();
  }

  static String _safe(String line) => CrashSanitizer.redact(
    line.replaceAll(
      RegExp(
        r'(?:cookie|authorization|token|api[_-]?key)\s*[:=].*',
        caseSensitive: false,
      ),
      '<redacted>',
    ),
  );
  File? _current;
  int _bytes = 0;
  Future<void> append(String line) async {
    final bytes = utf8.encode('${_safe(line)}\n');
    if (_current == null || _bytes + bytes.length > maxBytes ~/ maxFiles) {
      await directory.create(recursive: true);
      _current = File(
        '${directory.path}/mpv-${DateTime.now().microsecondsSinceEpoch}.log',
      );
      _bytes = 0;
    }
    await _current!.writeAsBytes(bytes, mode: FileMode.append);
    if (_bytes == 0) await rotate();
    _bytes += bytes.length;
  }
}

Future<void> _queue = Future.value();
MpvLogRotation? _writer;
bool writingMpvLogs = false;
void recordMpvLog(String text, void Function() failed) {
  if (!writingMpvLogs) return;
  _queue = _queue
      .then((_) async {
        final writer = _writer ??= await MpvLogRotation.open();
        await writer.append(text);
      })
      .catchError((Object _) {
        writingMpvLogs = false;
        failed();
      });
}

Future<String> readMpvLogs() async {
  await _queue;
  return (await MpvLogRotation.open()).read();
}

Future<void> clearMpvLogs() async {
  final clear = _queue.then((_) async {
    _writer = null;
    await (await MpvLogRotation.open()).clear();
  });
  _queue = clear.catchError((Object _) {
    /* 清理错误由调用者显示。 */
  });
  return clear;
}
