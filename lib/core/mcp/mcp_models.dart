import 'dart:convert';
import 'dart:math';

typedef Json = Map<String, dynamic>;
typedef McpCall = Future<Object> Function(String name, Json args);
const maxMcpBody = 256 * 1024;
String mcpSecret() {
  final random = Random.secure();
  return base64UrlEncode(List.generate(32, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

bool bearerMatches(String? header, String token) {
  if (token.isEmpty || header == null) return false;
  final expected = 'Bearer $token';
  var diff = header.length ^ expected.length;
  for (var i = 0; i < expected.length; i++) {
    diff |=
        expected.codeUnitAt(i) ^ (i < header.length ? header.codeUnitAt(i) : 0);
  }
  return diff == 0;
}

bool privateAddress(String host) {
  final parts = host.split('.');
  if (parts.length != 4 ||
      parts.any(
        (x) =>
            !RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(x) || int.parse(x) > 255,
      )) {
    return false;
  }
  final a = int.parse(parts[0]), b = int.parse(parts[1]);
  return a == 127 ||
      a == 10 ||
      a == 192 && b == 168 ||
      a == 172 && b >= 16 && b <= 31;
}

bool allowedOrigin(String? input) {
  if (input == null) return true;
  final uri = Uri.tryParse(input);
  return uri != null &&
      ['http', 'https'].contains(uri.scheme) &&
      uri.userInfo.isEmpty &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      uri.path.isEmpty &&
      (uri.host == 'localhost' || privateAddress(uri.host));
}

class McpConfig {
  const McpConfig({
    this.enabled = false,
    this.port = 18932,
    this.allowLan = false,
    this.allowPlaybackControl = false,
  });
  final bool enabled, allowLan, allowPlaybackControl;
  final int port;
  factory McpConfig.fromJson(Json data) => McpConfig(
    enabled: data['enabled'] == true,
    port: data['port'] ?? 18932,
    allowLan: data['allowLan'] == true,
    allowPlaybackControl: data['allowPlaybackControl'] == true,
  );
  Json toJson() => {
    'enabled': enabled,
    'port': port,
    'allowLan': allowLan,
    'allowPlaybackControl': allowPlaybackControl,
  };
  McpConfig update({bool? enabled, int? port, bool? allowLan, bool? control}) =>
      McpConfig(
        enabled: enabled ?? this.enabled,
        port: port ?? this.port,
        allowLan: allowLan ?? this.allowLan,
        allowPlaybackControl: control ?? allowPlaybackControl,
      );
}

typedef McpAudit = ({
  DateTime time,
  String ip,
  String name,
  bool success,
  int ms,
});

String mcpText(String? value) {
  final s = value ?? '';
  if (RegExp(
    r'://|(?:token|api[_-]?key|secret|password|authorization|cookie|passwd|credential|signature)\s*[:=]|bearer\s|[\w.-]+:[^\s]+@|[A-Za-z0-9_-]{32,}',
    caseSensitive: false,
  ).hasMatch(s)) {
    return '[redacted]';
  }
  return s.length > 1000 ? s.substring(0, 1000) : s;
}
