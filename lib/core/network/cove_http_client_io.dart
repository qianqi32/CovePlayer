import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:socks5_proxy/socks_client.dart';

import 'cove_proxy_route.dart';
import 'trusted_certificate_store.dart';

bool _accept(X509Certificate certificate, String host, int port) {
  final store = TrustedCertificateStore.local;
  final check = store.verify(host, port, certificate.der);
  if (check.status == CertificateStatus.trusted) return true;
  store.report(
    TrustedServerCertificate(
      host: host,
      port: port,
      sha256Fingerprint: check.current,
      subject: certificate.subject,
      issuer: certificate.issuer,
      validFrom: certificate.startValidity,
      validUntil: certificate.endValidity,
      trustedAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
  );
  return false;
}

http.Client createClient(
  bool Function() allowPins,
  CoveProxyRoute Function() proxyRoute,
) {
  return _CoveProxyClient(
    IOClient(_createDirectClient(allowPins, proxyRoute)),
    allowPins,
    proxyRoute,
  );
}

HttpClient _createDirectClient(
  bool Function() allowPins,
  CoveProxyRoute Function() proxyRoute, [
  bool pinned = false,
]) {
  final client = HttpClient(context: pinned ? SecurityContext() : null)
    ..badCertificateCallback = (certificate, host, port) =>
        allowPins() && _accept(certificate, host, port);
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
  bool Function() allowPins,
) async {
  if (route.mode != CoveProxyMode.socks5 || route.shouldBypass(uri)) {
    return _createDirectClient(
      allowPins,
      () => route,
      allowPins() &&
          TrustedCertificateStore.local.lookup(uri.host, uri.port) != null,
    );
  }
  if (!route.isConfigured) throw StateError('SOCKS5 代理配置无效');
  return _createSocksClient(route, allowPins, uri);
}

class _CoveProxyClient extends http.BaseClient {
  _CoveProxyClient(this._direct, this._allowPins, this._route);

  final http.Client _direct;
  final bool Function() _allowPins;
  final CoveProxyRoute Function() _route;
  final _pinned = <String, http.Client>{};
  String? _socksOrigin;
  CoveProxyRoute? _activeSocksRoute;
  Future<http.Client>? _activeSocksClient;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final route = _route();
    if (route.mode != CoveProxyMode.socks5 &&
        TrustedCertificateStore.local.records.isEmpty) {
      return _direct.send(request);
    }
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
      if (!const {'http', 'https'}.contains(next.scheme) ||
          next.userInfo.isNotEmpty) {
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
        if (const {
          'host',
          'content-length',
          'transfer-encoding',
        }.contains(name)) {
          continue;
        }
        if (toGet && name.startsWith('content-')) continue;
        if (!sameOrigin &&
            !const {
              'accept',
              'accept-encoding',
              'accept-language',
              'user-agent',
              'range',
              'if-range',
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
    final uri = request.url;
    final pin = _allowPins()
        ? TrustedCertificateStore.local.lookup(uri.host, uri.port)
        : null;
    if (route.mode != CoveProxyMode.socks5 || route.shouldBypass(uri)) {
      if (pin != null && uri.scheme == 'https') {
        // 空根证书库强制检查已固定的叶证书，即使新证书已获系统信任。
        final key = '${uri.origin}|${pin.trustedAt.microsecondsSinceEpoch}';
        return _pinned
            .putIfAbsent(
              key,
              () => IOClient(_createDirectClient(_allowPins, _route, true)),
            )
            .send(request);
      }
      return _direct.send(request);
    }
    if (!route.isConfigured) throw StateError('SOCKS5 代理配置无效');
    final origin = '${uri.origin}|${pin?.trustedAt.microsecondsSinceEpoch}';
    if (!identical(_activeSocksRoute, route) || _socksOrigin != origin) {
      _socksOrigin = origin;
      final previous = _activeSocksClient;
      _activeSocksRoute = route;
      _activeSocksClient = _createSocksClient(
        route,
        _allowPins,
        uri,
      ).then(IOClient.new);
      if (previous != null) {
        unawaited(
          previous.then<void>(
            (client) => client.close(),
            onError: (Object _) {},
          ),
        );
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
    for (final client in _pinned.values) {
      client.close();
    }
    _direct.close();
    final socksClient = _activeSocksClient;
    if (socksClient != null) {
      unawaited(
        socksClient.then<void>(
          (client) => client.close(),
          onError: (Object _) {},
        ),
      );
    }
  }
}

Future<HttpClient> _createSocksClient(
  CoveProxyRoute route,
  bool Function() allowPins,
  Uri uri,
) async {
  final addresses = await InternetAddress.lookup(route.host);
  if (addresses.isEmpty) throw SocketException('SOCKS5 代理主机无法解析');
  final client = HttpClient()
    ..badCertificateCallback = (certificate, host, port) =>
        allowPins() && _accept(certificate, host, port);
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
    context:
        allowPins() &&
            TrustedCertificateStore.local.lookup(uri.host, uri.port) != null
        ? SecurityContext()
        : null,
    onBadCertificate: (certificate) =>
        allowPins() && _accept(certificate, uri.host, uri.port),
  );
  return client;
}
