import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/network/abortable_http_request.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/network/server_http_error_message.dart';
import 'batch_server_import.dart';
import 'server.dart';
import 'server_session_cache.dart';

part 'server_token_import.dart';

class ServerAuthenticator {
  ServerAuthenticator({
    http.Client? client,
    ServerSessionCache? sessionCache,
    this.requestTimeout = const Duration(seconds: 15),
  }) : _ownsClient = client == null,
       _client = client ?? CoveNetworkSecurity.createClient(),
       _sessionCache =
           sessionCache ??
           (client == null ? ServerSessionCache.shared : ServerSessionCache());

  final bool _ownsClient;
  final http.Client _client;
  final ServerSessionCache _sessionCache;
  final Duration requestTimeout;
  final Completer<void> _disposeAbort = Completer<void>();

  Future<Server> login({
    required ServerKind kind,
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    if (kind == ServerKind.plex) {
      throw const ServerAuthenticationException('请使用 Plex 授权登录');
    }
    var url = _normalizeUrl(serverUrl);
    if (kind == ServerKind.fnos) url = await _fnosBase(Uri.parse(url));
    final deviceId = _newDeviceId();
    var response = await _post(
      Uri.parse('$url/Users/AuthenticateByName'),
      headers: _loginHeaders(deviceId, kind),
      body: jsonEncode({'Username': username.trim(), 'Pw': password}),
    );

    final modernJellyfinUrl = kind == ServerKind.jellyfin
        ? jellyfinBaseWithoutLegacyPrefix(url)
        : null;
    if (modernJellyfinUrl != null && _isRouteCompatibilityFailure(response)) {
      url = modernJellyfinUrl;
      response = await _post(
        Uri.parse('$url/Users/AuthenticateByName'),
        headers: _loginHeaders(deviceId, kind),
        body: jsonEncode({'Username': username.trim(), 'Pw': password}),
      );
    }

    // emya places the Emby-compatible API below /emby. Users normally enter
    // the host root, so discover that documented base only after the standard
    // Emby endpoint reports that the route does not exist.
    if (kind.supportsEmbyPrefix &&
        _shouldTryEmbyPrefix(response) &&
        !url.toLowerCase().endsWith('/emby')) {
      url = '$url/emby';
      response = await _post(
        Uri.parse('$url/Users/AuthenticateByName'),
        headers: _loginHeaders(deviceId, kind),
        body: jsonEncode({'Username': username.trim(), 'Pw': password}),
      );
    }

    // emya exposes the Emby-compatible route but its DTO uses lowercase
    // property names. Retry only validation failures so ordinary credential
    // errors are not hidden or duplicated.
    if (response.statusCode == 400 || response.statusCode == 422) {
      response = await _post(
        Uri.parse('$url/Users/AuthenticateByName'),
        headers: _loginHeaders(deviceId, kind),
        body: jsonEncode({'username': username.trim(), 'pw': password}),
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) {
        throw const ServerAuthenticationException('用户名或密码错误', statusCode: 401);
      }
      throw ServerAuthenticationException(
        '登录失败：${serverHttpErrorMessage(response.statusCode)}',
        statusCode: response.statusCode,
      );
    }

    return _authenticatedServer(response, kind, url, deviceId);
  }

  Future<Server> quickConnect({
    required String serverUrl,
    required void Function(String) onCode,
    required Completer<void> cancel,
  }) async {
    var url = _normalizeUrl(serverUrl);
    final deviceId = _newDeviceId();
    final headers = _loginHeaders(deviceId);
    void check(http.Response response) {
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ServerAuthenticationException(
          '快速连接失败：${serverHttpErrorMessage(response.statusCode)}',
          statusCode: response.statusCode,
        );
      }
    }

    Future<http.Response> enabled() => _get(
      Uri.parse('$url/QuickConnect/Enabled'),
      headers: headers,
      abortTrigger: cancel.future,
    );
    var available = await enabled();
    final modern = jellyfinBaseWithoutLegacyPrefix(url);
    if (modern != null && _isRouteCompatibilityFailure(available)) {
      url = modern;
      available = await enabled();
    }
    check(available);
    if (available.body.trim() != 'true') {
      throw const ServerAuthenticationException('服务器未启用快速连接');
    }
    final response = await _post(
      Uri.parse('$url/QuickConnect/Initiate'),
      headers: headers,
      body: '{}',
      abortTrigger: cancel.future,
    );
    check(response);
    final request = _authenticationBody(response.body);
    final code = request['Code'];
    final secret = request['Secret'];
    if (code is! String ||
        code.isEmpty ||
        secret is! String ||
        secret.isEmpty) {
      throw const ServerAuthenticationException('服务器返回的快速连接信息无效');
    }
    final elapsed = Stopwatch()..start();
    if (!cancel.isCompleted) onCode(code);
    while (!cancel.isCompleted &&
        elapsed.elapsed < const Duration(minutes: 10)) {
      await Future.any([
        cancel.future,
        Future<void>.delayed(const Duration(seconds: 3)),
      ]);
      if (cancel.isCompleted ||
          elapsed.elapsed >= const Duration(minutes: 10)) {
        break;
      }
      final state = await _get(
        Uri.parse('$url/QuickConnect/Connect')
            .replace(queryParameters: {'secret': secret}),
        headers: headers,
        abortTrigger: cancel.future,
      );
      if (state.statusCode == 404) break;
      check(state);
      if (_authenticationBody(state.body)['Authenticated'] != true) continue;
      if (cancel.isCompleted) break;
      final result = await _post(
        Uri.parse('$url/Users/AuthenticateWithQuickConnect'),
        headers: headers,
        body: jsonEncode({'Secret': secret}),
        abortTrigger: cancel.future,
      );
      check(result);
      return _authenticatedServer(
        result,
        ServerKind.jellyfin,
        url,
        deviceId,
        abortTrigger: cancel.future,
      );
    }
    if (cancel.isCompleted) throw http.RequestAbortedException();
    throw const ServerAuthenticationException('快速连接已过期，请重新获取授权码');
  }

