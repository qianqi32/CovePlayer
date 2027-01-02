import 'dart:convert';

import '../../core/mdblist/mdblist_models.dart';
import '../../core/network/cove_http_client.dart';

class DoubanPublicRating {
  static final _active = <String, Future<MdblistRating?>>{};
  static final _miss = <String, DateTime>{};

  static Future<MdblistRating?> lookup(String id, bool series) async {
    if (!RegExp(r'^\d{1,14}$').hasMatch(id)) return null;
    if (_active.containsKey(id)) return _active[id];
    final now = DateTime.now();
    _miss.removeWhere((_, until) => !until.isAfter(now));
    if (_miss.containsKey(id) || _active.length >= 2) return null;
    final task = _query(id, series);
    _active[id] = task;
    try {
      final result = await task;
      if (result == null) {
        _miss[id] = DateTime.now().add(const Duration(minutes: 3));
      }
      return result;
    } finally {
      _active.remove(id);
    }
  }

  static Future<MdblistRating?> _query(String id, bool series) async {
    final client = CoveNetworkSecurity.createClient(
      service: CoveNetworkService.metadata,
      allowInvalidCertificates: false,
    );
    try {
      final uri = Uri.https(
        'm.douban.com',
        '/rexxar/api/v2/${series ? 'tv' : 'movie'}/$id',
      );
      final response = await client
          .get(
            uri,
            headers: {'Referer': 'https://m.douban.com/movie/subject/$id/'},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map || json['rating'] is! Map) return null;
      final score = double.tryParse('${json['rating']['value']}');
      if (score == null || !score.isFinite || score <= 0 || score > 10) {
        return null;
      }
      return MdblistRating(
        'douban',
        score * 10,
        'https://movie.douban.com/subject/$id/',
      );
    } on Exception {
      return null;
    } finally {
      client.close();
    }
  }
}
