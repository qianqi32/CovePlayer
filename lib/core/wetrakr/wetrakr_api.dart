import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../network/cove_http_client.dart';

class WeTrakrError implements Exception {
  const WeTrakrError(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

class WeTrakrPkce {
  static const redirect = 'coveplayer://oauth/wetrakr';
  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
  static String _random() {
    final rng = Random.secure();
    return _encode(List.generate(32, (_) => rng.nextInt(256)));
  }

  final verifier = _random();
  final state = _random();
  Uri authorize(String id) => Uri.https('api.wetrakr.com', '/oauth/authorize', {
    'client_id': id,
    'redirect_uri': redirect,
    'code_challenge': _encode(sha256.convert(ascii.encode(verifier)).bytes),
    'code_challenge_method': 'S256',
    'state': state,
  });
  String parse(String result) {
    final uri = Uri.parse(result);
    final code = uri.queryParameters['code'];
    if (uri.scheme != 'coveplayer' ||
        uri.authority != 'oauth' ||
        uri.path != '/wetrakr' ||
        uri.queryParameters['state'] != state ||
        code == null ||
        code.isEmpty) {
      throw const WeTrakrError('授权回调无效');
    }
    return code;
  }
}

class DeviceCode {
  DeviceCode(Map data)
    : code = data['device_code'] as String,
      userCode = data['user_code'] as String,
      interval = Duration(seconds: max(1, data['interval'] as int? ?? 5)),
      expires = DateTime.now().add(
        Duration(seconds: data['expires_in'] as int),
      );
  final String code, userCode;
  final Duration interval;
  final DateTime expires;
  bool cancelled = false;
}

class WeTrakrApi {
  WeTrakrApi(http.Client? client)
    : _client =
          client ??
          CoveNetworkSecurity.createClient(
            service: CoveNetworkService.wetrakr,
            allowInvalidCertificates: false,
          );
  final http.Client _client;
  void close() => _client.close();
  Future<Map> request(
    String clientId,
    String path, {
    Map? body,
    String? token,
    bool retry = true,
  }) async {
    if (clientId.isEmpty) throw const WeTrakrError('请先填写 WeTrakr API Key');
    final request =
        http.Request(
            body == null ? 'GET' : 'POST',
            Uri.https('api.wetrakr.com', path),
          )
          ..followRedirects = false
          ..headers.addAll({
            'Content-Type': 'application/json',
            'wetrakr-api-key': clientId,
            'wetrakr-api-version': '1',
            if (token != null) 'Authorization': 'Bearer $token',
          });
    if (body != null) request.bodyBytes = utf8.encode(jsonEncode(body));
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 18));
    final status = response.statusCode;
    if (status == 429 && retry && !path.startsWith('/oauth/device/')) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '') ?? 2;
      if (seconds >= 0 && seconds <= 60) {
        await Future<void>.delayed(Duration(seconds: seconds));
        return this.request(
          clientId,
          path,
          body: body,
          token: token,
          retry: false,
        );
      }
    }
    Object? data;
    if (response.bodyBytes.isNotEmpty) {
      try {
        data = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        if (status < 400) throw const WeTrakrError('WeTrakr 响应格式错误');
      }
    }
    if (status >= 200 && status < 300) return data is Map ? data : {};
    final error = data is Map ? data['error'] : null;
    if (status == 400 &&
        path == '/oauth/device/token' &&
        error == 'authorization_pending') {
      return {'pending': true};
    }
    throw WeTrakrError(switch (error) {
      'expired_token' || 'code_expired' => '激活码已过期，请重新申请',
      'access_denied' || 'authorization_declined' => '授权已被拒绝',
      _ => switch (status) {
        401 => '授权失效，请检查 API Key 或重新登录',
        429 => '请求过于频繁，请稍后再试（设备码每 15 分钟限 5 次）',
        _ => 'WeTrakr 请求失败（HTTP $status）',
      },
    }, status);
  }
}
