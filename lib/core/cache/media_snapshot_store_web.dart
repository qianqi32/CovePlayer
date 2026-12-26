import 'dart:convert';

import '../domain/server.dart';

/// 浏览器会话内共享快照，按服务器和账号隔离。
class MediaSnapshotStore {
  MediaSnapshotStore({Object? applicationSupportDirectory});

  static final _rows = <(String, String, String), (DateTime, String)>{};
  static bool _enabled = true;
  static Duration? _maximumAge = const Duration(days: 30);

  static void configure({
    required bool enabled,
    required Duration? maximumAge,
  }) {
    _enabled = enabled;
    _maximumAge = maximumAge;
    _expire();
  }

  static void _expire() {
    final age = _maximumAge;
    if (age == null) return;
    final cutoff = DateTime.now().subtract(age);
    _rows.removeWhere((_, value) => value.$1.isBefore(cutoff));
  }

  Future<Map<String, dynamic>?> read(Server server, String resourceKey) async {
    if (!_enabled) return null;
    _expire();
    final row = _rows[(server.id, server.userId, resourceKey)];
    return row == null ? null : jsonDecode(row.$2) as Map<String, dynamic>;
  }

  Future<void> write(
    Server server,
    String resourceKey,
    Map<String, dynamic> payload,
  ) async {
    if (!_enabled) return;
    _rows[(server.id, server.userId, resourceKey)] = (
      DateTime.now(),
      jsonEncode(payload),
    );
  }

  Future<void> remove(Server server, String resourceKey) async {
    _rows.remove((server.id, server.userId, resourceKey));
  }

  Future<int> cacheSizeBytes() async {
    _expire();
    return _rows.values.fold<int>(
      0,
      (sum, row) => sum + utf8.encode(row.$2).length,
    );
  }

  Future<void> clear() async => _rows.clear();
}
