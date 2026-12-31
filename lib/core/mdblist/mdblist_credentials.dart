import 'dart:convert';

import 'package:http/http.dart' as http;

import '../storage/cove_secure_storage.dart';

class MdblistCredentials {
  static const appId = 'i5KFOiwtfR4o6hl1zDvRjHgNfFAmavHXgY3btk3A';
  static const key = 'mdblist_oauth_v1';
  static const personal = 'mdblist_api_key';
  static Future<Map<String, dynamic>> read() async {
    final encoded = await coveSecureStorage.read(key: key);
    if (encoded != null) return jsonDecode(encoded) as Map<String, dynamic>;
    return {'key': await coveSecureStorage.read(key: personal)};
  }

  static Future<void> clear() async {
    await coveSecureStorage.delete(key: key);
    await coveSecureStorage.delete(key: personal);
  }

  static Future<void> save(Map data, {String? previous}) async {
    final token = data['access_token'];
    final refresh = data['refresh_token'] ?? previous;
    final seconds = data['expires_in'];
    if (token is! String ||
        token.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        seconds is! int ||
        seconds <= 0) {
      throw const FormatException('令牌不完整');
    }
    await coveSecureStorage.write(
      key: key,
      value: jsonEncode({
        'token': token,
        'refresh': refresh,
        'until': DateTime.now()
            .add(Duration(seconds: seconds))
            .millisecondsSinceEpoch,
      }),
    );
  }
}

class MdblistOAuth {
  MdblistOAuth(this.client);
  final http.Client client;
  Future<Map> _post(String path, Map<String, String> data) async {
    final request =
        http.Request('POST', Uri.https('api.mdblist.com', '/oauth/$path/'))
          ..followRedirects = false
          ..bodyFields = {'client_id': MdblistCredentials.appId, ...data};
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 6));
    final body = jsonDecode(response.body);
    if (body is! Map || response.statusCode >= 400 && body['error'] == null) {
      throw StateError('授权请求失败');
    }
    return body;
  }

  Future<Map> refresh(String refresh) =>
      _post('token', {'grant_type': 'refresh_token', 'refresh_token': refresh});
  Future<Map> authorize(
    void Function(String, Uri) show,
    bool Function() active, {
    Future<void> Function(Duration) wait = Future<void>.delayed,
  }) async {
    final code = await _post('device-authorization', {'scope': 'read'});
    final uri = Uri.parse(code['verification_uri'] as String);
    if (uri.scheme != 'https' ||
        uri.host != 'mdblist.com' ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('授权网址无效');
    }
    if (!active()) throw StateError('已取消');
    show(code['user_code'], uri);
    final expires = DateTime.now().add(
      Duration(seconds: code['expires_in'] as int),
    );
    var interval = (code['interval'] as int? ?? 5).clamp(1, 300);
    while (active()) {
      await wait(Duration(seconds: interval));
      if (!active() || !DateTime.now().isBefore(expires)) break;
      final result = await _post('token', {
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        'device_code': code['device_code'],
      });
      switch (result['error']) {
        case 'authorization_pending':
          continue;
        case 'slow_down':
          interval += 5;
          continue;
        case null:
          return result;
        default:
          throw StateError('授权已拒绝或过期');
      }
    }
    throw StateError('授权已取消或过期');
  }
}
