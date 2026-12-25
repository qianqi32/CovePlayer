import 'dart:convert';

import 'cove_secure_storage.dart';
import 'playback_records_stub.dart'
    if (dart.library.io) 'playback_records_io.dart'
    as platform;

/// 按旧键惰性迁移，完整写入成功前保留原记录。
class PlaybackRecords {
  PlaybackRecords(this.key, {this.shards = 1});
  final String key;
  final int shards;
  static final _loading = <String, Future<Map<String, dynamic>>>{};

  Future<Map<String, dynamic>> read() => _loading.putIfAbsent(
    key,
    () => _read().whenComplete(() {
      _loading.remove(key);
    }),
  );

  Future<Map<String, dynamic>> _read() async {
    final rows = await platform.read(key, shards);
    if (rows != null) return rows;
    final legacy = await coveSecureStorage.read(key: key);
    if (legacy == null) return {};
    final values = jsonDecode(legacy) as Map<String, dynamic>;
    await platform.write(key, values, shards);
    await coveSecureStorage.delete(key: key);
    return values;
  }

  Future<void> save(Map<String, dynamic> rows, {String? changed}) =>
      platform.write(key, rows, shards, changed: changed);

  Future<void> clear() async {
    await save({});
    await coveSecureStorage.delete(key: key);
  }
}
