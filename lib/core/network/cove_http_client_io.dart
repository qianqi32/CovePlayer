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
    if (route.mode != CoveProxyMode.socks5 || route.shouldBypass(request.url)) {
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
