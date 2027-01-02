import 'dart:convert';

import 'mcp_models.dart';
import 'mcp_schema.dart';

final Json mcpCatalog = jsonDecode(mcpSchema);
const _resources = {
  'cove://player/now-playing': 'get_playback_state',
  'cove://player/diagnostics': 'get_playback_state',
  'cove://library/continue-watching': 'get_continue_watching',
};
const _needs = {
  'seek': 'positionSeconds',
  'seek_relative': 'deltaSeconds',
  'set_speed': 'speed',
  'set_volume': 'volume',
};

bool validMcpArgs(Json schema, Json args, String name) {
  final Json fields = schema['properties'];
  if (!(schema['required'] as List).every(args.containsKey)) return false;
  for (final e in args.entries) {
    final Json? spec = fields[e.key];
    if (spec == null) return false;
    final x = e.value;
    if (spec['enum'] != null && !(spec['enum'] as List).contains(x)) {
      return false;
    }
    switch (spec['type']) {
      case 'string':
        if (x is! String || x.trim().isEmpty || x.length > 256) return false;
        if (e.key == 'itemId' && !validMcpItemId(x)) return false;
        if (e.key == 'serverId' && !RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(x)) {
          return false;
        }
      case 'boolean':
        if (x is! bool) return false;
      default:
        if (x is! num ||
            !x.isFinite ||
            spec['type'] == 'integer' && x is! int ||
            x < spec['minimum'] ||
            x > spec['maximum']) {
          return false;
        }
    }
  }
  if (name == 'select_track' && args.isEmpty) return false;
  if (name == 'update_watch_status' &&
      !args.containsKey('played') &&
      !args.containsKey('favorite')) {
    return false;
  }
  if (name == 'control_playback') {
    final key = _needs[args['action']];
    return key == null
        ? args.length == 1
        : args.length == 2 && args.containsKey(key);
  }
  return true;
}

class McpRpc {
  McpRpc({
    required this.version,
    required this.platform,
    required this.allowControl,
    required this.allowWatchUpdates,
    required this.call,
    required this.audit,
  });
  final String version, platform;
  final bool Function() allowControl, allowWatchUpdates;

  bool _allowed(Json tool) =>
      tool['annotations']['readOnlyHint'] == true ||
      allowControl() &&
          (tool['name'] != 'update_watch_status' || allowWatchUpdates());
  final McpCall call;
  final void Function(McpAudit) audit;
  final sessions = <String, DateTime>{};
  Json get health => {
    'ok': true,
    'app': 'CovePlayer',
    'platform': platform,
    'version': version,
  };
  String newSession() {
    sessions.removeWhere(
      (_, time) => DateTime.now().difference(time).inHours >= 12,
    );
    if (sessions.length >= 64) sessions.remove(sessions.keys.first);
    final key = mcpSecret();
    sessions[key] = DateTime.now();
    return key;
  }

  Future<Json?> handle(Object? input, String ip) async {
    final id = input is Json ? input['id'] : null;
    Json error(int code, String message) => {
      'jsonrpc': '2.0',
      'id': id is String || id is int ? id : null,
      'error': {'code': code, 'message': message},
    };
    Json result(Json data) => {'jsonrpc': '2.0', 'id': id, 'result': data};
    if (input is! Json ||
        input['jsonrpc'] != '2.0' ||
        input['method'] is! String ||
        id != null && id is! String && id is! int) {
      return error(-32600, 'Invalid Request');
    }
    if (!input.containsKey('id')) return null;
    final p = input['params'] ?? <String, dynamic>{};
    if (p is! Json) return error(-32602, 'Invalid params');
    switch (input['method']) {
      case 'initialize':
        return result({
          'protocolVersion': p['protocolVersion'] == '2024-11-05'
              ? '2024-11-05'
              : '2025-03-26',
          'serverInfo': {'name': 'CovePlayer', 'version': version},
          'capabilities': {
            'tools': <String, bool>{},
            'resources': <String, bool>{},
          },
        });
      case 'ping':
        return result({});
      case 'tools/list':
        return result({
          'tools': (mcpCatalog['tools'] as List)
              .cast<Json>()
              .where(_allowed)
              .toList(),
        });
      case 'resources/list':
        return result({'resources': mcpCatalog['resources']});
      case 'resources/read':
      case 'tools/call':
        return _dispatch(
          input['method'] == 'resources/read',
          p,
          ip,
          error,
          result,
        );
      default:
        return error(-32601, 'Method not found');
    }
  }

  Future<Json> _dispatch(
    bool resource,
    Json p,
    String ip,
    Json Function(int, String) error,
    Json Function(Json) result,
  ) async {
    final uri = p['uri'];
    final name = resource ? _resources[uri] : p['name'];
    final spec = (mcpCatalog['tools'] as List)
        .cast<Json>()
        .where((t) => t['name'] == name)
        .firstOrNull;
    if (spec == null) {
      return error(resource ? -32002 : -32602, 'Unknown tool or resource');
    }
    final args = resource
        ? <String, dynamic>{}
        : p['arguments'] ?? <String, dynamic>{};
    if (args is! Json || !validMcpArgs(spec['inputSchema'], args, name)) {
      return error(-32602, 'Invalid params');
    }
    final clock = Stopwatch()..start();
    var ok = false;
    Json content(String text) => result({
      'content': [
        {'type': 'text', 'text': text},
      ],
      'isError': !ok,
    });
    try {
      if (!_allowed(spec)) {
        return content('播放控制与状态修改未授权');
      }
      final data = await call(name, args);
      final text = jsonEncode(
        uri == 'cove://player/diagnostics' && resource
            ? (data as Json)['diagnostics']
            : data,
      );
      ok = true;
      return resource
          ? result({
              'contents': [
                {'uri': uri, 'mimeType': 'application/json', 'text': text},
              ],
            })
          : content(text);
    } on Object {
      return resource
          ? error(-32603, 'Resource unavailable')
          : content('操作失败，请检查媒体、连接或播放器状态');
    } finally {
      audit((
        time: DateTime.now(),
        ip: ip,
        name: resource ? uri : name,
        success: ok,
        ms: clock.elapsedMilliseconds,
      ));
    }
  }
}
