import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/abortable_http_request.dart';
import '../../core/network/cove_user_agent.dart';
import '../../core/network/cove_http_client.dart';
import 'server.dart';

/// A user-selectable Emby base URL returned by the optional
/// `emby_ext_domains` extension.
class EmbyDomainRoute {
  const EmbyDomainRoute({required this.name, required this.url});

  final String name;
  final String url;
}

class EmbyRouteProbe {
  const EmbyRouteProbe._({required this.duration, required this.isVerified});

  final Duration duration;
  final bool isVerified;
}

/// Reads the small public contract exposed by `emby_ext_domains`.
///
/// This repository intentionally does not proxy requests, rewrite media URLs,
/// or add returned hosts to the trusted playback-host set. A user has to pick
/// a route and it must identify as the same Emby server before it is saved.
class EmbyDomainRoutesRepository {
  EmbyDomainRoutesRepository({
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 8),
  }) : _client = client ?? CoveNetworkSecurity.createClient(),
       _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration requestTimeout;
  static final _routeCache = <String, List<EmbyDomainRoute>>{};

  bool hasCachedRoutes(Server server) =>
      _ownsClient && _routeCache.containsKey(_cacheKey(server));

  List<EmbyDomainRoute> cachedRoutes(Server server) =>
      _ownsClient ? _routeCache[_cacheKey(server)] ?? const [] : const [];

  /// Returns an empty list for unsupported servers, unavailable extensions,
  /// malformed responses, or invalid route records. Route discovery must not
  /// interfere with normal library or playback requests.
  Future<List<EmbyDomainRoute>> fetch(Server server) async {
    if (server.kind != ServerKind.emby) return const [];
    final cached = cachedRoutes(server);
    try {
      final response = await _client
          .get(
            _extensionUri(server.originUrl),
            headers: withCovePlayerUserAgent({'X-Emby-Token': server.token}),
          )
          .timeout(requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return cached;
      }
      final routes = _parse(response.body);
      if (routes == null) return cached;
      if (_ownsClient) _routeCache[_cacheKey(server)] = routes;
      return routes;
    } on Object {
      return cached;
    }
  }

  /// Checks that a candidate route identifies as the same Emby instance as
  /// the authenticated origin. The origin itself is always a safe fallback.
  Future<bool> canActivate(Server server, EmbyDomainRoute route) async {
    if (server.kind == ServerKind.plex) {
      final base = normalizeRouteUrl(route.url);
      if (base == null) return false;
      try {
        final response = await sendAbortableHttpRequest(
          client: _client,
          method: 'GET',
          uri: Uri.parse('$base/identity'),
          headers: const {'Accept': 'application/json'},
          timeout: requestTimeout,
          followRedirects: false,
        );
        if (response.statusCode != 200) return false;
        final data = jsonDecode(response.body);
        final container = data is Map ? data['MediaContainer'] : null;
        final machine = container is Map
            ? container['machineIdentifier']
            : null;
        return machine is String &&
            server.id == 'plex:$machine:${server.userId}';
      } on Exception {
        return false;
      }
    }
    if (server.kind != ServerKind.emby) return false;
    if (_sameUrl(route.url, server.originUrl)) return true;
    final expected =
        server.instanceId ?? await publicServerId(server.originUrl);
    if (expected == null) return false;
    final candidate = await publicServerId(route.url);
    return candidate != null && candidate == expected;
  }

  /// Measures a public identity request and accepts a route only when it
  /// identifies as the same Emby instance. This is intentionally HTTP based:
  /// ICMP is unavailable on several supported platforms and cannot validate
  /// the server identity.
  Future<EmbyRouteProbe> probe(Server server, EmbyDomainRoute route) async {
    final stopwatch = Stopwatch()..start();
    final verified =
        normalizeRouteUrl(route.url) != null &&
        await canActivate(server, route);
    stopwatch.stop();
    return EmbyRouteProbe._(duration: stopwatch.elapsed, isVerified: verified);
  }

  /// Builds a safe manual candidate from the route editor's separate fields.
  /// It is still only a candidate; [canActivate] must succeed before it can
  /// be saved as the active server route.
  static EmbyDomainRoute? manualRoute({
    required String name,
    required String address,
    String port = '',
    String path = '',
  }) {
    final normalizedName = name.trim();
    final rawAddress = address.trim();
    if (normalizedName.isEmpty || rawAddress.isEmpty) return null;
    final withScheme = rawAddress.contains('://')
        ? rawAddress
        : 'https://$rawAddress';
    final base = Uri.tryParse(withScheme);
    final requestedPort = port.trim();
    final parsedPort = requestedPort.isEmpty
        ? null
        : int.tryParse(requestedPort);
    if (base == null ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.query.isNotEmpty ||
        base.fragment.isNotEmpty ||
        (base.scheme.toLowerCase() != 'http' &&
            base.scheme.toLowerCase() != 'https') ||
        (requestedPort.isNotEmpty &&
            (parsedPort == null || parsedPort < 1 || parsedPort > 65535))) {
      return null;
    }
    final segments = [
      ...base.pathSegments.where((segment) => segment.isNotEmpty),
      ...path.split('/').where((segment) => segment.trim().isNotEmpty),
    ];
    final url = normalizeRouteUrl(
      Uri(
        scheme: base.scheme.toLowerCase(),
        host: base.host,
        port: parsedPort ?? (base.hasPort ? base.port : null),
        pathSegments: segments,
      ).toString(),
    );
    return url == null ? null : EmbyDomainRoute(name: normalizedName, url: url);
  }

  List<EmbyDomainRoute>? _parse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['ok'] != true) return null;
      final data = decoded['data'];
      if (data is! List) return null;

      final routes = <EmbyDomainRoute>[];
      final seenUrls = <String>{};
      for (final raw in data) {
        if (raw is! Map) continue;
        final name = raw['name'];
        final url = raw['url'];
        if (name is! String || url is! String) continue;
        final normalizedName = name.trim();
        final normalizedUrl = normalizeRouteUrl(url);
        if (normalizedName.isEmpty || normalizedUrl == null) continue;
        if (seenUrls.add(normalizedUrl)) {
          routes.add(EmbyDomainRoute(name: normalizedName, url: normalizedUrl));
        }
      }
      return List<EmbyDomainRoute>.unmodifiable(routes);
    } on Object {
      return null;
    }
  }

  String _cacheKey(Server server) =>
      normalizeRouteUrl(server.originUrl) ?? server.originUrl.trim();

  Future<String?> publicServerId(String baseUrl) async {
    for (final uri in _systemInfoUris(baseUrl)) {
      try {
        final response = await _client
            .send(http.Request('GET', uri)..followRedirects = false)
            .then(http.Response.fromStream)
            .timeout(requestTimeout);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          continue;
        }
        final decoded = jsonDecode(response.body);
        final id = decoded is Map ? decoded['Id'] : null;
        if (id is String && id.trim().isNotEmpty) return id;
      } on Object {
        // Try the compatible /emby base path after a route or parse failure.
      }
    }
    return null;
  }

  Uri _extensionUri(String originUrl) => _uriAt(originUrl, const [
    'System',
    'Ext',
    'ServerDomains',
  ], includeEmbyRoot: true);

  Iterable<Uri> _systemInfoUris(String baseUrl) sync* {
    final standard = _uriAt(baseUrl, const ['System', 'Info', 'Public']);
    yield standard;
    final embyPrefixed = _uriAt(baseUrl, const [
      'System',
      'Info',
      'Public',
    ], includeEmbyRoot: true);
    if (embyPrefixed != standard) yield embyPrefixed;
  }

  Uri _uriAt(
    String baseUrl,
    List<String> suffix, {
    bool includeEmbyRoot = false,
  }) {
    final base = Uri.parse(baseUrl);
    final segments = base.pathSegments
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (includeEmbyRoot &&
        (segments.isEmpty || segments.last.toLowerCase() != 'emby')) {
      segments.add('emby');
    }
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      pathSegments: [...segments, ...suffix],
    );
  }

  static String? normalizeRouteUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.scheme.toLowerCase() != 'http' &&
            uri.scheme.toLowerCase() != 'https')) {
      return null;
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return Uri(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    ).toString();
  }

  bool _sameUrl(String first, String second) {
    final normalizedFirst = normalizeRouteUrl(first);
    final normalizedSecond = normalizeRouteUrl(second);
    return normalizedFirst != null && normalizedFirst == normalizedSecond;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
