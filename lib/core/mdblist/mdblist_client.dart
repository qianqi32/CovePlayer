import 'dart:convert';
import 'package:http/http.dart' as http;
import 'mdblist_models.dart';

class MdblistClient {
  MdblistClient({http.Client? client, this.apiKey, this.accessToken, this.baseUrl = 'https://api.mdblist.com'}) : _client = client ?? http.Client();
  final http.Client _client;
  final String? apiKey;
  final String? accessToken;
  final String baseUrl;
  Map<String, String> get _headers => {
    'Accept': 'application/json',
    if (accessToken case final token? when token.isNotEmpty) 'Authorization': 'Bearer $token',
  };
  Uri _uri(String path) {
    final uri = Uri.parse('$baseUrl$path');
    return apiKey != null && apiKey!.trim().isNotEmpty ? uri.replace(queryParameters: {...uri.queryParameters, 'apikey': apiKey!.trim()}) : uri;
  }
  Future<List<MdblistRating>> detail({required String mediaType, required int tmdbId}) async {
    final response = await _client.get(_uri('/tmdb/$mediaType/$tmdbId'), headers: _headers);
    if (response.statusCode == 429 || response.statusCode < 200 || response.statusCode >= 300) return const [];
    final body = jsonDecode(response.body);
    return parseMdblistRatings(body is Map ? body['ratings'] : null);
  }
  Future<Map<int, List<MdblistRating>>> batch({required String mediaType, required List<int> tmdbIds}) async {
    final result = <int, List<MdblistRating>>{};
    for (var offset = 0; offset < tmdbIds.length; offset += 200) {
      final ids = tmdbIds.skip(offset).take(200).toList();
      final response = await _client.post(_uri('/tmdb/$mediaType/'), headers: {..._headers, 'Content-Type': 'application/json'}, body: jsonEncode({'ids': ids}));
      if (response.statusCode == 429 || response.statusCode < 200 || response.statusCode >= 300) continue;
      final body = jsonDecode(response.body);
      if (body is! List) continue;
      for (final entry in body.whereType<Map>()) {
        final id = int.tryParse('${entry['id']}');
        if (id != null) result[id] = parseMdblistRatings(entry['ratings']);
      }
    }
    return result;
  }
  void close() => _client.close();
}
