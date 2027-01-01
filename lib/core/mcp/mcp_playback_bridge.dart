import 'mcp_models.dart';

class McpPlaybackBridge {
  static Object? owner;
  static McpCall? command;
  static final _servers = <String, String>{};
  static String serverId(String id) =>
      _servers.putIfAbsent(id, () => mcpSecret().substring(0, 20));
  static void detach(Object current) {
    if (identical(current, owner)) {
      owner = null;
      command = null;
    }
  }

  static Future<Object> run(String name, Json args) async {
    final current = command;
    if (current != null) return current(name, args);
    if (name != 'get_playback_state') throw StateError('idle');
    return <String, dynamic>{
      'active': false,
      'state': 'idle',
      'positionSeconds': 0,
      'durationSeconds': 0,
      'speed': 1,
      'volume': 0,
      'engine': '',
      'audioTracks': [],
      'subtitleTracks': [],
      'diagnostics': <String, dynamic>{},
    };
  }
}
