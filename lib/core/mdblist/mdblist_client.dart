import 'dart:convert';

import 'package:http/http.dart' as http;

import 'mdblist_models.dart';

class MdblistClient {
  MdblistClient(this.client, {this.apiKey, this.accessToken});
  final http.Client client;
  final String? apiKey;
  final String? accessToken;
  DateTime? retryAt;
  int? remaining, limit;
  bool get cooling => retryAt?.isAfter(DateTime.now()) ?? false;
  Future<Map<int, List<MdblistRating>>> fetch(
    String type,
    List<int> ids, {
    required bool detail,
  }) async {
    if (cooling ||
        ids.isEmpty ||
        ids.length > 200 ||
        !const {'movie', 'show'}.contains(type)) {
      throw StateError('评分请求不可用');
    }
    final token = accessToken;
    if (token == null && apiKey == null) throw StateError('请连接 MDBList');
    final path = '/tmdb/$type/';
    final uri = Uri.https(
      'api.mdblist.com',
      detail ? '$path${ids.single}/' : path,
      token == null ? {'apikey': apiKey} : null,
    );
    final request = http.Request(detail ? 'GET' : 'POST', uri)
      ..followRedirects = false;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (!detail) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode({'ids': ids});
    }
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 6));
    int? header(String name) => int.tryParse(response.headers[name] ?? '');
    remaining = header('x-ratelimit-remaining') ?? remaining;
    limit = header('x-ratelimit-limit') ?? limit;
    if (response.statusCode == 429 || remaining == 0) {
      final now = DateTime.now();
      final reset = header('x-ratelimit-reset');
      final seconds =
          header('retry-after') ??
          (reset == null ? 60 : reset - now.millisecondsSinceEpoch ~/ 1000);
      retryAt = now.add(Duration(seconds: seconds.clamp(1, 86400)));
    }
    if (detail && response.statusCode == 404) return {};
    if (response.statusCode != 200) {
      throw StateError('评分服务 HTTP ${response.statusCode}');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (detail && body is Map) {
      return {ids.single: parseMdblistRatings(body['ratings'])};
    }
    if (body is! List) throw const FormatException('评分数据无效');
    final result = <int, List<MdblistRating>>{};
    for (final row in body.whereType<Map>()) {
      final id = int.tryParse('${row['ids']?['tmdb'] ?? row['tmdb_id']}');
      if (id != null && ids.contains(id)) {
        result[id] = parseMdblistRatings(row['ratings']);
      }
    }
    return result;
  }
}
