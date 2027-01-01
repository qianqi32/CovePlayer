import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../ui/cove_poster_image.dart';
import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_interactive.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/platform_interactions.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../ui/cove_cupertino_switch.dart';
import 'emby_domain_routes_repository.dart';
import 'server.dart';
import 'server_kind_icon.dart';
import 'server_icon_cache.dart';
import 'session_controller.dart';

part 'server_routes_cupertino.dart';
part 'server_manual_route_dialog.dart';

class ServerRoutesPage extends StatefulWidget {
  const ServerRoutesPage({
    super.key,
    required this.server,
    required this.sessionController,
    this.repository,
    this.dialog = false,
    this.sheet = false,
    this.draftMode = false,
  });

  final Server server;
  final SessionController sessionController;
  final EmbyDomainRoutesRepository? repository;
  final bool dialog;
  final bool sheet;
  final bool draftMode;

  @override
  State<ServerRoutesPage> createState() => _ServerRoutesPageState();
}

class _ServerRoutesPageState extends State<ServerRoutesPage> {
  late final EmbyDomainRoutesRepository _repository;
  late final bool _ownsRepository;
  late Future<List<EmbyDomainRoute>> _routes;
  late List<EmbyDomainRoute> _discoveredRoutes;
  late Server _server;
  late List<ServerRoutePreference> _manualRoutes;
  late List<String> _routeOrder;
  late List<String> _verifiedRouteUrls;
  late List<String> _hiddenRouteUrls;
  final _probes = <String, EmbyRouteProbe>{};
  final _testingUrls = <String>{};
  var _discovering = false;
  var _discoveryGeneration = 0;
  String? _changingUrl;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? EmbyDomainRoutesRepository();
    _ownsRepository = widget.repository == null;
    _server = widget.server;
    _manualRoutes = List.of(_server.manualRoutes);
    _routeOrder = List.of(_server.routeOrder);
    _verifiedRouteUrls = List.of(_server.verifiedRouteUrls);
    _hiddenRouteUrls = List.of(_server.hiddenRouteUrls);
    _discoveredRoutes = _repository.cachedRoutes(_server);
    _discovering = !_repository.hasCachedRoutes(_server);
    _routes = _discoverRoutes(_server);
  }

  @override
  void dispose() {
    if (_ownsRepository) _repository.dispose();
    super.dispose();
  }

  Future<List<EmbyDomainRoute>> _discoverRoutes(Server server) async {
    final generation = ++_discoveryGeneration;
    final routes = await _repository.fetch(server);
    if (mounted && generation == _discoveryGeneration) {
      setState(() {
        _discoveredRoutes = routes;
        _discovering = false;
      });
    }
    return routes;
  }

  Future<void> _addManualRoute() async {
    final route = await _showManualRouteEditor();
    if (!mounted || route == null) return;
    setState(() {
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, route.url));
      _manualRoutes.add(
        ServerRoutePreference(name: route.name, url: route.url),
      );
      _hiddenRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      _routeOrder.removeWhere((url) => _sameRoute(url, route.url));
      _routeOrder.add(route.url);
    });
    await _persistRoutePreferences();
    await _test(route);
  }

  Future<EmbyDomainRoute?> _showManualRouteEditor({EmbyDomainRoute? initial}) {
    if (widget.sheet) {
      return showCoveAdaptiveSheet<EmbyDomainRoute>(
        context,
        builder: (_) => _ManualRouteDialog(
          server: _server,
          initial: initial,
          cupertinoSheet: true,
        ),
      );
    }
    return showCoveDialog<EmbyDomainRoute>(
      context,
      builder: (_) => _ManualRouteDialog(server: _server, initial: initial),
    );
  }

  Future<void> _test(EmbyDomainRoute route) async {
    if (_testingUrls.contains(route.url)) return;
    setState(() => _testingUrls.add(route.url));
    final probe = await _repository.probe(_server, route);
    if (!mounted) return;
    setState(() {
      _testingUrls.remove(route.url);
      _probes[route.url] = probe;
      _verifiedRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      if (probe.isVerified) _verifiedRouteUrls.add(route.url);
    });
    await _persistRoutePreferences();
  }

  Future<void> _select(EmbyDomainRoute route) async {
    if (widget.draftMode) {
      final updated = _server.copyWith(url: route.url, routeName: route.name);
      if (mounted) Navigator.of(context).pop(updated);
      return;
    }
    if (_sameRoute(route.url, _server.url) || _changingUrl != null) {
      return;
    }
    setState(() => _changingUrl = route.url);
    final verified = await _repository.canActivate(_server, route);
    if (!mounted) return;
    if (!verified) {
      setState(() => _changingUrl = null);
      showCoveFeedback(
        context,
        context.l10n.text(
          '\u65e0\u6cd5\u9a8c\u8bc1\u8be5\u670d\u52a1\u5668\u7ebf\u8def',
        ),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }

    try {
      final updated = await widget.sessionController.updateServerRoute(
        _server,
        url: route.url,
        routeName: route.name,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } on Object {
      if (!mounted) return;
      setState(() => _changingUrl = null);
      showCoveFeedback(
        context,
        context.l10n.text(
          '\u65e0\u6cd5\u5207\u6362\u670d\u52a1\u5668\u7ebf\u8def',
        ),
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  Future<void> _testAll(List<EmbyDomainRoute> routes) async {
    if (_changingUrl != null || routes.isEmpty) return;
    await Future.wait(routes.map(_test));
  }

  Future<void> _editRoute(EmbyDomainRoute route) async {
    final updated = await _showManualRouteEditor(initial: route);
    if (!mounted || updated == null) return;
    final selected = _sameRoute(route.url, _server.url);
    final origin = _isOrigin(route);
    setState(() {
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, route.url));
      _verifiedRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      _hiddenRouteUrls.add(route.url);
      _hiddenRouteUrls.removeWhere((url) => _sameRoute(url, updated.url));
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, updated.url));
      _manualRoutes.add(
        ServerRoutePreference(name: updated.name, url: updated.url),
      );
      final index = _routeOrder.indexWhere((url) => _sameRoute(url, route.url));
      _routeOrder.removeWhere((url) => _sameRoute(url, route.url));
      if (index < 0 || index >= _routeOrder.length) {
        _routeOrder.add(updated.url);
      } else {
        _routeOrder.insert(index, updated.url);
      }
    });
    await _persistRoutePreferences();
    if (selected || origin) {
      final nextServer = await widget.sessionController.updateServerRoute(
        _server,
        url: updated.url,
        originUrl: origin ? updated.url : null,
        routeName: updated.name,
      );
      if (!mounted) return;
      setState(() {
        _server = nextServer;
        _discoveredRoutes = _repository.cachedRoutes(nextServer);
        _discovering = !_repository.hasCachedRoutes(nextServer);
        _routes = _discoverRoutes(nextServer);
      });
    }
    await _test(updated);
  }

  Future<void> _deleteRoute(EmbyDomainRoute route) async {
    if (_isOrigin(route) || _sameRoute(route.url, _server.url)) return;
    setState(() {
      final wasManual = _manualRoutes.any(
        (item) => _sameRoute(item.url, route.url),
      );
      _manualRoutes.removeWhere((item) => _sameRoute(item.url, route.url));
      _verifiedRouteUrls.removeWhere((url) => _sameRoute(url, route.url));
      if (!wasManual) _hiddenRouteUrls.add(route.url);
      _routeOrder.removeWhere((url) => _sameRoute(url, route.url));
      _probes.remove(route.url);
    });
    await _persistRoutePreferences();
  }

  Future<void> _persistRoutePreferences() async {
    if (widget.draftMode) {
      if (mounted) {
        setState(() {
          _server = _server.copyWith(
            routeOrder: _routeOrder,
            manualRoutes: _manualRoutes,
            verifiedRouteUrls: _verifiedRouteUrls,
            hiddenRouteUrls: _hiddenRouteUrls,
          );
        });
      }
      return;
    }
    final updated = await widget.sessionController.updateRoutePreferences(
      _server,
      routeOrder: _routeOrder,
      manualRoutes: _manualRoutes,
      verifiedRouteUrls: _verifiedRouteUrls,
      hiddenRouteUrls: _hiddenRouteUrls,
    );
    if (mounted) setState(() => _server = updated);
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<List<EmbyDomainRoute>>(
      future: _routes,
      initialData: _discoveredRoutes,
      builder: (context, snapshot) {
        final routes = _visibleRoutes(snapshot.data ?? const []);
        final list = ReorderableListView.builder(
          padding: widget.sheet
              ? const EdgeInsets.only(bottom: 16)
              : EdgeInsets.fromLTRB(
                  widget.dialog && isWindowsDesktop ? 0 : 12,
                  12,
                  widget.dialog && isWindowsDesktop ? 0 : 12,
                  widget.dialog && isWindowsDesktop ? 12 : 96,
                ),
          itemCount: routes.length,
          onReorderItem: (oldIndex, newIndex) async {
            final reordered = [...routes];
            final moved = reordered.removeAt(oldIndex);
            reordered.insert(newIndex, moved);
            setState(
              () => _routeOrder = [for (final route in reordered) route.url],
            );
            await _persistRoutePreferences();
          },
          itemBuilder: (context, index) {
            final route = routes[index];
            final selected = _sameRoute(route.url, _server.url);
            final changing = route.url == _changingUrl;
            if (widget.sheet) {
              return _cupertinoRouteTile(
                route,
                index: index,
                selected: selected,
                changing: changing,
              );
            }
            if (widget.dialog && isWindowsDesktop) {
              return _windowsRouteTile(
                route,
                index: index,
                selected: selected,
                changing: changing,
              );
            }
            return CoveInteractiveSurface(
              key: ValueKey(route.url),
              autofocus: selected,
              onTap: changing ? null : () => _select(route),
              semanticLabel: '${route.name}, ${route.url}',
              child: CoveCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  minTileHeight: 64,
                  enabled: !changing,
                  leading: Radio<String>(value: route.url),
                  title: Text(route.name),
                  subtitle: _RouteProbeLabel(
                    url: route.url,
                    testing: _testingUrls.contains(route.url),
                    probe: _probes[route.url],
                  ),
                  trailing: changing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : CoveMenuButton(
                          cupertinoPressToOpen: true,
                          actions: [
                            CoveMenuAction(
                              onPressed: () => _editRoute(route),
                              label: context.l10n.text('\u7f16\u8f91'),
                            ),
                            if (!selected && !_isOrigin(route))
                              CoveMenuAction(
                                onPressed: () => _deleteRoute(route),
                                label: context.l10n.text('\u5220\u9664'),
                                destructive: true,
                              ),
                          ],
                          builder: (context, onPressed, isOpen) =>
                              CoveIconButton(
                                onPressed: onPressed,
                                icon: const Icon(Icons.more_vert),
                                tooltip: context.l10n.text(
                                  '\u66f4\u591a\u9009\u9879',
                                ),
                              ),
                        ),
                ),
              ),
            );
          },
        );
        if (widget.sheet || widget.dialog && isWindowsDesktop) return list;
        return RadioGroup<String>(
          groupValue: _server.url,
          onChanged: (url) {
            if (url == null) return;
            final matches = routes.where((item) => _sameRoute(item.url, url));
            if (matches.isNotEmpty) _select(matches.first);
          },
          child: list,
        );
      },
    );
    Future<void> testAll() => _testAll(_visibleRoutes(_discoveredRoutes));

    if (widget.sheet) {
      return _buildCupertinoSheet(body: body, onTestAll: testAll);
    }

    if (widget.dialog && isWindowsDesktop) {
      final height = (MediaQuery.sizeOf(context).height - 190)
          .clamp(320.0, 520.0)
          .toDouble();
      return CoveDialog(
        constraints: const BoxConstraints(maxWidth: 700, maxHeight: 700),
        title: Text(context.l10n.text('\u670d\u52a1\u5668\u7ebf\u8def')),
        content: SizedBox(
          width: 640,
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.text('\u5f53\u524d\u7ebf\u8def'),
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _server.routeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                  CoveButton(
                    tone: CoveButtonTone.outlined,
                    onPressed: _changingUrl == null ? testAll : null,
                    icon: const Icon(Icons.network_ping_rounded, size: 18),
                    child: Text(context.l10n.text('\u6d4b\u8bd5\u5168\u90e8')),
                  ),
                  const SizedBox(width: 8),
                  CoveButton(
                    tone: CoveButtonTone.filled,
                    onPressed: _changingUrl == null ? _addManualRoute : null,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    child: Text(context.l10n.text('\u6dfb\u52a0\u7ebf\u8def')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              Expanded(child: body),
            ],
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('\u5173\u95ed'),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    }
    return CovePageScaffold(
      title: context.l10n.text('\u670d\u52a1\u5668\u7ebf\u8def'),
      actions: [
        CoveIconButton(
          onPressed: _changingUrl == null ? testAll : null,
          icon: const Icon(Icons.network_ping_rounded),
          tooltip: context.l10n.text('\u6d4b\u8bd5\u5168\u90e8\u7ebf\u8def'),
        ),
        const SizedBox(width: 8),
      ],
      onPrimaryAction: _changingUrl == null ? _addManualRoute : null,
      primaryActionTooltip: context.l10n.text(
        '\u624b\u52a8\u6dfb\u52a0\u7ebf\u8def',
      ),
      body: body,
    );
  }

  Widget _windowsRouteTile(
    EmbyDomainRoute route, {
    required int index,
    required bool selected,
    required bool changing,
  }) => Padding(
    key: ValueKey(route.url),
    padding: const EdgeInsets.only(bottom: 4),
    child: CoveCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Icon(
            selected ? Icons.check_circle_rounded : Icons.route_outlined,
            size: 20,
            color: selected ? Theme.of(context).colorScheme.primary : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        route.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.text('\u5f53\u524d\u7ebf\u8def'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                _RouteProbeLabel(
                  url: route.url,
                  testing: _testingUrls.contains(route.url),
                  probe: _probes[route.url],
                ),
              ],
            ),
          ),
          if (changing)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (!selected)
            CoveButton(
              tone: CoveButtonTone.outlined,
              onPressed: () => _select(route),
              child: Text(context.l10n.text('\u5207\u6362')),
            ),
          const SizedBox(width: 6),
          CoveMenuButton(
            actions: [
              CoveMenuAction(
                onPressed: () => _editRoute(route),
                label: context.l10n.text('\u7f16\u8f91'),
                icon: Icons.edit_outlined,
              ),
              if (!selected && !_isOrigin(route))
                CoveMenuAction(
                  onPressed: () => _deleteRoute(route),
                  label: context.l10n.text('\u5220\u9664'),
                  icon: Icons.delete_outline_rounded,
                  destructive: true,
                ),
            ],
            builder: (context, onPressed, isOpen) => CoveIconButton(
              onPressed: onPressed,
              icon: const Icon(Icons.more_vert_rounded, size: 18),
              tooltip: context.l10n.text('\u66f4\u591a\u9009\u9879'),
            ),
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.drag_indicator_rounded, size: 18),
            ),
          ),
        ],
      ),
    ),
  );

  List<EmbyDomainRoute> _visibleRoutes(List<EmbyDomainRoute> extensionRoutes) {
    final routes = <EmbyDomainRoute>[
      EmbyDomainRoute(
        name: context.l10n.text('\u4e3b\u7ebf\u8def'),
        url: _server.originUrl,
      ),
      for (final route in extensionRoutes)
        if (!_sameRoute(route.url, _server.originUrl) &&
            !_hiddenRouteUrls.any((url) => _sameRoute(url, route.url)))
          route,
      for (final route in _manualRoutes)
        if (!_sameRoute(route.url, _server.originUrl) &&
            !_hiddenRouteUrls.any((url) => _sameRoute(url, route.url)) &&
            !extensionRoutes.any((item) => _sameRoute(item.url, route.url)))
          EmbyDomainRoute(name: route.name, url: route.url),
    ];
    final order = <String, int>{
      for (var index = 0; index < _routeOrder.length; index++)
        _routeKey(_routeOrder[index]): index,
    };
    routes.sort((left, right) {
      final leftIndex = order[_routeKey(left.url)] ?? routes.length;
      final rightIndex = order[_routeKey(right.url)] ?? routes.length;
      return leftIndex == rightIndex ? 0 : leftIndex.compareTo(rightIndex);
    });
    return routes;
  }

  bool _isOrigin(EmbyDomainRoute route) =>
      _sameRoute(route.url, _server.originUrl);

  String _routeKey(String value) =>
      EmbyDomainRoutesRepository.normalizeRouteUrl(value) ?? value;

  bool _sameRoute(String first, String second) =>
      EmbyDomainRoutesRepository.normalizeRouteUrl(first) ==
      EmbyDomainRoutesRepository.normalizeRouteUrl(second);
}

class _RouteProbeLabel extends StatelessWidget {
  const _RouteProbeLabel({
    required this.url,
    required this.testing,
    required this.probe,
  });

  final String url;
  final bool testing;
  final EmbyRouteProbe? probe;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
      if (testing)
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        )
      else if (probe != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            probe!.isVerified
                ? 'Ping ${probe!.duration.inMilliseconds} ms'
                : context.l10n.text('不可用'),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: probe!.isVerified
                  ? Colors.green.shade700
                  : Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
    ],
  );
}
