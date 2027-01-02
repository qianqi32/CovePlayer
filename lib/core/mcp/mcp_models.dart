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
  if (token.isEmpty ||
      header == null ||
      header.length < 7 ||
      header.substring(0, 7).toLowerCase() != 'bearer ') {
    return false;
  }
  final supplied = header.substring(7);
  var diff = supplied.length ^ token.length;
  for (var i = 0; i < token.length; i++) {
    diff |=
        token.codeUnitAt(i) ^
        (i < supplied.length ? supplied.codeUnitAt(i) : 0);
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

bool overlayAddress(String ip) {
  final parts = ip.split('.');
  if (parts.length != 4 ||
      parts.first != '100' ||
      parts
          .skip(1)
          .any(
            (v) =>
                !RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(v) ||
                int.parse(v) > 255,
          )) {
    return false;
  }
  final second = int.parse(parts[1]);
  return second >= 64 && second <= 127;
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
      (uri.host == 'localhost' ||
          uri.host == '::1' ||
          privateAddress(uri.host));
}

class McpConfig {
  const McpConfig({
    this.enabled = false,
    this.port = 18932,
    this.allowLan = true,
    this.allowPlaybackControl = true,
    this.allowWatchUpdates = false,
    this.network = '',
  });
  final bool enabled, allowLan, allowPlaybackControl, allowWatchUpdates;
  final String network;
  final int port;
  factory McpConfig.fromJson(Json data) => McpConfig(
    enabled: data['enabled'] == true,
    port: data['port'] ?? 18932,
    allowLan: data.isEmpty || data['allowLan'] == true,
    allowPlaybackControl: data.isEmpty || data['allowPlaybackControl'] == true,
    // 旧版的控播授权同时包含已看与收藏。
    allowWatchUpdates:
        (data['allowWatchUpdates'] ?? data['allowPlaybackControl']) == true,
    network: data['network'] as String? ?? '',
  );
  Json toJson() => {
    'enabled': enabled,
    'port': port,
    'allowLan': allowLan,
    'allowPlaybackControl': allowPlaybackControl,
    'allowWatchUpdates': allowWatchUpdates,
    'network': network,
  };
  McpConfig update({
    bool? enabled,
    int? port,
    bool? allowLan,
    bool? control,
    bool? watch,
    String? network,
  }) => McpConfig(
    enabled: enabled ?? this.enabled,
    port: port ?? this.port,
    allowLan: allowLan ?? this.allowLan,
    allowPlaybackControl: control ?? allowPlaybackControl,
    allowWatchUpdates: watch ?? allowWatchUpdates,
    network: network ?? this.network,
  );
}

typedef McpAudit = ({
  DateTime time,
  String ip,
  String name,
  bool success,
  int ms,
});

final _directUrl = RegExp(r'^(?:https?|file):', caseSensitive: false);
final _mediaId = RegExp(r'^[A-Za-z0-9_./:~+-]+$');

bool validMcpItemId(String id) =>
    id.length <= 256 &&
    _mediaId.hasMatch(id) &&
    !id.contains('..') &&
    !id.startsWith('//') &&
    !_directUrl.hasMatch(id);

final _userInfo = RegExp(r'(://|(?:^|[\s(])(?=[^/\s?#@:]+:))[^/\s?#@]+@');
final _cookie = RegExp(
  r'''(\b(?:set-cookie|cookie)\s*:\s*)[^\s;，。]+(?:[ \t]*;[ \t]*[^\s;=，。]+=[^\s;，。]*)*''',
  caseSensitive: false,
);
final _credential = RegExp(
  r'''(\b(?:(?:x-emby-|x-plex-|x-mediabrowser-|access[_-]|refresh[_-]|auth[_-]?)?token|api[_-]?key|secret|password|authorization|cookie|passwd|credential|signature)["']?\s*[:=]\s*|\bbearer\s+)(?:(?:basic|bearer)\s+)?(?:"[^"\r\n]*"|'[^'\r\n]*'|[^\s&#,;"'，。；]+)''',
  caseSensitive: false,
);

String mcpText(String? value) {
  String mask(Match m) => '${m[1]}[redacted]';
  final s = (value ?? '')
      .replaceAllMapped(_userInfo, (m) => '${m[1]}[redacted]@')
      .replaceAllMapped(_cookie, mask)
      .replaceAllMapped(_credential, mask);
  return s.length > 1000 ? s.substring(0, 1000) : s;
}
