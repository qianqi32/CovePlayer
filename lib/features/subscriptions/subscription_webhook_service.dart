import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/storage/cove_secure_storage.dart';
import 'subscription_webhook_models.dart';

// 配置和凭据在同一个安全存储事务内更新，不参与偏好导出。
class SubscriptionWebhookStore {
  static const _key = 'subscription_webhooks_v1';
  static Future<void> _pending = Future.value();
  static Future<Map<String, dynamic>> _read() async {
    final raw = await coveSecureStorage.read(key: _key);
    return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<List<SubscriptionWebhook>> list() async => [
    for (final entry in (await _read()).values)
      SubscriptionWebhook.fromJson({...entry['config'], ...entry['templates']}),
  ];

  static Future<String> keyFor(SubscriptionWebhook hook) async {
    final entry = (await _read())[hook.id];
    if (entry == null ||
        !entry['config']['enabled'] && hook.enabled ||
        entry['templates']['url'] != hook.url ||
        entry['templates']['headersTemplate'] != hook.headersTemplate ||
        entry['templates']['bodyTemplate'] != hook.bodyTemplate ||
        entry['config']['method'] != hook.method) {
      throw const FormatException('服务配置已变更，请重新打开页面');
    }
    return entry['apiKey'] as String;
  }

  static Future<void> save(
    String id,
    SubscriptionWebhook? hook, {
    String apiKey = '',
  }) {
    final write = _pending.then((_) async {
      final all = await _read();
      if (hook == null) {
        all.remove(id);
      } else {
        all[id] = {
          'config': hook.toJson(),
          'templates': {
            'url': hook.url,
            'headersTemplate': hook.headersTemplate,
            'bodyTemplate': hook.bodyTemplate,
          },
          'apiKey': apiKey,
        };
      }
      await coveSecureStorage.write(key: _key, value: jsonEncode(all));
    });
    _pending = write.catchError((Object _) {});
    return write;
  }
}

class SubscriptionWebhookService {
  const SubscriptionWebhookService();
  static final _token = RegExp(r'\{\{(\w+)\}\}');
  static const sample = SubscriptionMedia(
    title: 'CovePlayer 连接测试',
    tmdbId: 0,
    movie: false,
    year: 2025,
    seasons: [1],
    tvdbId: 0,
  );
  http.Request render(
    SubscriptionWebhook hook,
    SubscriptionMedia media, {
    String apiKey = '',
  }) {
    if (!const {'POST', 'PUT', 'GET'}.contains(hook.method) ||
        hook.name.trim().isEmpty) {
      throw const FormatException('请填写名称并检查请求方法');
    }
    final fields = {...media.fields, 'apiKey': apiKey};
    Object field(Match match) {
      final key = match[1]!;
      if (!fields.containsKey(key)) throw const FormatException('模板包含未知占位符');
      if (key == 'apiKey' && apiKey.isEmpty) {
        throw const FormatException('请填写 API Key');
      }
      return fields[key]!;
    }

    String plain(String s, {bool url = false}) =>
        s.replaceAllMapped(_token, (m) {
          final value = field(m);
          final text = value is List ? value.join(',') : value.toString();
          return url ? Uri.encodeComponent(text) : text;
        });
    final raw = hook.url.trim();
    final control = RegExp(r'[\x00-\x1f\x7f]');
    final origin = RegExp(
      r'^https?://([^/?#]+)',
      caseSensitive: false,
    ).firstMatch(raw)?[1];
    final uri = Uri.tryParse(plain(raw, url: true));
    if (origin == null ||
        origin.contains('{') ||
        origin.contains('@') ||
        origin.contains('%') ||
        raw.contains('\\') ||
        control.hasMatch(raw) ||
        uri == null ||
        uri.hasFragment ||
        uri.host.isEmpty ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('请填写有效的 HTTP(S) 地址，主机必须固定');
    }
    final request = http.Request(hook.method, uri)..followRedirects = false;
    final Object? headers;
    try {
      headers = jsonDecode(hook.headersTemplate);
    } on FormatException {
      throw const FormatException('请求头必须是 JSON 对象');
    }
    if (headers is! Map) throw const FormatException('请求头必须是 JSON 对象');
    for (final entry in headers.entries) {
      final key = entry.key as String;
      if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(key) ||
          const {
            'host',
            'content-length',
            'connection',
            'transfer-encoding',
          }.contains(key.toLowerCase()) ||
          entry.value is! String) {
        throw const FormatException('请求头名称或值无效');
      }
      final value = plain(entry.value);
      if (control.hasMatch(value)) throw const FormatException('请求头不能包含换行');
      request.headers[key] = value;
    }
    if (hook.method != 'GET' && hook.bodyTemplate.trim().isNotEmpty) {
      // 字符串内替换时转义内容，独立占位符保留数字和数组类型。
      var quoted = false, escaped = false, offset = 0;
      final rendered = hook.bodyTemplate.replaceAllMapped(_token, (m) {
        for (var i = offset; i < m.start; i++) {
          final char = hook.bodyTemplate[i];
          if (escaped) {
            escaped = false;
          } else if (char == '\\') {
            escaped = true;
          } else if (char == '"') {
            quoted = !quoted;
          }
        }
        offset = m.end;
        final value = field(m);
        if (!quoted) return jsonEncode(value);
        final encoded = jsonEncode(
          value is List ? value.join(',') : value.toString(),
        );
        return encoded.substring(1, encoded.length - 1);
      });
      try {
        jsonDecode(rendered);
      } on FormatException {
        throw const FormatException('请求体模板不是有效的 JSON');
      }
      request.headers.putIfAbsent(
        'Content-Type',
        () => 'application/json; charset=utf-8',
      );
      request.bodyBytes = utf8.encode(rendered);
    }
    return request;
  }

  Future<void> send(
    SubscriptionWebhook hook,
    SubscriptionMedia media, {
    required String apiKey,
    http.Client? client,
  }) async {
    if (hook.preset == WebhookPreset.sonarr && media.tvdbId == null) {
      throw const FormatException('Sonarr 需要剧集 TVDB ID');
    }
    final request = render(hook, media, apiKey: apiKey);
    final transport = client ?? http.Client();
    final int status;
    try {
      final response = await transport
          .send(request)
          .timeout(const Duration(seconds: 12));
      await response.stream.drain<void>().timeout(const Duration(seconds: 12));
      status = response.statusCode;
    } on TimeoutException {
      throw const FormatException('订阅服务响应超时');
    } on Exception {
      throw const FormatException('订阅服务连接失败，请检查网络和地址');
    } finally {
      if (client == null) transport.close();
    }
    if (status < 200 || status >= 300) {
      throw FormatException('订阅服务返回 HTTP $status');
    }
  }
}