  Future<Server> _authenticatedServer(
    http.Response response,
    ServerKind kind,
    String url,
    String deviceId, {
    Future<void>? abortTrigger,
  }) async {
    final body = _authenticationBody(response.body);
    final user = body['User'] as Map<String, dynamic>?;
    final token = body['AccessToken'] as String?;
    final userId = user?['Id'] as String?;
    final userName = user?['Name'] as String?;
    final primaryImageTag = user?['PrimaryImageTag'] as String?;
    if (token == null || userId == null || userName == null) {
      throw const ServerAuthenticationException('服务器返回了无效的登录信息');
    }

    final serverInfo = await _publicServerInfo(
      url,
      token,
      abortTrigger: abortTrigger,
    );
    final serverName = serverInfo?['ServerName'] as String?;
    final productName = (serverInfo?['ProductName'] as String?)?.toLowerCase();
    final detectedKind =
        kind == ServerKind.fnos ||
            productName?.contains('fnos') == true ||
            productName?.contains('飞牛') == true
        ? ServerKind.fnos
        : productName?.contains('jellyfin') == true
        ? ServerKind.jellyfin
        : productName?.contains('emby') == true
        ? ServerKind.emby
        : kind;

    return Server(
      id: detectedKind == ServerKind.fnos
          ? 'fnos:$url::$userId'
          : '$url::$userId',
      kind: detectedKind,
      url: url,
      token: token,
      userId: userId,
      userName: userName,
      deviceId: deviceId,
      instanceId: (body['ServerId'] ?? serverInfo?['Id'])?.toString(),
      serverName: serverName,
      icon: _defaultIcon(detectedKind, url, userId, primaryImageTag),
    );
  }

