part of 'cupertino_resources_page.dart';

extension _ResourceFilters on _CupertinoResourcesPageState {
  Widget _folderBreadcrumbHeader(BuildContext context) => Row(
    children: [
      CupertinoButton(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(999),
        onPressed: () => _refreshView(() => _selectedFolderKey = null),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              CupertinoIcons.chevron_back,
              size: 16,
              color: CoveCupertinoColors.primaryText(context),
            ),
            const SizedBox(width: 4),
            Text(
              context.l10n.text('资源库'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: CoveCupertinoColors.primaryText(context),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          _folderDisplayName(_selectedFolderKey!),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.pageTitle.of(context, emphasized: true),
        ),
      ),
    ],
  );

  List<Server> get _visibleServers {
    final query = _searchQuery;
    final folderKey = _activeFolderKey;
    final servers = [
      for (final server in widget.session.servers)
        if ((widget.preferences.showPrivateServers || !server.isPrivate) &&
            (folderKey == null ||
                (folderKey != _CupertinoResourcesPageState._filesFolder &&
                    _folderKeyFor(server) == folderKey)) &&
            (query.isEmpty || _serverMatches(server, query)))
          server,
    ];
    final order = _dragServerOrder;
    if (order == null) return servers;
    final positions = {
      for (var index = 0; index < order.length; index++) order[index]: index,
    };
    servers.sort(
      (left, right) => (positions[left.id] ?? positions.length).compareTo(
        positions[right.id] ?? positions.length,
      ),
    );
    return servers;
  }

  String _folderKeyFor(Server server) {
    final folder = widget.preferences.serverFolder(server.id)?.trim() ?? '';
    return folder.isEmpty
        ? _CupertinoResourcesPageState._unclassifiedFolder
        : folder;
  }

  String? get _activeFolderKey {
    if (_layout == _ResourceLayout.folder) return _selectedFolderKey;
    final key = _quickFolderKey;
    if (widget.preferences.hideResourceFolderFilter || key == null) return null;
    if (key == _CupertinoResourcesPageState._filesFolder) {
      return _localMediaRoot != null || _remoteMediaConnections.isNotEmpty
          ? key
          : null;
    }
    return widget.session.servers.any(
          (server) =>
              (widget.preferences.showPrivateServers || !server.isPrivate) &&
              _folderKeyFor(server) == key,
        )
        ? key
        : null;
  }

