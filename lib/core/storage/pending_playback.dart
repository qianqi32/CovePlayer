import 'dart:convert';

import 'playback_records.dart';

/// 由各服务自己的串行写入队列调用。每个作品只保留最后一次暂停或停止。
class PendingPlayback {
  PendingPlayback(String prefix)
    : _store = PlaybackRecords('${prefix}_pending_playback_v1');
  final PlaybackRecords _store;
  Map<String, dynamic> _rows = {};
  int get length => _rows.length;
  Iterable<MapEntry<String, dynamic>> get entries => _rows.entries.toList();

  Future<void> load() async {
    _rows = await _store.read();
  }

  Future<void> clear() async {
    await _store.clear();
    _rows = {};
  }

  Future<void> update(String key, Map<String, dynamic>? row) async {
    if (row == null && !_rows.containsKey(key)) return;
    final next = {..._rows}..remove(key);
    if (row != null) next[key] = row;
    await _store.save(next, changed: key);
    _rows = next;
  }

  Future<void> send(
    Map<String, Object?> media,
    String action,
    double progress,
    Future<void> Function() submit,
  ) async {
    final key = jsonEncode(media);
    if (action == 'start') {
      await update(key, null);
    } else {
      await update(key, {
        'media': media,
        'action': action,
        'progress': progress,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    await submit();
    await update(key, null);
  }
}
