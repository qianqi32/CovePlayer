part of 'session_controller.dart';

extension _SessionRouteHelpers on SessionController {
  Future<Server> _importRoutes(Server login, List<String> routes) async {
    final old = _servers.where((s) => s.id == login.id).firstOrNull;
    if (routes.isEmpty && old == null) return login;
    final manual = {
      for (final route in old?.manualRoutes ?? const <ServerRoutePreference>[])
        route.url: route,
    };
    final verified = <String>{
      if (old?.instanceId == login.instanceId) ...?old?.verifiedRouteUrls,
    };
    final repository = EmbyDomainRoutesRepository(
      requestTimeout: const Duration(seconds: 3),
    );
    try {
      for (final url in routes.toSet()) {
        if (url == login.url) continue;
        final route = EmbyDomainRoute(name: Uri.parse(url).host, url: url);
        manual[url] = ServerRoutePreference(name: route.name, url: url);
        if (await repository.canActivate(login, route)) {
          verified.add(url);
        } else {
          verified.remove(url);
        }
      }
    } finally {
      repository.dispose();
    }
    return login.copyWith(
      manualRoutes: manual.values.toList(),
      verifiedRouteUrls: verified.toList(),
      routeOrder: [login.url, ...manual.keys],
    );
  }

  Future<void> _persistRecoveredRoute(Server before, String route) async {
    if (_isDisposed) return;
    final current = _servers.where((s) => s.id == before.id).firstOrNull;
    if (current == null ||
        current.token != before.token ||
        current.url != before.url ||
        !current.verifiedRouteUrls.contains(route) ||
        current.hiddenRouteUrls.contains(route)) {
      return;
    }
    final name = current.manualRoutes
        .where((r) => r.url == route)
        .firstOrNull
        ?.name;
    await updateServerRoute(
      current,
      url: route,
      routeName: name ?? Uri.parse(route).host,
    );
  }

  String _normalizeRouteUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      throw ArgumentError.value(value, 'url', 'Invalid server route URL.');
    }
    final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
    return Uri(
      scheme: uri.scheme.toLowerCase(),
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: path,
    ).toString();
  }

  bool _isRootRoute(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.path.isEmpty || uri.path == '/');
  }

  bool _isEmbyRoute(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.pathSegments.length == 1 &&
        uri.pathSegments.single.toLowerCase() == 'emby';
  }

  List<String> _normalizedLibraryIds(Iterable<String> ids) {
    final seen = <String>{};
    return List<String>.unmodifiable([
      for (final id in ids)
        if (id.trim().isNotEmpty && seen.add(id)) id,
    ]);
  }

  List<String> _normalizedRouteUrls(Iterable<String> urls) {
    final seen = <String>{};
    return List<String>.unmodifiable([
      for (final url in urls)
        if (url.trim().isNotEmpty && seen.add(_normalizeRouteUrl(url)))
          _normalizeRouteUrl(url),
    ]);
  }

  Future<void> _backgroundAbortFor(Server server) {
    final fingerprint = _serverSessionFingerprint(server);
    final current = _backgroundAborts[server.id];
    if (current?.fingerprint == fingerprint) return current!.trigger.future;
    if (current != null && !current.trigger.isCompleted) {
      current.trigger.complete();
    }
    final next = _SessionBackgroundAbort(fingerprint);
    _backgroundAborts[server.id] = next;
    return next.trigger.future;
  }

  void _abortBackgroundRequestsFor(String serverId) {
    final current = _backgroundAborts.remove(serverId);
    if (current != null && !current.trigger.isCompleted) {
      current.trigger.complete();
    }
  }

  void _abortAllBackgroundRequests() {
    for (final current in _backgroundAborts.values) {
      if (!current.trigger.isCompleted) current.trigger.complete();
    }
    _backgroundAborts.clear();
  }

  String _serverSessionFingerprint(Server server) => [
    server.id,
    server.url,
    server.originUrl,
    server.userId,
    server.token,
    server.deviceId,
  ].join('\u0000');
}