  Widget _resourceFilters(BuildContext context) {
    final folders = _folderEntries(applySearch: false);
    final total = folders.fold<int>(
      0,
      (count, entry) => count + entry.totalCount,
    );
    final selectedKey = _activeFolderKey;
    return SizedBox(
      height: 34,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            _resourceFilterChip(
              context,
              label: context.l10n.text('全部'),
              count: total,
              selected: selectedKey == null,
              onPressed: () => _refreshView(() => _quickFolderKey = null),
            ),
            for (final folder in folders) ...[
              const SizedBox(width: 8),
              _resourceFilterChip(
                context,
                label: folder.title,
                count: folder.totalCount,
                selected: selectedKey == folder.key,
                onPressed: () =>
                    _refreshView(() => _quickFolderKey = folder.key),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _resourceFilterChip(
    BuildContext context, {
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onPressed,
  }) {
    final scheme = material.Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label $count',
      child: CupertinoButton(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        color: selected
            ? scheme.primaryContainer
            : CupertinoColors.tertiarySystemFill.resolveFrom(context),
        borderRadius: BorderRadius.circular(999),
        onPressed: onPressed,
        child: Text(
          '$label $count',
          style: TextStyle(
            fontSize: 12.5,
            color: selected
                ? scheme.onPrimaryContainer
                : CupertinoColors.secondaryLabel.resolveFrom(context),
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  String get _searchQuery => _searchController.text.trim().toLowerCase();

  bool _serverMatches(Server server, String query) =>
      server.displayName.toLowerCase().contains(query) ||
      server.url.toLowerCase().contains(query) ||
      server.userName.toLowerCase().contains(query) ||
      server.note.toLowerCase().contains(query) ||
      server.routeName.toLowerCase().contains(query);

  bool get _localSourceVisible =>
      _localMediaRoot != null &&
      ((_layout != _ResourceLayout.folder && _activeFolderKey == null) ||
          _activeFolderKey == _CupertinoResourcesPageState._filesFolder) &&
      (_searchQuery.isEmpty ||
          '本地文件 ${_localSourceLabel()}'.toLowerCase().contains(_searchQuery));

  List<RemoteMediaConnection> get _visibleRemoteConnections {
    final folderKey = _activeFolderKey;
    if (folderKey != _CupertinoResourcesPageState._filesFolder &&
        (_layout == _ResourceLayout.folder || folderKey != null)) {
      return const [];
    }
    final query = _searchQuery;
    if (query.isEmpty) return _remoteMediaConnections;
    return [
      for (final conn in _remoteMediaConnections)
        if (conn.name.toLowerCase().contains(query) ||
            conn.endpoint.toLowerCase().contains(query) ||
            _protocolName(conn.protocol).toLowerCase().contains(query))
          conn,
    ];
  }

  bool get _hasSources {
    if (_layout == _ResourceLayout.folder && _selectedFolderKey == null) {
      return _folderEntries().isNotEmpty;
    }
    return _visibleServers.isNotEmpty ||
        _localSourceVisible ||
        _visibleRemoteConnections.isNotEmpty;
  }

  bool get _hasHiddenServers =>
      !widget.preferences.showPrivateServers &&
      widget.session.servers.any((server) => server.isPrivate);

  Widget _loading(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 88),
    child: Column(
      children: [
        const CupertinoActivityIndicator(radius: 13),
        const SizedBox(height: 14),
        Text('正在读取媒体来源', style: CoveCupertinoTypography.status(context)),
      ],
    ),
  );

  Widget _empty(BuildContext context) {
    final searching = _searchQuery.isNotEmpty;
    final hasActiveFilter = _activeFolderKey != null;
    final hasHiddenServers =
        !searching && !hasActiveFilter && _hasHiddenServers;
    final title = hasHiddenServers
        ? '私密服务器已隐藏'
        : searching
        ? '未找到匹配资源'
        : hasActiveFilter
        ? '没有匹配的来源'
        : '资源库为空';
    final message = hasHiddenServers
        ? '进入隐藏空间即可查看'
        : searching
        ? '换个名称、地址或备注试试'
        : hasActiveFilter
        ? '更改筛选条件，或显示全部来源'
        : '轻点右上角的「＋」添加媒体来源';
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(
        children: [
          Icon(
            hasHiddenServers
                ? CupertinoIcons.lock
                : searching
                ? CupertinoIcons.search
                : hasActiveFilter
                ? CupertinoIcons.line_horizontal_3_decrease
                : CupertinoIcons.rectangle_stack,
            size: 46,
            color: CupertinoColors.tertiaryLabel.resolveFrom(context),
          ),
          const SizedBox(height: 18),
          Text(
            context.l10n.text(title),
            style: CoveCupertinoLayout.usesAndroidStyle(context)
                ? CoveCupertinoTypography.navigationTitle(context)
                : CoveTextStyle.title3.of(context, emphasized: true),
          ),
          const SizedBox(height: 8),
          Text(
            context.l10n.text(message),
            textAlign: TextAlign.center,
            style: CoveCupertinoTypography.status(context),
          ),
          if (hasHiddenServers || searching || hasActiveFilter) ...[
            const SizedBox(height: 22),
            CoveButton(
              tone: CoveButtonTone.filled,
              onPressed: hasHiddenServers
                  ? () => unawaited(
                      widget.preferences.setShowPrivateServers(true),
                    )
                  : searching
                  ? () {
                      _searchController.clear();
                      _refreshView(() {});
                    }
                  : () => _refreshView(() {
                      _selectedFolderKey = null;
                      _quickFolderKey = null;
                    }),
              child: Text(
                hasHiddenServers
                    ? context.l10n.text('打开隐藏空间')
                    : searching
                    ? context.l10n.text('清除搜索')
                    : context.l10n.text('显示全部'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<_ResourceFolderEntry> _folderEntries({bool applySearch = true}) {
    final grouped = <String, List<Server>>{};
    final query = applySearch ? _searchQuery : '';
    for (final server in widget.session.servers) {
      if (!widget.preferences.showPrivateServers && server.isPrivate) continue;
      if (query.isNotEmpty && !_serverMatches(server, query)) continue;
      final key = _folderKeyFor(server);
      grouped.putIfAbsent(key, () => []).add(server);
    }
    final keys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == _CupertinoResourcesPageState._unclassifiedFolder) return 1;
        if (b == _CupertinoResourcesPageState._unclassifiedFolder) return -1;
        return a.compareTo(b);
      });
    final entries = [
      for (final key in keys)
        _ResourceFolderEntry(
          key: key,
          title: _folderDisplayName(key),
          servers: grouped[key]!,
          fileCount: 0,
        ),
    ];
    final fileCount =
        (_localMediaRoot != null ? 1 : 0) + _remoteMediaConnections.length;
    if (fileCount > 0 && (query.isEmpty || '文件与网盘'.contains(query))) {
      entries.add(
        _ResourceFolderEntry(
          key: _CupertinoResourcesPageState._filesFolder,
          title: context.l10n.text('文件与网盘'),
          servers: const [],
          fileCount: fileCount,
        ),
      );
    }
    return entries;
  }

  String _folderDisplayName(String key) => switch (key) {
    _CupertinoResourcesPageState._unclassifiedFolder => context.l10n.text(
      '未分类',
    ),
    _CupertinoResourcesPageState._filesFolder => context.l10n.text('文件与网盘'),
    _ => key,
  };

  Widget _resourcesSliver() => SliverLayoutBuilder(
    builder: (context, constraints) =>
        _buildResourcesSliver(context, constraints.crossAxisExtent),
  );

  Widget _buildResourcesSliver(BuildContext context, double width) {
    final scale = _resourceTextScale(context);
    final pad = CoveCupertinoLayout.isAndroidPad(context);
    final crossSpacing = pad ? 16.0 : _resourceServerGridCrossSpacing;
    final mainSpacing = pad ? 16.0 : _resourceServerGridMainSpacing;
    final minCardWidth = 150 * scale;
    final maxReadableColumns = math.max(
      1,
      ((width + crossSpacing) / (minCardWidth + crossSpacing)).floor(),
    );
    final preferredColumns = math.max(
      width >= minCardWidth * 2 + crossSpacing ? 2 : 1,
      ((width + crossSpacing) / (200 * scale + crossSpacing)).floor(),
    );
    final columns = pad
        ? math.min(
            maxReadableColumns,
            ((width + crossSpacing) / 284).round().clamp(2, 4),
          )
        : math.min(preferredColumns, maxReadableColumns).clamp(1, 8);

    if (_layout == _ResourceLayout.folder && _selectedFolderKey == null) {
      final folders = _folderEntries();
      return SliverGrid.builder(
        itemCount: folders.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: mainSpacing,
          crossAxisSpacing: crossSpacing,
          mainAxisExtent: 122.0 * scale,
        ),
        itemBuilder: (context, index) => _FolderGroupCard(
          entry: folders[index],
          session: widget.session,
          onTap: () =>
              _refreshView(() => _selectedFolderKey = folders[index].key),
        ),
      );
    }

    final listMode = _layout == _ResourceLayout.list;
    final servers = _visibleServers;
    final remoteConnections = _visibleRemoteConnections;
    final hasLocal = _localSourceVisible;
    final fileCount = remoteConnections.length + (hasLocal ? 1 : 0);
    final gridHeight = 106.0 * scale;
    final gridStep = gridHeight + mainSpacing;
    final positions = <Offset>[];
    var listTop = 0.0;
    for (var index = 0; index < servers.length; index++) {
      positions.add(
        !listMode
            ? Offset(
                index % columns * ((width + crossSpacing) / columns),
                index ~/ columns * gridStep,
              )
            : Offset(0, listTop),
      );
      listTop += _resourceServerListHeight(context, servers[index]) + 12;
    }

    int? serverIndex(Key key) {
      final index = servers.indexWhere(
        (server) => key == ValueKey('resource-reorder-${server.id}'),
      );
      return index < 0 ? null : index;
    }

    Widget serverItem(BuildContext context, int index) {
      final grid = !listMode;
      final server = servers[index];
      return _CupertinoReorderableServerCard(
        key: ValueKey('resource-reorder-${server.id}'),
        server: server,
        grid: grid,
        gridHeight: gridHeight,
        position: positions[index],
        onDragStarted: () => _beginServerDrag(server.id),
        onMove: _previewServerReorder,
        onDrop: _commitServerDrag,
        onDragCanceled: _cancelServerDrag,
        onMore: (anchor) => _showServerMenu(server, anchor),
        child: _serverCard(server, grid),
      );
    }

    Widget fileItem(BuildContext context, int fileIndex) {
      if (fileIndex < remoteConnections.length) {
        final connection = remoteConnections[fileIndex];
        return prism.ContextMenuRegion(
          menuBuilder: (context) => covePopupItems(
            context,
            _remoteMenuItems(),
            (action) => _handleRemoteAction(connection, action),
          ),
          child: _CupertinoFileSourceCard(
            grid: !listMode,
            icon: _protocolIcon(connection.protocol),
            tint: _protocolTint(connection.protocol),
            title: widget.preferences.playerUiPreferences.serverPrivacyMode
                ? '远程文件'
                : connection.name,
            detail: widget.preferences.playerUiPreferences.serverPrivacyMode
                ? _protocolName(connection.protocol)
                : '${_protocolName(connection.protocol)} · ${_remoteSubtitle(connection)}',
            onOpen: () => _openRemoteConnection(connection),
            onMore: (anchor) => _showRemoteConnectionMenu(connection, anchor),
          ),
        );
      }
      return _CupertinoFileSourceCard(
        grid: !listMode,
        icon: CupertinoIcons.folder_fill,
        tint: material.Theme.of(context).colorScheme.primary,
        title: '本地文件',
        detail: _localSourceLabel(),
        onOpen: _openLocal,
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        if (servers.isNotEmpty && listMode)
          SliverList.builder(
            itemCount: servers.length * 2 - 1,
            findChildIndexCallback: (key) {
              final index = serverIndex(key);
              return index == null ? null : index * 2;
            },
            itemBuilder: (context, index) => index.isOdd
                ? const SizedBox(height: 12)
                : serverItem(context, index ~/ 2),
          )
        else if (!listMode)
          SliverGrid.builder(
            itemCount: servers.length + fileCount,
            findChildIndexCallback: serverIndex,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: mainSpacing,
              crossAxisSpacing: crossSpacing,
              mainAxisExtent: gridHeight,
            ),
            itemBuilder: (context, index) => index < servers.length
                ? serverItem(context, index)
                : fileItem(context, index - servers.length),
          ),
        if (listMode && fileCount > 0 && servers.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
              child: Text(
                context.l10n.text(remoteConnections.isEmpty ? '文件' : '文件与网盘'),
                style: CupertinoTheme.of(context).textTheme.textStyle
                    .copyWith(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        if (listMode && fileCount > 0)
          SliverList.separated(
            itemCount: fileCount,
            itemBuilder: fileItem,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
          ),
      ],
    );
  }

  String _localSourceLabel() {
    final root = _localMediaRoot;
    if (root == null) return '选择设备文件夹';
    if (root.startsWith('content://')) return '已连接设备文件夹';
    final normalized = root.replaceAll(RegExp(r'[\\/]+$'), '');
    final separator = normalized.lastIndexOf(RegExp(r'[\\/]'));
    return separator < 0 ? normalized : normalized.substring(separator + 1);
  }

  String _protocolName(RemoteMediaProtocol protocol) => switch (protocol) {
    RemoteMediaProtocol.webDav => 'WebDAV',
    RemoteMediaProtocol.smb => 'SMB',
    _ => throw UnsupportedError(protocol.name),
  };

  IconData _protocolIcon(RemoteMediaProtocol protocol) => switch (protocol) {
    RemoteMediaProtocol.webDav => CupertinoIcons.globe,
    RemoteMediaProtocol.smb => CupertinoIcons.desktopcomputer,
    _ => throw UnsupportedError(protocol.name),
  };

  Color _protocolTint(RemoteMediaProtocol protocol) => switch (protocol) {
    RemoteMediaProtocol.webDav => CupertinoColors.systemGreen,
    RemoteMediaProtocol.smb => CupertinoColors.systemPink,
    _ => throw UnsupportedError(protocol.name),
  };

  String _remoteSubtitle(RemoteMediaConnection connection) =>
      switch (connection.protocol) {
        RemoteMediaProtocol.webDav => connection.endpoint,
        RemoteMediaProtocol.smb =>
          '${connection.endpoint}${connection.normalizedSmbRoot}',
        _ => throw UnsupportedError(connection.protocol.name),
      };

  Widget _serverCard(Server server, bool grid) => _CupertinoResourceCard(
    maskedLabel: widget.preferences.playerUiPreferences.serverPrivacyMode
        ? '服务器 ${widget.session.servers.indexWhere((s) => s.id == server.id) + 1}'
        : null,
    server: server,
    selected: widget.session.activeServer?.id == server.id,
    grid: grid,
    summary: _serverSummaries.putIfAbsent(
      server.id,
      () => _ResourceServerSummary(server),
    ),
    reachability: widget.session.serverReachability(server),
    loginExpired: widget.session.loginExpired(server),
    refreshing: _refreshing,
    showStatistics: widget.preferences.showServerStatistics,
    showLastOpened: widget.preferences.showServerLastOpened,
    showUserName: widget.preferences.showServerUserNames,
    onOpen: () => widget.onOpen(server),
    onMore: (anchor) => _showServerMenu(server, anchor),
  );
}
