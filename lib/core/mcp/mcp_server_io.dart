import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'mcp_models.dart';
import 'mcp_jsonrpc.dart';

class McpServer {
  HttpServer? _server;
  HttpServer? _manual;
  late McpConfig _config;
  late String _token;
  late McpRpc _rpc;
  int? get port => _server?.port;
  int _active = 0;
  Future<void> start(McpConfig config, String token, McpRpc rpc) async {
    final server = await HttpServer.bind(
      config.allowLan && config.network.isEmpty
          ? InternetAddress.anyIPv4
          : InternetAddress.loopbackIPv4,
      config.port,
    );
    _server = server;
    _config = config;
    _token = token;
    _rpc = rpc;
    _listen(server);
  }

  Future<void> bindManual(String? address) async {
    final old = _manual;
    _manual = null;
    await old?.close(force: true);
    if (address == null) return;
    final server = await HttpServer.bind(
      InternetAddress(address),
      _config.port,
    );
    _manual = server;
    _listen(server);
  }

  bool _live(HttpServer server) =>
      identical(server, _server) || identical(server, _manual);

  void _listen(HttpServer server) {
    final config = _config, token = _token, rpc = _rpc;
    server.idleTimeout = const Duration(seconds: 12);
    server.listen((req) async {
      final res = req.response;
      try {
        if (++_active > 16 || !_live(server)) {
          res.statusCode = 503;
          return;
        }
        final ip = req.connectionInfo?.remoteAddress.address ?? '';
        final host = req.headers.host ?? '';
        final overlayIp =
            identical(server, _manual) && overlayAddress(server.address.address)
            ? server.address.address
            : null;
        final overlay =
            overlayIp != null && host == overlayIp && overlayAddress(ip);
        if ((!privateAddress(ip) && !overlay) ||
            (!config.allowLan && !ip.startsWith('127.')) ||
            host != 'localhost' && !privateAddress(host) && host != overlayIp ||
            !allowedOrigin(req.headers.value('origin'))) {
          res.statusCode = 403;
          return;
        }
        res.headers.set('Cache-Control', 'no-store');
        if (req.uri.path == '/health' && req.method == 'GET') {
          _json(res, rpc.health);
          return;
        }
        if (req.uri.path != '/mcp') {
          res.statusCode = 404;
          return;
        }
        if (!bearerMatches(req.headers.value('authorization'), token)) {
          res.statusCode = 401;
          return;
        }
        if (req.method != 'POST' && req.method != 'DELETE') {
          res.headers.set('Allow', 'POST, DELETE');
          res.statusCode = 405;
          return;
        }
        await _request(req, ip, server, rpc);
      } on FormatException {
        _json(res, {
          'jsonrpc': '2.0',
          'id': null,
          'error': {'code': -32700, 'message': 'Parse error'},
        });
      } on Object {
        res.statusCode = 400;
      } finally {
        _active--;
        await res.close().catchError((Object _) {});
      }
    }, onError: (Object error) {});
  }

  Future<void> _request(
    HttpRequest req,
    String ip,
    HttpServer server,
    McpRpc rpc,
  ) async {
    final res = req.response;
    const header = 'MCP-Session-Id';
    final session = req.headers.value(header);
    if (session != null && !rpc.sessions.containsKey(session)) {
      res.statusCode = 404;
      return;
    }
    if (req.method == 'DELETE') {
      res.statusCode = rpc.sessions.remove(session) == null ? 404 : 204;
      return;
    }
    if (req.contentLength > maxMcpBody) {
      res.statusCode = 413;
      return;
    }
    final bytes = <int>[];
    await for (final chunk in req.timeout(const Duration(seconds: 10))) {
      if (bytes.length + chunk.length > maxMcpBody) {
        res.statusCode = 413;
        return;
      }
      bytes.addAll(chunk);
    }
    if (!_live(server)) {
      res.statusCode = 503;
      return;
    }
    final input = jsonDecode(utf8.decode(bytes));
    final result = await rpc.handle(input, ip);
    if (result == null) {
      res.statusCode = 202;
      return;
    }
    if (input is Json &&
        input['method'] == 'initialize' &&
        result.containsKey('result')) {
      res.headers.set(header, rpc.newSession());
    }
    _json(res, result);
  }

  void _json(HttpResponse res, Json data) {
    res.headers.contentType = ContentType.json;
    res.add(utf8.encode(jsonEncode(data)));
  }

  Future<void> stop() async {
    final old = _server;
    _server = null;
    await bindManual(null);
    await old?.close(force: true);
  }
}
