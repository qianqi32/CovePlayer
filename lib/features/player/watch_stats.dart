import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter/foundation.dart';

import '../../core/storage/app_data_directory.dart';
import '../../core/storage/media_database.dart';
import '../library/media_item.dart';

Future<MediaDatabase> _db() async => MediaDatabase.open(
  await AppDataDirectory.shared.applicationSupportDirectory(),
);
String watchDay(DateTime at) => at.toIso8601String().split('T').first;
Iterable<({String day, int hour, int ms})> watchBuckets(
  DateTime end,
  int ms,
) sync* {
  var cursor = end.subtract(Duration(milliseconds: ms));
  while (cursor.isBefore(end)) {
    final boundary = DateTime(
      cursor.year,
      cursor.month,
      cursor.day,
      cursor.hour + 1,
    );
    final next = boundary.isBefore(end) ? boundary : end;
    yield (
      day: watchDay(cursor),
      hour: cursor.hour,
      ms: next.difference(cursor).inMilliseconds,
    );
    cursor = next;
  }
}

class WatchClock {
  int? _previous;
  int _at = 0;
  void reset() => _previous = null;
  int sample(int now, int position, double speed, bool active) {
    final before = _previous;
    final elapsed = now - _at;
    _previous = active ? position : null;
    _at = now;
    if (before == null ||
        !active ||
        elapsed <= 0 ||
        elapsed > 3000 ||
        speed <= 0) {
      return 0;
    }
    final moved = (position - before) / speed;
    if (moved <= 0 || moved > elapsed + 600) return 0;
    return moved.round().clamp(0, elapsed);
  }
}

class WatchRecorder {
  WatchRecorder({this.database});
  static final _changes = StreamController<String>.broadcast();
  static Stream<String> get changes => _changes.stream;

  static Future<Map<String, DateTime>> lastPlayedTimes(
    String server,
    Iterable<String> items,
  ) async {
    final keys = {
      for (final id in items) jsonEncode([server, id]): id,
    };
    if (keys.isEmpty) return {};
    final db = await _db();
    final rows = await db
        .customSelect(
          'SELECT media_id, MAX(updated_at) AS latest FROM watch_stats_sessions '
          'WHERE media_id IN (${List.filled(keys.length, '?').join(',')}) GROUP BY media_id',
          variables: keys.keys.map((key) => Variable(key)).toList(),
        )
        .get();
    final result = <String, DateTime>{};
    for (final row in rows) {
      final id = keys[row.read<String>('media_id')]!;
      result[id] = DateTime.fromMillisecondsSinceEpoch(
        row.read<int>('latest'),
        isUtc: true,
      );
    }
    return result;
  }

  final MediaDatabase? database;
  Future<void> get pendingWrites => _queue;
  final clock = WatchClock();
  String? _key;
  int _started = 0, _sequence = 0;
  final _buckets = <({String day, int hour}), int>{};
  int _pending = 0;
  Future<void> _queue = Future.value();
  MediaItem? _item;
  String _server = '';
  int _position = 0, _duration = 0, _lastAt = 0;
  void tick(
    String server,
    MediaItem item,
    int position,
    int duration,
    double speed,
    bool active,
    DateTime now,
  ) {
    final key = jsonEncode([server, item.id]);
    if (_key != key) {
      flush();
      clock.reset();
      _key = key;
      _started = now.microsecondsSinceEpoch;
      _sequence = 0;
      _item = item;
      _server = server;
    }
    final delta = clock.sample(
      now.millisecondsSinceEpoch,
      position,
      speed,
      active,
    );
    if (delta > 0) {
      _lastAt = now.millisecondsSinceEpoch;
      _position = position;
      _duration = duration;
      _pending += delta;
      for (final bucket in watchBuckets(now, delta)) {
        _buckets.update(
          (day: bucket.day, hour: bucket.hour),
          (v) => v + bucket.ms,
          ifAbsent: () => bucket.ms,
        );
      }
    }
    if (_pending >= 5000 || !active) flush();
  }

  void flush() {
    if (_pending == 0) return;
    final buckets = Map.of(_buckets);
    _buckets.clear();
    _pending = 0;
    final key = _key!,
        item = _item!,
        server = _server,
        start = _started,
        position = _position,
        duration = _duration;
    final sequence = ++_sequence;
    final at = _lastAt;
    final session = '$key:$start';
    _queue = _queue
        .then((_) async {
          final db = database ?? await _db();
          await db.transaction(() async {
            if (sequence == 1) {
              await db.customStatement(
                'INSERT OR REPLACE INTO watch_stats_media VALUES(?,?,?,?,?,?)',
                [
                  key,
                  item.name,
                  item.type,
                  server,
                  jsonEncode(item.toItemSnapshotJson()),
                  at,
                ],
              );
            }
            await db.customStatement(
              'INSERT OR REPLACE INTO watch_stats_sessions VALUES(?,?,?,?,?,?,?)',
              [session, key, start ~/ 1000, at, position, duration, sequence],
            );
            for (final e in buckets.entries) {
              await db.customStatement(
                '''INSERT INTO watch_stats_time VALUES(?,?,?,?,?,?)
            ON CONFLICT(session_id,day,hour) DO UPDATE SET effective_ms=effective_ms+excluded.effective_ms,
            last_at=excluded.last_at,position_ms=excluded.position_ms''',
                [session, e.key.day, e.key.hour, e.value, at, position],
              );
            }
          });
          _changes.add(server);
        })
        .catchError((Object e) {
          debugPrint('观影统计写入失败：${e.runtimeType}');
        });
  }
}

class WatchDayEntry {
  WatchDayEntry(
    this.server,
    this.item,
    this.day,
    this.ms,
    this.position,
    this.duration,
  );
  final String server, day;
  final MediaItem item;
  final int ms, position, duration;
  static Future<List<WatchDayEntry>> load(
    Set<String> ids, {
    MediaDatabase? database,
  }) async {
    final db = database ?? await _db();
    final rows = await db.customSelect(
      '''SELECT m.resource_id,m.snapshot,t.day,sum(t.effective_ms) AS total,
      t.position_ms,s.duration_ms,max(t.last_at) AS latest FROM watch_stats_time t
      JOIN watch_stats_sessions s ON s.id=t.session_id JOIN watch_stats_media m ON m.id=s.media_id
      GROUP BY t.day,m.id ORDER BY latest DESC''',
    ).get();
    final entries = <WatchDayEntry>[];
    for (final row in rows) {
      final server = row.read<String>('resource_id');
      if (!ids.contains(server)) continue;
      final snapshot = row.read<String>('snapshot');
      final MediaItem item;
      try {
        item = MediaItem.fromSnapshotJson(jsonDecode(snapshot));
      } catch (error) {
        debugPrint('跳过损坏的观影快照：${error.runtimeType}');
        continue;
      }
      entries.add(
        WatchDayEntry(
          server,
          item,
          row.read('day'),
          row.read('total'),
          row.read('position_ms'),
          row.read('duration_ms'),
        ),
      );
    }
    return entries;
  }
}
