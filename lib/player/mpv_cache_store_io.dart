import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 只管理 MPV 在线缓存目录。磁盘操作串行化，网络读取在锁外进行。
class MpvCacheStore {
  static Future<void> _tail = Future.value();
  static Directory? _directory;
  static final _lengths = <String, int>{};
  static int _bytes = 0;

  static Future<T> _run<T>(Future<T> Function(Directory) action) {
    final result = _tail.then((_) async {
      if (_directory == null) {
        final parent = await getApplicationCacheDirectory();
        final dir = await Directory('${parent.path}/mpv_online_v1')
            .create(recursive: true);
        final files = <String, FileStat>{};
        await for (final entry in dir.list(followLinks: false)) {
          if (entry is! File) continue;
          final key = entry.uri.pathSegments.last;
          if (!RegExp(r'^[0-9a-f]{32}_[0-9]+[.]block$').hasMatch(key)) continue;
          files[key] = await entry.stat();
        }
        final entries = files.entries.toList()
          ..sort((a, b) => a.value.modified.compareTo(b.value.modified));
        for (final entry in entries) {
          _lengths[entry.key] = entry.value.size;
          _bytes += entry.value.size;
        }
        _directory = dir;
      }
      return action(_directory!);
    });
    _tail = result.then<void>(
      (_) {},
      onError: (Object _) {
        _directory = null;
        _lengths.clear();
        _bytes = 0;
      },
    );
    return result;
  }

  static Future<int> usage() => _run((_) async => _bytes);

  static Future<void> _remove(Directory dir, String key) async {
    final file = File('${dir.path}/$key');
    if (await file.exists()) await file.delete();
    _bytes -= _lengths.remove(key) ?? 0;
  }

  static Future<void> trim(int limit) => _run((dir) async {
    while (_bytes > limit && _lengths.isNotEmpty) {
      await _remove(dir, _lengths.keys.first);
    }
  });

  static Future<Uint8List?> read(String key, int expected) => _run((dir) async {
    if (!_lengths.containsKey(key)) return null;
    final file = File('${dir.path}/$key');
    if (!await file.exists() || await file.length() != expected) {
      await _remove(dir, key);
      return null;
    }
    final data = await file.readAsBytes();
    if (data.length != expected) throw const FileSystemException('MPV 缓存长度变化');
    _lengths.remove(key);
    _lengths[key] = expected;
    return data;
  });

  static Future<void> write(String key, Uint8List bytes, int limit) =>
      _run((dir) async {
        if (_lengths.containsKey(key) || bytes.length > limit) return;
        while (_bytes + bytes.length > limit && _lengths.isNotEmpty) {
          await _remove(dir, _lengths.keys.first);
        }
        final path = '${dir.path}/$key';
        final partial = File('$path.$pid.part');
        try {
          await partial.writeAsBytes(bytes);
          await partial.rename(path);
          _lengths[key] = bytes.length;
          _bytes += bytes.length;
        } finally {
          if (await partial.exists()) await partial.delete();
        }
      });
}
