import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/storage/cove_secure_storage.dart';
import '../library/tmdb_api.dart';

enum MoviePilotAuthMode { apiToken, usernamePassword }

class MoviePilotService {
  MoviePilotService({
    required String baseUrl,
    required this.mode,
    required this.secret,
    this.username = '',
    http.Client? client,
  }) : base = Uri.parse(baseUrl.trim().replaceFirst(RegExp(r'/+$'), '')),
       _client = client ?? http.Client() {
    if (!['https', 'http'].contains(base.scheme) ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw const FormatException('请输入有效的 MoviePilot 服务器地址');
    }
    if (secret.isEmpty ||
        mode == MoviePilotAuthMode.usernamePassword &&
            username.trim().isEmpty) {
      throw const FormatException('请填写完整的登录信息');
    }
  }
  static const _key = 'moviepilot_config';
  final Uri base;
  final MoviePilotAuthMode mode;
  final String username, secret;
  final http.Client _client;
  String? _jwt;
  void close() => _client.close();
  Future<void> save() => coveSecureStorage.write(
    key: _key,
    value: jsonEncode({
      'baseUrl': base.toString(),
      'mode': mode.name,
      'username': username,
      'secret': secret,
    }),
  );
  static Future<void> remove() => coveSecureStorage.delete(key: _key);
  static Future<MoviePilotService?> read() async {
    final value = await coveSecureStorage.read(key: _key);
    if (value == null) return null;
    try {
      final data = jsonDecode(value);
      if (data is! Map ||
          data['baseUrl'] is! String ||
          data['username'] is! String ||
          data['secret'] is! String) {
        return null;
      }
      final mode = MoviePilotAuthMode.values
          .where((mode) => mode.name == data['mode'])
          .firstOrNull;
      if (mode == null) return null;
      return MoviePilotService(
        baseUrl: data['baseUrl'],
        mode: mode,
        username: data['username'],
        secret: data['secret'],
      );
    } on FormatException {
      return null;
    }
  }

  Future<Object?> _send(
    String path, {
    Map<String, String>? form,
    Map<String, Object?>? body,
  }) async {
    final token = mode == MoviePilotAuthMode.apiToken;
    final url = Uri.parse('$base/api/v1/$path')
        .replace(queryParameters: token ? {'token': secret} : null);
    final request = http.Request(
      form == null && body == null ? 'GET' : 'POST',
      url,
    )..followRedirects = false;
    if (token) request.headers['X-API-KEY'] = secret;
    if (form != null) {
      request.bodyFields = form;
    } else if (!token) {
      if (_jwt == null) {
        final login = await _send(
          'login/access-token',
          form: {'username': username, 'password': secret},
        );
        if (login is! Map ||
            login['access_token'] is! String ||
            (login['access_token'] as String).isEmpty) {
          throw const FormatException('MoviePilot 登录失败');
        }
        _jwt = login['access_token'];
      }
      request.headers['Authorization'] = 'Bearer $_jwt';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) _jwt = null;
      throw FormatException('MoviePilot 请求失败（HTTP ${response.statusCode}）');
    }
    final result = jsonDecode(utf8.decode(response.bodyBytes));
    if (result is Map && result['success'] == false) {
      throw const FormatException('MoviePilot 未接受请求，请检查账户权限与订阅状态');
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> subscriptions() async {
    final data = await _send(
      mode == MoviePilotAuthMode.apiToken ? 'subscribe/list' : 'subscribe/',
    );
    final list = data is Map ? data['data'] : data;
    if (list is! List) throw const FormatException('订阅列表格式无效');
    return list.cast<Map<String, dynamic>>();
  }

  static bool matches(Map row, TmdbDiscoveryItem item, int? season) {
    if ('${row['tmdbid']}' != '${item.id}') return false;
    final type = row['type'];
    if (type != null && type != (item.isMovie ? '电影' : '电视剧')) return false;
    return item.isMovie
        ? row['season'] == null || row['season'] == 0
        : '${row['season']}' == '$season';
  }

  Future<void> subscribe(TmdbDiscoveryItem item, int? season) async {
    if (!item.isMovie && season == null) throw const FormatException('请选择订阅季号');
    final result = await _send(
      'subscribe/',
      body: {
        'name': item.title,
        'tmdbid': item.id,
        'type': item.isMovie ? '电影' : '电视剧',
        'year': ?DateTime.tryParse(item.date ?? '')?.year.toString(),
        if (!item.isMovie) 'season': season,
      },
    );
    if (result is! Map || result['success'] != true) {
      throw const FormatException('未收到 MoviePilot 订阅确认');
    }
  }
}
