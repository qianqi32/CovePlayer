import 'dart:convert';

import 'cove_secure_storage.dart';
import 'playback_records_stub.dart'
    if (dart.library.io) 'playback_records_io.dart'
    as platform;

/// 按旧键惰性迁移，完整写入成功前保留原记录。
class PlaybackRecords {
  PlaybackRecords(this.key);
  final String key;
  static final _loading = <String, Future<Map<String, dynamic>>>{};

  Future<Map<String, dynamic>> read() => _loading.putIfAbsent(
    key,
    () => _read().whenComplete(() {
      _loading.remove(key);
    }),
  );

  Future<Map<String, dynamic>> _read() async {
    final rows = await platform.read(key);
    if (rows != null) return rows;
    final legacy = await coveSecureStorage.read(key: key);
    if (legacy == null) return {};
    final decoded = jsonDecode(legacy);
    final values = decoded is List && key.endsWith('_pending_history')
        ? {for (var i = 0; i < decoded.length; i++) i.toString(): decoded[i]}
        : decoded as Map<String, dynamic>;
    await platform.write(key, values);
    await coveSecureStorage.delete(key: key);
    return values;
  }

  Future<void> save(Map<String, dynamic> rows, {String? changed}) =>
      platform.write(key, rows, changed: changed);

  Future<List<dynamic>> readQueue() async {
    final rows = await read();
    return [for (var i = 0; i < rows.length; i++) rows[i.toString()]!];
  }

  Future<void> saveQueue(List<dynamic> values) =>
      save({for (var i = 0; i < values.length; i++) i.toString(): values[i]});

  Future<void> clear() async {
    await save({});
    await coveSecureStorage.delete(key: key);
  }
}
