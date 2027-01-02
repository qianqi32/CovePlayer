import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/mdblist/mdblist_models.dart';
import '../../core/storage/playback_records.dart';
import 'media_item.dart';

class MediaRatingSnapshotStore {
  MediaRatingSnapshotStore({PlaybackRecords? records})
    : _records = records ?? PlaybackRecords('rating_snapshots_v1');
  static final shared = MediaRatingSnapshotStore();
  final PlaybackRecords _records;
  final _rows = <String, Map<String, dynamic>>{};
  final _aliases = <String, String>{};
  Future<void> _writes = Future.value();
  Timer? _saveTimer;
  static const fresh = Duration(hours: 12), stale = Duration(days: 30);

  List<String> keys(String server, MediaItem item) => [
    if (server.isNotEmpty) jsonEncode([server, item.id]),
    if (item.tmdbId?.isNotEmpty == true) 'tmdb:${item.type}:${item.tmdbId}',
    if (item.imdbId?.isNotEmpty == true) 'imdb:${item.imdbId}',
  ];

  Future<void> load() async {
    try {
      final rows = await _records.read();
      final sorted =
          rows.entries
              .where((e) => e.value is Map && e.value['used'] is int)
              .toList()
            ..sort(
              (a, b) => (a.value['used'] as int).compareTo(b.value['used']),
            );
      for (final row in sorted) {
        _put(row.key, Map<String, dynamic>.from(row.value as Map));
      }
    } on Object {
      debugPrint('评分快照读取失败');
    }
  }

  void _put(String key, Map<String, dynamic> row) {
    _rows.remove(key);
    _rows[key] = row;
    for (final alias in (row['keys'] as List).whereType<String>()) {
      _aliases[alias] = key;
    }
    if (_rows.length > 500) {
      final first = _rows.keys.first;
      _rows.remove(first);
      _aliases.removeWhere((_, id) => id == first);
    }
  }

  List<MdblistRating> read(List<String> keys, {Duration age = stale}) {
    final key = keys.map((k) => _aliases[k]).whereType<String>().firstOrNull;
    if (key == null) return const [];
    final row = _rows[key]!;
    final now = DateTime.now().millisecondsSinceEpoch;
    row['used'] = now;
    _put(key, row);
    return parseMdblistRatings(
      (row['ratings'] as List)
          .where((e) => e['at'] is int && now - e['at'] < age.inMilliseconds)
          .toList(),
    );
  }

  void merge(List<String> keys, List<MdblistRating> ratings) {
    if (keys.isEmpty || ratings.isEmpty) return;
    final id =
        keys.map((k) => _aliases[k]).whereType<String>().firstOrNull ??
        keys.first;
    final old = _rows[id];
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = {
      for (final row in (old?['ratings'] as List? ?? []))
        if (now - row['at'] < stale.inMilliseconds) row['source']: row,
      for (final rating in ratings)
        rating.source: {...rating.toJson(), 'at': now},
    };
    _put(id, {
      'used': now,
      'keys': {...keys, ...?old?['keys'] as List?}.toList(),
      'ratings': values.values.toList(),
    });
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), flush);
  }

  Future<void> flush() {
    _saveTimer?.cancel();
    _writes = _writes.then((_) => _records.save({..._rows})).catchError((
      Object e,
    ) {
      debugPrint('评分快照写入失败');
    });
    return _writes;
  }
}
