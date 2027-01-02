part of 'home_page.dart';

class _DesktopResourcesPage extends StatefulWidget {
  const _DesktopResourcesPage({
    required this.session,
    required this.preferences,
    required this.onAdd,
    required this.onBatch,
    required this.onOpen,
    required this.onLocal,
    required this.onRemote,
    required this.onScraped,
    required this.onWidgets,
    required this.onServerAction,
  });
  final SessionController session;
  final AppPreferences preferences;
  final VoidCallback onAdd, onBatch, onLocal, onRemote, onScraped, onWidgets;
  final ValueChanged<Server> onOpen;
  final void Function(Server, _WindowsServerMenuAction) onServerAction;
  @override
  State<_DesktopResourcesPage> createState() => _DesktopResourcesPageState();
}

class _DesktopResourcesPageState extends State<_DesktopResourcesPage> {
  final _repository = MediaServerRepository();
  final _routes = EmbyDomainRoutesRepository();
  final _summaries = <String, ServerLibrarySummaryController>{};
  final _collections = <String, int>{};
  final _latency = <String, int>{};
  final _failed = <String>{};
  final _testing = <String>{};
  List<Server> _servers = [];
  int _filter = 0;
  String? _root;
  List<RemoteMediaConnection> _connections = [];
  int? _works, _cache;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(_DesktopResourcesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(_servers, _visible)) _reload();
  }

  List<Server> get _visible => widget.session.servers
      .where((s) => !s.isPrivate || widget.preferences.showPrivateServers)
      .toList();
  void _reload() {
    _servers = _visible;
    final generation = ++_generation;
    for (final controller in _summaries.values) {
      controller.dispose();
    }
    _summaries.clear();
    _collections.clear();
    _latency.clear();
    _failed.clear();
    _testing.clear();
    for (final s in _servers) {
      final c = ServerLibrarySummaryController(
        s,
        () => _repository.librarySummary(s),
        abortableFetch: (abort) =>
            _repository.librarySummary(s, abortTrigger: abort),
      );
      _summaries[s.id] = c;
      c.addListener(_changed);
      unawaited(
        c.load().then((_) {
          if (generation == _generation) _changed();
        }),
      );
      unawaited(_loadCollections(s, generation));
    }
    unawaited(_local(generation));
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadCollections(Server s, int generation) async {
    try {
      final count = await _repository.desktopCollectionCount(s);
      if (mounted && generation == _generation) {
        setState(() => _collections[s.id] = count);
      }
    } on Object {
      if (mounted && generation == _generation) {
        setState(() => _collections.remove(s.id));
      }
    }
  }

  Future<void> _local(int generation) async {
    try {
      final root = await LocalMediaStateStore().readLastRoot();
      final connections = await RemoteMediaConnectionStore(desktop: true)
          .read();
      if (!mounted || generation != _generation) return;
      setState(() {
        _root = root;
        _connections = connections;
      });
      final bytes = await CoveImageCacheManager.instance.cacheSizeBytes();
      if (!mounted || generation != _generation) return;
      setState(() => _cache = bytes);
      final store = await ScrapedLibraryStore.open();
      final count = await store.workCount();
      if (mounted && generation == _generation) setState(() => _works = count);
    } catch (_) {
      if (mounted && generation == _generation) {
        showCoveFeedback(
          context,
          '部分本地资源统计读取失败',
          severity: CoveFeedbackSeverity.warning,
        );
      }
    }
  }

  Future<void> _probe(Server s) async {
    if (!_testing.add(s.id)) return;
    final generation = _generation;
    _changed();
    try {
      final watch = Stopwatch()..start();
      final result = await _repository.librarySummary(s);
      if (!mounted || generation != _generation) return;
      if (result.isReachable) {
        _latency[s.id] = watch.elapsedMilliseconds;
        _failed.remove(s.id);
      } else {
        _failed.add(s.id);
      }
    } catch (_) {
      if (mounted && generation == _generation) _failed.add(s.id);
    } finally {
      if (mounted && generation == _generation) {
        _testing.remove(s.id);
        _changed();
      }
    }
  }

  Future<void> _activate(Server server, EmbyDomainRoute route) async {
    try {
      final result = await _routes.probe(server, route);
      if (!mounted) return;
      if (!result.isVerified) {
        showCoveFeedback(
          context,
          '无法验证该线路的服务器身份',
          severity: CoveFeedbackSeverity.error,
        );
        return;
      }
      await widget.session.updateServerRoute(
        server,
        url: route.url,
        routeName: route.name,
      );
    } catch (_) {
      if (mounted) {
        showCoveFeedback(
          context,
          '切换线路失败',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<void> _switchRoute(BuildContext anchor, Server s) async {
    final routes = await _routes.fetch(s);
    if (!mounted || !anchor.mounted || !_servers.contains(s)) return;
    final choices = {
      for (final r in [
        EmbyDomainRoute(name: '主线路', url: s.originUrl),
        ...routes,
        for (final r in s.manualRoutes)
          EmbyDomainRoute(name: r.name, url: r.url),
        EmbyDomainRoute(name: s.routeName, url: s.url),
      ])
        if (!s.hiddenRouteUrls.contains(r.url)) r.url: r,
    };
    await showCoveDesktopPopoverMenu(anchor, [
      for (final r in choices.values)
        CoveWindowsMenuItem(
          label: r.name,
          selected: r.url == s.url,
          onPressed: () => _activate(s, r),
        ),
      if (s.kind.hasRoutes)
        CoveWindowsMenuItem(
          label: '管理线路',
          separatorBefore: true,
          onPressed: () =>
              widget.onServerAction(s, _WindowsServerMenuAction.routes),
        ),
    ]);
  }

  void _backup(DesktopBackupAction action) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => WebDavBackupPage(
        initialAction: action,
        preferences: widget.preferences,
        sessionController: widget.session,
      ),
    ),
  );
  @override
  void dispose() {
    for (final c in _summaries.values) {
      c.dispose();
    }
    _routes.dispose();
    _repository.dispose();
    super.dispose();
  }

  Widget _resourceToolbar() {
    const filters = ['全部资源', '媒体服务器', '本地与远程', '刮削与组件'];
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      runSpacing: 6,
      children: [
        Text('资源管理', style: Theme.of(context).textTheme.titleLarge),
        CinemaButton(
          Icons.add,
          '添加资源',
          widget.onAdd,
          key: const ValueKey('desktop-add-resource'),
        ),
        CoveMenuButton(
          actions: [
            CoveMenuAction(
              label: '批量粘贴文本',
              onPressed: widget.onBatch,
            ),
            CoveMenuAction(
              label: '从备份文件导入',
              onPressed: () async {
                final decoded = await pickAndDecodeBackupFile(context);
                if (decoded != null && mounted) {
                  await confirmServerImport(
                    context,
                    decoded,
                    widget.session,
                    widget.preferences,
                  );
                }
              },
            ),
          ],
          builder: (ctx, open, _) => CoveDesktopPill(
            onPressed: open,
            child: const Text('导入服务器  ⌄'),
          ),
        ),
        CoveMenuButton(
          actions: [
            for (final (i, label) in filters.indexed)
              CoveMenuAction(
                label: label,
                selected: _filter == i,
                onPressed: () => setState(() => _filter = i),
              ),
          ],
          builder: (ctx, open, _) => CoveDesktopPill(
            onPressed: open,
            child: Text('${filters[_filter]}  ⌄'),
          ),
        ),
        CinemaButton(Icons.refresh, '刷新状态', () => setState(_reload)),
        CinemaButton(
          widget.preferences.showPrivateServers
              ? Icons.visibility
              : Icons.visibility_off,
          '切换私密资源',
          () => widget.preferences.setShowPrivateServers(
            !widget.preferences.showPrivateServers,
          ),
        ),
        CinemaButton(Icons.speed, '一键测速', () {
          for (final s in _servers) {
            unawaited(_probe(s));
          }
        }),
        CoveMenuButton(
          actions: [
            CoveMenuAction(
              label: widget.preferences.playerUiPreferences.serverPrivacyMode
                  ? '关闭隐私展示模式'
                  : '开启隐私展示模式',
              onPressed: () async {
                final ui = widget.preferences.playerUiPreferences;
                await widget.preferences.setPlayerUiPreferences(
                  ui.copyWith(serverPrivacyMode: !ui.serverPrivacyMode),
                );
              },
            ),
            CoveMenuAction(label: '批量导入', onPressed: widget.onBatch),
            CoveMenuAction(
              label: 'WebDAV 同步',
              onPressed: () => _backup(DesktopBackupAction.webDav),
            ),
            CoveMenuAction(
              label: '清理缓存',
              onPressed: () => showCoveDialog<void>(
                context,
                builder: (_) => const CoveDesktopDialog(
                  title: Text('清理缓存'),
                  content: SingleChildScrollView(child: _CacheSummarySection()),
                ),
              ),
            ),
          ],
          builder: (context, open, _) =>
              CinemaButton(Icons.more_horiz, '更多', open),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 6, 24, 32),
      children: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Text(
                '资源库',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            CoveDesktopPill(
              onPressed: () => _backup(DesktopBackupAction.exportLocal),
              child: const Text('导出配置'),
            ),
            CoveDesktopPill(
              onPressed: () => _backup(DesktopBackupAction.importLocal),
              child: const Text('导入配置'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!widget.preferences.playerUiPreferences.serverPrivacyMode)
          _summary(),
        const SizedBox(height: 20),
        _resourceToolbar(),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 870
                ? 3
                : box.maxWidth >= 560
                ? 2
                : 1;
            final width = (box.maxWidth - 12 * (columns - 1)) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final card in _cards())
                  SizedBox(width: width, height: 142, child: card),
              ],
            );
          },
        ),
      ],
    );
  }
}
