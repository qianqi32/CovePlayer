import '../../core/domain/server.dart';
import '../../core/network/cove_user_agent.dart';

/// Builds the standard MediaBrowser authorization value accepted by Jellyfin
/// 12+, while callers retain legacy Emby headers for older servers.
String mediaBrowserAuthorizationValue({
  required String deviceId,
  String deviceName = 'Android',
  String token = '',
}) {
  final tokenPart = token.trim().isEmpty ? '' : 'Token="${token.trim()}", ';
  return 'MediaBrowser ${tokenPart}Client="CovePlayer", '
      'Device="$deviceName", DeviceId="$deviceId", Version="0.1.0"';
}

Map<String, String> mediaBrowserClientHeaders(
  String deviceId, {
  String deviceName = 'Android',
}) => {
  'X-Emby-Client': 'CovePlayer',
  'X-Emby-Device-Name': deviceName,
  'X-Emby-Device-Id': deviceId,
  'X-Emby-Client-Version': '0.1.0',
};

Map<String, String> mediaServerAuthorizationHeaders(
  Server server, {
  String deviceName = 'Android',
}) {
  if (server.kind == ServerKind.plex) {
    return plexHeaders(server.deviceId, server.token);
  }
  final identity = mediaBrowserAuthorizationValue(
    deviceId: server.deviceId,
    deviceName: deviceName,
  );
  return withCovePlayerUserAgent({
    'Authorization': mediaBrowserAuthorizationValue(
      deviceId: server.deviceId,
      deviceName: deviceName,
      token: server.token,
    ),
    'X-Emby-Token': server.token,
    'X-Emby-Authorization': identity,
    ...mediaBrowserClientHeaders(server.deviceId, deviceName: deviceName),
    if (server.kind == ServerKind.jellyfin) 'X-Emby-Language': 'zh-cn',
  });
}

Map<String, String> plexHeaders(String deviceId, [String? token]) =>
    withCovePlayerUserAgent({
      'Accept': 'application/json',
      'X-Plex-Product': 'CovePlayer',
      'X-Plex-Version': '0.1.0',
      'X-Plex-Client-Identifier': deviceId,
      'X-Plex-Platform': 'Flutter',
      'X-Plex-Token': ?token,
    });

/// Returns the API base used after Jellyfin 12 removed its legacy route
/// prefixes, or `null` when [url] does not end in one of those prefixes.
String? jellyfinBaseWithoutLegacyPrefix(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || uri.host.isEmpty) return null;
  final path = uri.path.replaceFirst(
    RegExp(r'/(emby|mediabrowser)/?$', caseSensitive: false),
    '',
  );
  if (path == uri.path) return null;
  return uri.replace(path: path).toString().replaceFirst(RegExp(r'/$'), '');
}
