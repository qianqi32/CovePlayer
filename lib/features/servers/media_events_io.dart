import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/network/cove_http_client_io.dart' show createSocketClient;
import 'media_events.dart';
import 'server.dart';
import 'session_controller.dart';

MediaEventConnections? connectMediaEvents(SessionController session) =>
    MediaEventConnections(session);

class MediaEventConnections {
  MediaEventConnections(this.session) {
    session.addListener(update);
    update();
  }

  final SessionController session;
  final _connections = <String, _Connection>{};
  bool _paused = false;

  void update() {
    final servers = {
      if (!_paused)
        for (final server in session.servers)
          if (server.kind.hasEvents && server.token.isNotEmpty && !session.loginExpired(server))
            server.id: server,
    };
    final route = CoveNetworkSecurity.routeFor(CoveNetworkService.mediaServer);
    _connections.removeWhere((id, connection) {
      final server = servers[id];
      if (connection.route == route && connection.matches(server)) return false;
      connection.close();
      return true;
    });
    for (final server in servers.values) {
      _connections.putIfAbsent(
        server.id,
        () => _Connection(server, route, session),
      );
    }
  }

  void pause(bool value) {
    _paused = value;
    update();
  }

  void dispose() {
    session.removeListener(update);
    pause(true);
  }
}

class _Connection {
  _Connection(this.server, this.route, this.session) {
    unawaited(_connect());
  }

  final Server server;
  final CoveProxyRoute route;
  final SessionController session;
  HttpClient? _client;
  WebSocket? _socket;
  Timer? _retry;
  Timer? _refresh;
  bool _closed = false;
  bool _libraryChanged = false;
  int _delay = 2;

  bool matches(Server? other) =>
      MediaChange(server, libraryChanged: false).matches(other) &&
      other?.deviceId == server.deviceId;

  Future<void> _connect() async {
    try {
      final jellyfin = server.kind == ServerKind.jellyfin;
      final base = jellyfin
          ? jellyfinBaseWithoutLegacyPrefix(server.url) ?? server.url
          : server.url;
      final uri = Uri.parse(base);
      final path = uri.path.replaceFirst(RegExp(r'/$'), '');
      final embyPath = path.replaceFirst(
        RegExp(r'/emby$', caseSensitive: false),
        '',
      );
      final endpoint = uri.replace(
        scheme: uri.scheme == 'https' ? 'wss' : 'ws',
        path: jellyfin ? '$path/socket' : '$embyPath/embywebsocket',
        queryParameters: {'deviceId': server.deviceId},
      );
      final client = await createSocketClient(
        uri,
        route,
        () => CoveNetworkSecurity.ignoreInvalidCertificates,
      );
      if (_closed) {
        client.close(force: true);
        return;
      }
      _client = client;
      client.connectionTimeout = const Duration(seconds: 12);
      final socket = await WebSocket.connect(
        endpoint.toString(),
        headers: mediaServerAuthorizationHeaders(server),
        customClient: client,
      ).timeout(const Duration(seconds: 20));
      if (_closed) {
        await socket.close();
        return;
      }
      _socket = socket;
      socket.pingInterval = const Duration(seconds: 30);
      _delay = 2;
      await for (final message in socket) {
        if (_closed) break;
        final data = jsonDecode(
          message is String ? message : utf8.decode(message as List<int>),
        );
        if (data is! Map) continue;
        final type = data['MessageType'];
        if (type == 'ForceKeepAlive') {
          socket.add('{"MessageType":"KeepAlive"}');
          continue;
        }
        if (type == 'AuthenticationFailed') {
          session.reportLibraryAccess(server, authorized: false);
          break;
        }
        if (type != 'LibraryChanged' && type != 'UserDataChanged') continue;
        final payload = data['Data'];
        if (type == 'UserDataChanged' &&
            payload is Map &&
            payload['UserId'] != null &&
            payload['UserId'].toString().replaceAll('-', '').toLowerCase() !=
                server.userId.replaceAll('-', '').toLowerCase()) {
          continue;
        }
        _libraryChanged |= type == 'LibraryChanged';
        _refresh ??= Timer(const Duration(seconds: 1), () {
          _refresh = null;
          MediaChange(server, libraryChanged: _libraryChanged).publish();
          _libraryChanged = false;
        });
      }
    } on Object catch (error) {
      if (!_closed) {
        RuntimeDiagnosticLog.instance.record(
          level: RuntimeDiagnosticLevel.warning,
          category: RuntimeDiagnosticCategory.network,
          event: 'media_event_connection_failed',
          fields: {'error_type': error.runtimeType.toString()},
        );
      }
    } finally {
      unawaited(_socket?.close());
      _socket = null;
      _client?.close(force: true);
      _client = null;
      if (!_closed) {
        _retry = Timer(Duration(seconds: _delay), _connect);
        _delay = (_delay * 2).clamp(2, 60);
      }
    }
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _refresh?.cancel();
    unawaited(_socket?.close());
    _client?.close(force: true);
  }
}
