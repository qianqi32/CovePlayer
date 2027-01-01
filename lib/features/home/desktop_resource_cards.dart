part of 'home_page.dart';

extension _DesktopResourceCards on _DesktopResourcesPageState {
  Widget _summary() {
    final summaries = _summaries.values
        .map((c) => c.data)
        .whereType<ServerLibrarySummary>();
    final movies = summaries.fold(0, (n, s) => n + s.movies),
        series = summaries.fold(0, (n, s) => n + s.series);
    final sets = _collections.values.fold(0, (n, c) => n + c);
    final total = movies + series + sets;
    final online = _servers.where((s) => _online(s) == true).length;
    final partial =
        summaries.length < _servers.length ||
        _collections.length < _servers.length;
    Widget stat(String title, String detail, {Widget? bar}) => Expanded(
      child: Row(
        spacing: 10,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelMedium),
          Expanded(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (bar != null)
            SizedBox(
              width: 74,
              height: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: bar,
              ),
            ),
        ],
      ),
    );
    return SizedBox(
      height: 102,
      child: CoveDesktopPanel(
        radius: 18,
        color: desktopSoftFill(context),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Row(
              spacing: 24,
              children: [
                stat(
                  '媒体源在线',
                  '$online/${_servers.length}   本地 ${_root == null ? 0 : 1} · 远程 ${_connections.length}',
                  bar: LinearProgressIndicator(
                    value: _servers.isEmpty ? 0 : online / _servers.length,
                  ),
                ),
                stat(
                  '总片库规模',
                  '$total${partial ? "+" : ""}   电影 $movies · 剧集 $series · 合集 $sets',
                ),
              ],
            ),
            Row(
              spacing: 24,
              children: [
                stat(
                  '刮削与缓存',
                  '${_works ?? "—"} 部 · ${_cache == null ? "—" : (_cache! / 1048576).toStringAsFixed(1)} MB',
                ),
                stat(
                  '片库来源分布',
                  partial
                      ? '已统计 ${summaries.length} 个来源'
                      : '${_servers.length} 个来源',
                  bar: Row(
                    children: [
                      for (final (i, s) in _servers.indexed)
                        if (_count(s) > 0)
                          Expanded(
                            flex: _count(s),
                            child: Tooltip(
                              message:
                                  '${s.displayName} · ${(_count(s) * 100 / total).toStringAsFixed(1)}%',
                              child: ColoredBox(
                                color:
                                    Colors.primaries[(i + 8) %
                                        Colors.primaries.length],
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  int _count(Server s) {
    final data = _summaries[s.id]?.data;
    return (data?.movies ?? 0) +
        (data?.series ?? 0) +
        (_collections[s.id] ?? 0);
  }

  bool? _online(Server server) {
    final id = server.id;
    if (_failed.contains(id)) return false;
    if (_latency.containsKey(id)) return true;
    final summary = _summaries[id];
    if (summary == null || summary.isLoading || summary.isRefreshing) {
      return widget.session.serverReachability(server);
    }
    if (summary.error != null || summary.refreshError != null) return false;
    return summary.data?.isReachable;
  }

  Iterable<Widget> _cards() sync* {
    final masked = widget.preferences.playerUiPreferences.serverPrivacyMode;
    if (_filter == 0 || _filter == 1) {
      for (final (i, s) in _servers.indexed) {
        final data = _summaries[s.id]?.data;
        final actions = [
          CoveWindowsMenuItem(
            label: '切换服务器',
            icon: Icons.swap_horiz,
            onPressed: () => widget.onOpen(s),
          ),
          CoveWindowsMenuItem(
            label: '测速',
            icon: Icons.speed,
            onPressed: () => _probe(s),
          ),
          for (final action in _windowsServerMenuActions(
            context,
            s,
            canMoveUp: i > 0,
            canMoveDown: i < _servers.length - 1,
            onAction: (action) => widget.onServerAction(s, action),
          ))
            CoveWindowsMenuItem(
              icon: action.icon,
              label: action.label,
              onPressed: action.onPressed,
              destructive: action.destructive,
              separatorBefore: action.separatorBefore,
            ),
        ];
        yield CoveWindowsContextFlyout(
          items: actions,
          child: _card(
            icon: ServerKindIcon(s.kind, size: 36),
            title: masked ? '服务器 ${i + 1}' : s.displayName,
            detail: masked
                ? s.kind.label
                : '${s.kind.label} · ${Uri.tryParse(s.url)?.scheme.toUpperCase()} · ${s.includeInAggregation ? "参与聚合" : "独立"}',
            status: masked
                ? null
                : Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: switch (_online(s)) {
                          true => Colors.green,
                          false => Colors.redAccent,
                          null => Colors.grey,
                        },
                      ),
                      if (s.isPrivate) const Icon(Icons.lock_outline, size: 14),
                      if (s.id == widget.session.activeServer?.id)
                        const Text(' 当前', style: TextStyle(fontSize: 11)),
                    ],
                  ),
            stats: masked
                ? ['隐私展示模式']
                : [
                    '电影  ${data?.movies ?? "—"}',
                    '剧集  ${data?.series ?? "—"}',
                    '合集  ${_collections[s.id] ?? "—"}',
                  ],
            route: masked
                ? '线路管理'
                : '${s.routeName}   ${_testing.contains(s.id)
                      ? "测速中"
                      : _failed.contains(s.id)
                      ? "连接失败"
                      : _latency.containsKey(s.id)
                      ? "${_latency[s.id]} ms"
                      : ""}',
            open: () => widget.onOpen(s),
            manage: (anchor) => showCoveDesktopPopoverMenu(anchor, actions),
            switchRoute: s.kind.hasRoutes
                ? (anchor) => _switchRoute(anchor, s)
                : null,
          ),
        );
      }
    }
    if (_filter == 0 || _filter == 2) {
      yield _card(
        icon: const Icon(Icons.folder_outlined, size: 32),
        title: '本地文件夹',
        detail: masked ? '浏览本机文件' : _root ?? '浏览本机文件',
        stats: ['本地媒体', '文件夹'],
        route: '打开本地媒体',
        open: widget.onLocal,
        manage: (_) => widget.onAdd(),
      );
      for (final c in _connections) {
        yield _card(
          icon: const Icon(Icons.cloud_outlined, size: 32),
          title: masked ? '远程文件' : c.name,
          detail: c.protocol.name,
          stats: masked
              ? ['远程媒体']
              : [c.reauthorizationRequired ? '需重新授权' : '已配置', '远程媒体'],
          route: '浏览文件',
          open: () => openRemoteMediaConnection(
            context,
            connection: c,
            preferences: widget.preferences,
          ),
          manage: (_) => widget.onRemote(),
        );
      }
      yield _card(
        icon: const Icon(Icons.lan_outlined, size: 32),
        title: '远程文件',
        detail: 'SMB · WebDAV · 115 · AList',
        stats: ['${_connections.length} 个连接', '网络目录'],
        route: '管理远程连接',
        open: widget.onRemote,
        manage: (_) => widget.onRemote(),
      );
    }
    if (_filter == 0 || _filter == 3) {
      yield _card(
        icon: const Icon(Icons.movie_filter_outlined, size: 32),
        title: '刮削海报墙',
        detail: '本地与网络媒体库',
        stats: ['${_works ?? "—"} 部作品', '扫描与匹配'],
        route: '浏览海报墙',
        open: widget.onScraped,
        manage: (_) => widget.onScraped(),
      );
      yield _card(
        icon: const Icon(Icons.widgets_outlined, size: 32),
        title: 'Forward 组件中心',
        detail: 'WebView2',
        stats: ['扩展组件', '安装与更新'],
        route: '打开组件中心',
        open: widget.onWidgets,
        manage: (_) => widget.onWidgets(),
      );
    }
  }

  Widget _card({
    required Widget icon,
    required String title,
    required String detail,
    required List<String> stats,
    required String route,
    required VoidCallback open,
    required ValueChanged<BuildContext> manage,
    Widget? status,
    ValueChanged<BuildContext>? switchRoute,
  }) => Material(
    color: CoveWindowsFluentTokens.contentSurface(Theme.of(context).brightness),
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 9),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              spacing: 10,
              children: [
                icon,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                ?status,
              ],
            ),
            Row(
              children: [
                for (final value in stats)
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Builder(
                    builder: (anchor) => CoveDesktopPill(
                      onPressed: switchRoute == null
                          ? open
                          : () => switchRoute(anchor),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(route, overflow: TextOverflow.ellipsis),
                          ),
                          Icon(
                            switchRoute == null
                                ? Icons.chevron_right
                                : Icons.expand_more,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Builder(
                  builder: (anchor) => CinemaButton(
                    Icons.settings_outlined,
                    '管理 $title',
                    () => manage(anchor),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
