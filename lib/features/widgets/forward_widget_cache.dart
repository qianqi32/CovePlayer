import 'dart:convert';
import 'dart:io';

import 'forward_widget_metadata.dart';

String redactWidgetLog(String line) {
  final clean = line
      .replaceAllMapped(
        RegExp(r'https?://[^\s"<>]+', caseSensitive: false),
        (m) => m[0]!
            .split(RegExp('[?#]'))
            .first
            .replaceFirst(RegExp(r'//[^/]+@'), '//'),
      )
      .replaceAll(
        RegExp(
          r'(token|authorization|cookie|password|api[_-]?key|bearer|secret).*',
          dotAll: true,
          caseSensitive: false,
        ),
        '[已隐藏]',
      );
  return clean.length <= 512 ? clean : clean.substring(0, 512);
}

class ForwardSharedCache {
  ForwardSharedCache(Directory root)
    : file = File('${root.path}/forward_shared.json');
  final File file;
  ForwardMap _data = {};
  ForwardMap get data => _data;
  Future<void> read() async {
    if (await file.exists()) _data = jsonDecode(await file.readAsString());
  }

  // 每次只提交本次执行改动的键，避免并行任务覆盖其他组件的写入。
  Future<void> apply(List changes) async {
    if (changes.isEmpty) return;
    final next = {
      for (final e in _data.entries) e.key: Map<String, dynamic>.from(e.value),
    };
    for (final change in changes) {
      if (change is! List ||
          change.length != 3 ||
          change[0] is! String ||
          change[1] is! String) {
        throw const FormatException('共享缓存格式错误');
      }
      final group = next.putIfAbsent(change[0], () => {});
      if (change[2] == null) {
        group.remove(change[1]);
      } else {
        group[change[1]] = change[2];
      }
      if (group.isEmpty) next.remove(change[0]);
    }
    final bytes = utf8.encode(jsonEncode(next));
    if (bytes.length > 512 * 1024) throw const FormatException('共享缓存超过 512 KB');
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    _data = next;
  }
}

class ForwardResultCache {
  final _values = <String, (DateTime, dynamic)>{};
  final _failures = <String, DateTime>{};
  void clear() {
    _values.clear();
    _failures.clear();
  }

  Future<dynamic> execute(
    String key, {
    required bool force,
    required int retries,
    required int seconds,
    required Future<dynamic> Function() run,
  }) async {
    final cached = _values[key];
    final now = DateTime.now();
    if (!force) {
      if (cached != null && cached.$1.isAfter(now)) return cached.$2;
      if (_failures[key]?.isAfter(now) == true) {
        throw const FormatException('组件暂时不可用，请稍后重试');
      }
    }
    for (var attempt = 0; ; attempt++) {
      try {
        final result = await run();
        _failures.remove(key);
        if (seconds > 0) {
          if (_values.length >= 64) _values.remove(_values.keys.first);
          _values[key] = (
            DateTime.now().add(Duration(seconds: seconds.clamp(1, 86400))),
            result,
          );
        }
        return result;
      } on Exception {
        if (attempt < retries) {
          await Future<void>.delayed(
            Duration(milliseconds: 250 * (attempt + 1)),
          );
          continue;
        }
        if (cached != null && cached.$1.isBefore(DateTime.now())) {
          return cached.$2;
        }
        if (cached == null) {
          if (_failures.length >= 64) _failures.remove(_failures.keys.first);
          _failures[key] = DateTime.now().add(const Duration(minutes: 2));
        }
        rethrow;
      }
    }
  }
}
