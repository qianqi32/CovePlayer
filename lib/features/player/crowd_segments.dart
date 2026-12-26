import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/storage/media_database.dart';
import '../../core/storage/app_data_directory.dart';
import 'playback_target.dart';

class CrowdSegments {
  static const ttl = Duration(days: 7);
  static List<MediaSegment> parse(Object? json) {
    final result = <MediaSegment>[];
    Duration? time(Map row, String key) {
      final ms = num.tryParse('${row['${key}_ms']}');
      final seconds = num.tryParse(
        '${row[key] ?? row['${key}_time'] ?? row['${key}_sec'] ?? row['${key}_seconds']}',
      );
      final value = ms ?? (seconds == null ? null : seconds * 1000);
      return value == null || !value.isFinite || value < 0 || value > 86400000
          ? null
          : Duration(milliseconds: value.round());
    }

    void visit(Object? node, [String? label]) {
      if (node is List) {
        for (final row in node) {
          visit(row, label);
        }
        return;
      }
      if (node is! Map) return;
      final type = switch (('${node['type'] ?? label}').toLowerCase()) {
        'intro' || 'opening' || 'recap' => 'Intro',
        'outro' || 'credits' || 'ending' => 'Outro',
        _ => null,
      };
      if (type != null) {
        final start = time(node, 'start'), end = time(node, 'end');
        if (start != null && end != null && end > start) {
          result.add(MediaSegment(type: type, start: start, end: end));
        }
      }
      for (final key in [
        'data',
        'segments',
        'intro',
        'outro',
        'recap',
        'credits',
        'opening',
        'ending',
      ]) {
        if (node.containsKey(key)) visit(node[key], key);
      }
    }

    visit(json);
    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }

  static Future<List<MediaSegment>> lookup({
    String? tmdb,
    String? imdb,
    int? season,
    int? episode,
    MediaDatabase? database,
    http.Client? client,
  }) async {
    if (tmdb == null && imdb == null) return [];
    final params = {
      'tmdb_id': ?tmdb,
      'imdb_id': ?imdb,
      if (season != null) 'season': '$season',
      if (episode != null) 'episode': '$episode',
    };
    final key = jsonEncode(params);
    final db =
        database ??
        await MediaDatabase.open(
          await AppDataDirectory.shared.applicationSupportDirectory(),
        );
    final cached = await db.snapshot('crowd_segments', '', key, ttl);
    if (cached != null) return parse(cached);
    final httpClient = client ?? http.Client();
    try {
      for (final url in [
        'https://api.theintrodb.org/v3/media',
        'https://api.introdb.app/segments',
      ]) {
        try {
          final query = Map.of(params);
          if (url.contains('theintrodb.org') && tmdb != null) {
            query.remove('imdb_id');
          }
          if (url.contains('introdb.app') && imdb != null) {
            query.remove('tmdb_id');
          }
          final response = await httpClient
              .get(Uri.parse(url).replace(queryParameters: query))
              .timeout(const Duration(seconds: 3));
          if (response.statusCode != 200) continue;
          final rows = parse(jsonDecode(utf8.decode(response.bodyBytes)));
          if (rows.isEmpty) continue;
          await db.writeSnapshot('crowd_segments', '', key, DateTime.now(), {
            'segments': [
              for (final r in rows)
                {
                  'type': r.type,
                  'start_ms': r.start.inMilliseconds,
                  'end_ms': r.end.inMilliseconds,
                },
            ],
          });
          return rows;
        } on Exception {
          continue;
        }
      }
      return [];
    } finally {
      if (client == null) httpClient.close();
    }
  }
}
