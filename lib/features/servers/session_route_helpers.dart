part of 'session_controller.dart';

extension _SessionRouteHelpers on SessionController {
  void _mergeImportedServer(Server server) {
    _abortBackgroundRequestsFor(server.id);
    ServerSessionCache.shared.invalidateSession(server);
    _servers = [
      for (final item in _servers)
        if (item.id == server.id) server else item,
      if (!_servers.any((s) => s.id == server.id)) server,
    ];
    _expiredSessions.remove(server.id);
    _serverReachability[server.id] = true;
    if (_activeServer == null || _activeServer!.id == server.id) {
      _activeServer = server;
    }
  }

  Future<Server> _importRoutes(Server login, BatchServerDraft draft) async {
    final routes = draft.allRoutes;
    final checked = <String, ServerRoutePreference>{};
    final verified = <String>{...login.verifiedRouteUrls};
    final repository = EmbyDomainRoutesRepository(
      requestTimeout: const Duration(seconds: 3),
    );
    try {
      for (var offset = 0; offset < routes.length; offset += 4) {
        await Future.wait(
          routes.skip(offset).take(4).map((r) async {
            final url = _normalizeRouteUrl(r.url);
            if (url == login.url) return;
            final name = r.name.trim().isEmpty
                ? Uri.parse(url).host
                : r.name.trim();
            checked[url] = ServerRoutePreference(url: url, name: name);
            if (await repository.canActivate(
              login,
              EmbyDomainRoute(name: name, url: url),
            )) {
              verified.add(url);
            }
          }),
        );
      }
    } finally {
      repository.dispose();
    }
    final old = _servers.where((s) => s.id == login.id).firstOrNull;
    if (old != null &&
        (old.kind != login.kind ||
            (old.kind == ServerKind.plex &&
                old.token != login.token &&
                old.originUrl != login.url) ||
            (old.instanceId != null &&
                login.instanceId != null &&
                old.instanceId != login.instanceId))) {
      throw const ServerAuthenticationException('服务器身份与本机记录不一致，未合并');
    }
    final manual = {
      for (final r in old?.manualRoutes ?? const <ServerRoutePreference>[])
        r.url: r,
      ...checked,
    };
    return login.copyWith(
      manualRoutes: manual.values.toList(),
      verifiedRouteUrls: {
        ...?old?.verifiedRouteUrls.where((u) => !checked.containsKey(u)),
        ...verified,
      }.toList(),
      routeOrder: {...?old?.routeOrder, login.url, ...manual.keys}.toList(),
      hiddenRouteUrls: old?.hiddenRouteUrls,
      streamUrlPrefix: old?.streamUrlPrefix,
      serverName: draft.displayName.isNotEmpty
          ? draft.displayName
          : old?.serverName,
      note: draft.remark.isNotEmpty ? draft.remark : old?.note,
      icon: importIcon(draft.iconUrl) ?? old?.icon,
      isPrivate: draft.isPrivate || old?.isPrivate == true,
      hiddenLibraryIds: _normalizedLibraryIds([
        ...?old?.hiddenLibraryIds,
        ...draft.hiddenLibraryIds,
      ]),
      libraryOrder: _normalizedLibraryIds([
        ...draft.libraryOrder,
        ...?old?.libraryOrder,
      ]),
      keepAliveDays: old?.keepAliveDays,
      lastWatchedAt: old?.lastWatchedAt,
      lastOpenedAt: old?.lastOpenedAt,
      includeInAggregation: old?.includeInAggregation,
      instanceId: old?.instanceId,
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