  Future<String> _fnosBase(Uri uri) async {
    if (uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !const {'http', 'https'}.contains(uri.scheme)) {
      throw const ServerAuthenticationException('请输入有效的服务器地址');
    }
    final path = uri.path.toLowerCase();
    final relay = const [
      'fnos.net',
      '5ddd.com',
    ].any((domain) => uri.host == domain || uri.host.endsWith('.$domain'));
    if (relay && !path.endsWith('/emby')) {
      throw const FnosNativeAddressException();
    }
    if (uri.port == 8005 && path == '/v') {
      return uri.origin;
    }
    final nativePath = path.endsWith('/v') || path.contains('/v/api/');
    final nasPort = uri.port == 5666 || uri.port == 5667;
    if (!nativePath && (!nasPort || path.endsWith('/emby'))) {
      return uri.toString();
    }

    // 反代可能复用 NAS 端口。先匿名确认兼容接口，不向原生入口投递密码。
    for (final suffix in ['', '/emby']) {
      final base = '$uri$suffix';
      final response = await _request(
        method: 'GET',
        uri: Uri.parse('$base/System/Info/Public'),
        headers: const {'Accept': 'application/json'},
        followRedirects: false,
        timeout: const Duration(seconds: 5),
      );
      if (response.statusCode != 200) continue;
      try {
        final info = jsonDecode(response.body);
        if (info is Map<String, dynamic> &&
            info['Id'] is String &&
            (info['ServerName'] is String || info['ProductName'] is String)) {
          return base;
        }
      } on FormatException {
        // NAS 登录页可能以 HTTP 200 返回 HTML，继续检查兼容路径。
        continue;
      }
    }
    throw const FnosNativeAddressException();
  }

  Map<String, String> _loginHeaders(String deviceId, [ServerKind? kind]) {
    final authorization = mediaBrowserAuthorizationValue(deviceId: deviceId);
    return {
      'Content-Type': 'application/json',
      // Jellyfin 12 reads client identity from the standard HTTP header.
      'Authorization': authorization,
      // Keep the legacy header for Emby and Emby-compatible servers.
      'X-Emby-Authorization': authorization,
      if (kind == ServerKind.fnos) ...mediaBrowserClientHeaders(deviceId),
    };
  }

