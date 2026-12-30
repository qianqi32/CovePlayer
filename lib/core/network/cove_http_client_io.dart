import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:socks5_proxy/socks_client.dart';

import 'cove_proxy_route.dart';

http.Client createClient(
  bool Function() ignoreInvalidCertificates,
  CoveProxyRoute Function() proxyRoute,
) {
  return _CoveProxyClient(
    IOClient(_createDirectClient(ignoreInvalidCertificates, proxyRoute)),
    ignoreInvalidCertificates,
    proxyRoute,
  );
}

HttpClient _createDirectClient(
  bool Function() ignoreInvalidCertificates,
  CoveProxyRoute Function() proxyRoute,
) {
  final client = HttpClient()
    ..badCertificateCallback = (certificate, host, port) =>
        ignoreInvalidCertificates();
  client.findProxy = (uri) {
    final route = proxyRoute();
    if (route.shouldBypass(uri)) return 'DIRECT';
    return switch (route.mode) {
      CoveProxyMode.direct => 'DIRECT',
      CoveProxyMode.system => HttpClient.findProxyFromEnvironment(uri),
      CoveProxyMode.http when route.isConfigured =>
        'PROXY ${route.host}:${route.port}',
      CoveProxyMode.http => 'DIRECT',
      CoveProxyMode.socks5 => 'DIRECT',
    };
  };
  client.authenticateProxy = (host, port, scheme, realm) async {
    final route = proxyRoute();
    if (route.mode != CoveProxyMode.http ||
        route.username.isEmpty ||
        host != route.host ||
        port != route.port) {
      return false;
    }
    client.addProxyCredentials(
      host,
      port,
      realm ?? '',
      HttpClientBasicCredentials(route.username, route.password),
    );
    return true;
  };
  return client;
}

Future<HttpClient> createSocketClient(
  Uri uri,
  CoveProxyRoute route,
  bool Function() ignoreInvalidCertificates,
) async {
  if (route.mode != CoveProxyMode.socks5 || route.shouldBypass(uri)) {
    return _createDirectClient(ignoreInvalidCertificates, () => route);
  }
  if (!route.isConfigured) throw StateError('SOCKS5 代理配置无效');
  return _createSocksClient(route, ignoreInvalidCertificates);
}

class _CoveProxyClient extends http.BaseClient {
  _CoveProxyClient(this._direct, this._ignoreInvalidCertificates, this._route);

  final http.Client _direct;
  final bool Function() _ignoreInvalidCertificates;
  final CoveProxyRoute Function() _route;
  CoveProxyRoute? _activeSocksRoute;
  Future<http.Client>? _activeSocksClient;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final route = _route();
    if (route.mode != CoveProxyMode.socks5) return _direct.send(request);
    if (!request.followRedirects) return _sendHop(request, route);

    var current = request;
    final seen = {request.url};
    for (var hop = 0; ; hop++) {
      current.followRedirects = false;
      final response = await _sendHop(current, route);
      final location = response.headers['location'];
      final toGet = current.method == 'POST' && response.statusCode == 303;
      if (location == null ||
          !const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
          (!toGet && current.method != 'HEAD' && current.method != 'GET')) {
        return response;
      }
      await response.stream.listen((_) {}).cancel();
      final next = current.url.resolve(location);
      if (hop >= request.maxRedirects || !seen.add(next)) {
        throw http.ClientException('重定向次数超限或存在循环', next);
      }
      if (!const {'http', 'https'}.contains(next.scheme) || next.userInfo.isNotEmpty) {
        throw http.ClientException('无效重定向地址', next);
      }
      final redirected = http.AbortableRequest(
        toGet ? 'GET' : current.method,
        next,
        abortTrigger: request is http.Abortable ? request.abortTrigger : null,
      )..persistentConnection = request.persistentConnection;
      final sameOrigin = current.url.origin == next.origin;
      for (final header in current.headers.entries) {
        final name = header.key.toLowerCase();
        if (const {'host', 'content-length', 'transfer-encoding'}.contains(name)) continue;
        if (toGet && name.startsWith('content-')) continue;
        if (!sameOrigin && !const {
          'accept', 'accept-encoding', 'accept-language', 'user-agent', 'range', 'if-range',
        }.contains(name)) {
          continue;
        }
        redirected.headers[header.key] = header.value;
      }
      current = redirected;
    }
  }

  Future<http.StreamedResponse> _sendHop(
    http.BaseRequest request,
    CoveProxyRoute route,
  ) async {
    if (route.shouldBypass(request.url)) {
      return _direct.send(request);
    }
    if (!route.isConfigured) throw StateError('SOCKS5 代理配置无效');
    if (!identical(_activeSocksRoute, route)) {
      final previous = _activeSocksClient;
      _activeSocksRoute = route;
      _activeSocksClient = _createSocksClient(route, _ignoreInvalidCertificates)
          .then(IOClient.new);
      if (previous != null) {
        unawaited(previous.then<void>((client) => client.close(),
            onError: (Object _) {}));
      }
    }
    late final http.Client client;
    try {
      client = await _activeSocksClient!;
    } on Object {
      if (identical(_activeSocksRoute, route)) {
        _activeSocksRoute = null;
        _activeSocksClient = null;
      }
      rethrow;
    }
    return client.send(request);
  }

  @override
  void close() {
    _direct.close();
    final socksClient = _activeSocksClient;
    if (socksClient != null) {
      unawaited(socksClient.then<void>((client) => client.close(),
          onError: (Object _) {}));
    }
  }
}

Future<HttpClient> _createSocksClient(
  CoveProxyRoute route,
  bool Function() ignoreInvalidCertificates,
) async {
  final addresses = await InternetAddress.lookup(route.host);
  if (addresses.isEmpty) throw SocketException('SOCKS5 代理主机无法解析');
  final client = HttpClient()
    ..badCertificateCallback = (certificate, host, port) =>
        ignoreInvalidCertificates();
  SocksTCPClient.assignToHttpClientWithSecureOptions(
    client,
    [
      ProxySettings(
        addresses.first,
        route.port,
        username: route.username.isEmpty ? null : route.username,
        password: route.username.isEmpty ? null : route.password,
      ),
    ],
    onBadCertificate: (certificate) => ignoreInvalidCertificates(),
  );
  return client;
}