  Future<Server> refresh(Server server, {Future<void>? abortTrigger}) async {
    if (server.kind == ServerKind.plex) {
      final response = await _get(
        Uri.parse('${server.url}/library/sections'),
        headers: mediaServerAuthorizationHeaders(server),
        abortTrigger: abortTrigger,
      );
      if (response.statusCode != 200 ||
          jsonDecode(response.body)['MediaContainer'] == null) {
        throw ServerAuthenticationException(
          'Plex 连接失败',
          statusCode: response.statusCode,
        );
      }
      return server;
    }
    var resolved = await _getWithEmbyBaseFallback(
      server,
      '/Users/${server.userId}',
      abortTrigger: abortTrigger,
    );
    final modernJellyfinUrl = server.kind == ServerKind.jellyfin
        ? jellyfinBaseWithoutLegacyPrefix(server.url)
        : null;
    if (modernJellyfinUrl != null &&
        _isRouteCompatibilityFailure(resolved.response)) {
      resolved = await _getWithEmbyBaseFallback(
        server.copyWith(url: modernJellyfinUrl),
        '/Users/${server.userId}',
        abortTrigger: abortTrigger,
      );
    }
    final response = resolved.response;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ServerAuthenticationException(
        '刷新失败：${serverHttpErrorMessage(response.statusCode)}',
        statusCode: response.statusCode,
      );
    }
    final user = jsonDecode(response.body) as Map<String, dynamic>;
    final userName = user['Name'] as String?;
    if (userName == null || userName.trim().isEmpty) {
      throw const ServerAuthenticationException('服务器返回了无效的用户信息');
    }
    final info = await _publicServerInfo(
      resolved.server.url,
      server.token,
      abortTrigger: abortTrigger,
    );
    final serverName = info?['ServerName'] as String?;
    return resolved.server.copyWith(
      userName: userName.trim(),
      // A server name can be edited in the app. Once it exists, retain that
      // display value instead of replacing it during a credentials refresh.
      serverName: resolved.server.serverName?.trim().isNotEmpty == true
          ? resolved.server.serverName
          : serverName?.trim().isNotEmpty == true
          ? serverName!.trim()
          : null,
    );
  }

  Future<void> changePassword(
    Server server, {
    required String currentPassword,
    required String newPassword,
  }) async {
    if (server.kind != ServerKind.emby) {
      throw const ServerAuthenticationException('当前仅支持 Emby 修改密码');
    }
    final response = await _postWithEmbyBaseFallback(
      server,
      '/Users/${server.userId}/Password',
      headers: {
        'Content-Type': 'application/json',
        ...mediaServerAuthorizationHeaders(server),
      },
      body: jsonEncode({'CurrentPw': currentPassword, 'NewPw': newPassword}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ServerAuthenticationException(
        '修改密码失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
  }

  Future<String?> serverName(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    try {
      if (server.kind == ServerKind.plex) {
        final response = await _get(
          Uri.parse('${server.url}/'),
          headers: mediaServerAuthorizationHeaders(server),
          abortTrigger: abortTrigger,
        );
        if (response.statusCode != 200) return null;
        return jsonDecode(
              utf8.decode(response.bodyBytes),
            )['MediaContainer']['friendlyName']
            as String?;
      }
      final response = (await _getWithEmbyBaseFallback(
        server,
        '/System/Info/Public',
        abortTrigger: abortTrigger,
      )).response;
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return (jsonDecode(response.body) as Map<String, dynamic>)['ServerName']
          as String?;
    } on http.RequestAbortedException {
      rethrow;
    } on Object {
      return null;
    }
  }

  /// Finds the compatible API base for an older saved Emya session.
  ///
  /// A successful root probe is authoritative for ordinary Emby servers. The
  /// `/emby` retry is limited to route-compatible failures so restoring a
  /// session never rewrites a valid custom root route speculatively.
  Future<String?> discoverEmyaBasePath(
    Server server, {
    Future<void>? abortTrigger,
  }) async {
    if (!server.kind.supportsEmbyPrefix || !_isRootUrl(server.url)) return null;
    try {
      final response = await _get(
        Uri.parse('${server.url}/System/Info/Public'),
        headers: mediaServerAuthorizationHeaders(server),
        timeout: const Duration(seconds: 6),
        abortTrigger: abortTrigger,
      );
      if (!_shouldTryEmbyPrefix(response)) return null;
      final embyUrl = '${server.url}/emby';
      final prefixed = await _get(
        Uri.parse('$embyUrl/System/Info/Public'),
        headers: mediaServerAuthorizationHeaders(server),
        timeout: const Duration(seconds: 6),
        abortTrigger: abortTrigger,
      );
      if (prefixed.statusCode < 200 || prefixed.statusCode >= 300) return null;
      final decoded = jsonDecode(prefixed.body);
      return decoded is Map<String, dynamic> ? embyUrl : null;
    } on http.RequestAbortedException {
      rethrow;
    } on Object {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _publicServerInfo(
    String serverUrl,
    String token, {
    Future<void>? abortTrigger,
  }) async {
    try {
      final response = await _get(
        Uri.parse('$serverUrl/System/Info/Public'),
        headers: {'X-Emby-Token': token},
        abortTrigger: abortTrigger,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return jsonDecode(response.body) as Map<String, dynamic>;
    } on http.RequestAbortedException {
      rethrow;
    } on Object {
      return null;
    }
  }

  /// Covers old Emya sessions whose API is mounted under `/emby`, without
  /// changing ordinary Emby root routes until they prove incompatible.
  Future<_ResolvedServerResponse> _getWithEmbyBaseFallback(
    Server server,
    String path, {
    Future<void>? abortTrigger,
  }) async {
    final cachedBase = _sessionCache.apiBaseFor(server);
    var requestServer = cachedBase == null
        ? server
        : server.copyWith(url: cachedBase);
    var response = await _get(
      Uri.parse('${requestServer.url}$path'),
      headers: mediaServerAuthorizationHeaders(server),
      timeout: const Duration(seconds: 6),
      abortTrigger: abortTrigger,
    );
    if (cachedBase != null && _isRouteCompatibilityFailure(response)) {
      _sessionCache.invalidateApiBase(server);
      response = await _get(
        Uri.parse('${server.url}$path'),
        headers: mediaServerAuthorizationHeaders(server),
        timeout: const Duration(seconds: 6),
        abortTrigger: abortTrigger,
      );
      requestServer = server;
    }
    if (!_shouldRetryWithEmbyBase(requestServer, response)) {
      if (cachedBase == null &&
          response.statusCode >= 200 &&
          response.statusCode < 300) {
        _sessionCache.rememberApiBase(server, server.url);
      }
      return _ResolvedServerResponse(requestServer, response);
    }
    final resolved = _withEmbyBasePath(server);
    try {
      final fallback = await _get(
        Uri.parse('${resolved.url}$path'),
        headers: mediaServerAuthorizationHeaders(server),
        timeout: const Duration(seconds: 6),
        abortTrigger: abortTrigger,
      );
      if (fallback.statusCode >= 200 && fallback.statusCode < 300) {
        _sessionCache.rememberApiBase(server, resolved.url);
      }
      return _ResolvedServerResponse(resolved, fallback);
    } on http.RequestAbortedException {
      rethrow;
    } on _ServerAuthenticationTransportException {
      rethrow;
    } on Object {
      return _ResolvedServerResponse(server, response);
    }
  }

  Future<http.Response> _postWithEmbyBaseFallback(
    Server server,
    String path, {
    required Map<String, String> headers,
    required String body,
  }) async {
    final cachedBase = _sessionCache.apiBaseFor(server);
    final requestServer = cachedBase == null
        ? server
        : server.copyWith(url: cachedBase);
    var response = await _post(
      Uri.parse('${requestServer.url}$path'),
      headers: headers,
      body: body,
    );
    if (cachedBase != null && _isRouteCompatibilityFailure(response)) {
      _sessionCache.invalidateApiBase(server);
      response = await _post(
        Uri.parse('${server.url}$path'),
        headers: headers,
        body: body,
      );
    }
    if (!_shouldRetryWithEmbyBase(requestServer, response)) return response;
    final resolved = _withEmbyBasePath(server);
    try {
      final fallback = await _post(
        Uri.parse('${resolved.url}$path'),
        headers: headers,
        body: body,
      );
      if (fallback.statusCode >= 200 && fallback.statusCode < 300) {
        _sessionCache.rememberApiBase(server, resolved.url);
      }
      return fallback;
    } on http.RequestAbortedException {
      rethrow;
    } on _ServerAuthenticationTransportException {
      rethrow;
    } on Object {
      return response;
    }
  }

  bool _shouldRetryWithEmbyBase(Server server, http.Response response) {
    if (!server.kind.supportsEmbyPrefix || !_isRootUrl(server.url)) {
      return false;
    }
    if (response.statusCode == 301 ||
        response.statusCode == 302 ||
        response.statusCode == 307 ||
        response.statusCode == 308 ||
        response.statusCode == 404 ||
        response.statusCode == 405) {
      return true;
    }
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    return response.statusCode >= 200 &&
        response.statusCode < 300 &&
        (contentType.contains('text/html') ||
            response.body.trimLeft().startsWith('<'));
  }

  bool _isRouteCompatibilityFailure(http.Response response) =>
      response.statusCode == 301 ||
      response.statusCode == 302 ||
      response.statusCode == 307 ||
      response.statusCode == 308 ||
      response.statusCode == 404 ||
      response.statusCode == 405 ||
      (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          (() {
            final contentType =
                response.headers['content-type']?.toLowerCase() ?? '';
            return contentType.contains('text/html') ||
                response.body.trimLeft().startsWith('<');
          })());

  Server _withEmbyBasePath(Server server) => server.copyWith(
    url: '${server.url.replaceFirst(RegExp(r'/+$'), '')}/emby',
  );

  bool _shouldTryEmbyPrefix(http.Response response) {
    if (response.statusCode == 301 ||
        response.statusCode == 302 ||
        response.statusCode == 307 ||
        response.statusCode == 308 ||
        response.statusCode == 404 ||
        response.statusCode == 405) {
      return true;
    }
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    return response.statusCode >= 200 &&
        response.statusCode < 300 &&
        (contentType.contains('text/html') ||
            response.body.trimLeft().startsWith('<'));
  }

  Map<String, dynamic> _authenticationBody(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Report a server response problem instead of sending callers through the
      // generic network-error branch used for transport exceptions.
    }
    throw const ServerAuthenticationException('服务器返回了无效的登录信息');
  }

  Future<http.Response> _get(
    Uri uri, {
    required Map<String, String> headers,
    Duration? timeout,
    Future<void>? abortTrigger,
  }) => _request(
    method: 'GET',
    uri: uri,
    headers: headers,
    timeout: timeout,
    abortTrigger: abortTrigger,
  );

  Future<http.Response> _post(
    Uri uri, {
    required Map<String, String> headers,
    required String body,
    Duration? timeout,
    Future<void>? abortTrigger,
  }) => _request(
    method: 'POST',
    uri: uri,
    headers: headers,
    body: body,
    timeout: timeout,
    abortTrigger: abortTrigger,
  );

  Future<http.Response> _request({
    bool followRedirects = true,
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    String? body,
    Duration? timeout,
    Future<void>? abortTrigger,
  }) async {
    try {
      return await sendAbortableHttpRequest(
        client: _client,
        method: method,
        uri: uri,
        timeout: timeout ?? requestTimeout,
        followRedirects:
            followRedirects && !headers.containsKey('X-Plex-Token'),
        headers: headers,
        body: body,
        abortTrigger: abortTrigger == null
            ? _disposeAbort.future
            : Future.any([_disposeAbort.future, abortTrigger]),
      );
    } on AbortableHttpTimeoutException {
      throw const _ServerAuthenticationTransportException('服务器响应超时，请检查网络后重试。');
    } on http.RequestAbortedException {
      rethrow;
    } on http.ClientException catch (error) {
      throw _ServerAuthenticationTransportException(
        serverAuthenticationTransportMessage(error, web: kIsWeb),
      );
    }
  }

  void dispose() {
    if (!_disposeAbort.isCompleted) _disposeAbort.complete();
    if (_ownsClient) _client.close();
  }

  String _iconUrl(String serverUrl, String userId, String? tag) {
    if (tag?.isNotEmpty == true) {
      return '$serverUrl/Users/$userId/Images/Primary?tag=$tag';
    }
    return '$serverUrl/web/touchicon.png';
  }

  String? _defaultIcon(
    ServerKind kind,
    String serverUrl,
    String userId,
    String? tag,
  ) {
    if (tag?.isNotEmpty == true) return _iconUrl(serverUrl, userId, tag);
    return 'asset:assets/images/servers/${kind.name}.png';
  }

  String _normalizeUrl(String value) {
    final input = value.trim();
    final withScheme = input.contains('://') ? input : 'https://$input';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const ServerAuthenticationException('请输入有效的服务器地址');
    }
    return uri
        .replace(path: uri.path.replaceFirst(RegExp(r'/+$'), ''))
        .toString()
        .replaceFirst(RegExp(r'/$'), '');
  }

  bool _isRootUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.path.isEmpty || uri.path == '/');
  }

  String _newDeviceId() {
    final random = Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
  }
}

String serverAuthenticationTransportMessage(Object error, {bool web = kIsWeb}) {
  if (!web) return '无法连接服务器，请检查网络后重试。';
  final normalized = error.toString().toLowerCase();
  if (normalized.contains('failed to fetch') ||
      normalized.contains('xmlhttprequest') ||
      normalized.contains('cors') ||
      normalized.contains('mixed content')) {
    return '浏览器无法访问服务器，请在服务器允许当前站点的 CORS 请求并使用兼容的 HTTPS 地址。';
  }
  return '浏览器无法连接服务器，请检查服务器地址、CORS 和 HTTPS 配置。';
}

class ServerAuthenticationException implements Exception {
  const ServerAuthenticationException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class FnosNativeAddressException extends ServerAuthenticationException {
  const FnosNativeAddressException()
    : super('未确认 Emby 兼容服务。暂不支持飞牛原生登录或 fnConnect，请填写兼容服务地址和端口。');
}

class _ServerAuthenticationTransportException
    extends ServerAuthenticationException {
  const _ServerAuthenticationTransportException(super.message);
}

class _ResolvedServerResponse {
  const _ResolvedServerResponse(this.server, this.response);

  final Server server;
  final http.Response response;
}
