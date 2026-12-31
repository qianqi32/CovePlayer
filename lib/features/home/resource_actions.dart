part of 'cupertino_resources_page.dart';

extension _ResourceActions on _CupertinoResourcesPageState {
  Future<void> _showMenu(BuildContext anchorContext) async {
    final selected = await showCoveCupertinoAnchoredMenu<_ResourceMenuAction>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭资源选项'),
      items: [
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.grid,
          icon: CupertinoIcons.square_grid_2x2,
          label: context.l10n.text('网格视图'),
          selected: _layout == _ResourceLayout.grid,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.list,
          icon: CupertinoIcons.list_bullet,
          label: context.l10n.text('列表视图'),
          selected: _layout == _ResourceLayout.list,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.folder,
          icon: CupertinoIcons.folder,
          label: context.l10n.text('标签夹视图'),
          selected: _layout == _ResourceLayout.folder,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.search,
          icon: CupertinoIcons.search,
          label: context.l10n.text('显示资源搜索'),
          selected: _searchVisible,
          separatorBefore: true,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.hideFolderFilter,
          icon: CupertinoIcons.eye_slash,
          label: context.l10n.text('隐藏标签夹筛选'),
          selected: widget.preferences.hideResourceFolderFilter,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.privacy,
          icon: CupertinoIcons.eye_slash_fill,
          label: '隐私展示模式',
          selected: widget.preferences.playerUiPreferences.serverPrivacyMode,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.statistics,
          icon: CupertinoIcons.chart_bar,
          label: context.l10n.text('显示媒体统计'),
          selected: widget.preferences.showServerStatistics,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.lastOpened,
          icon: CupertinoIcons.clock,
          label: context.l10n.text('显示访问时间'),
          selected: widget.preferences.showServerLastOpened,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.hiddenSpace,
          icon: CupertinoIcons.lock,
          label: context.l10n.text('隐藏空间'),
          selected:
              !widget.session.spaceLocked &&
              widget.preferences.showPrivateServers,
          separatorBefore: true,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.lockSettings,
          icon: CupertinoIcons.lock_shield,
          label: '隐藏空间锁定',
          selected: widget.session.lockEnabled,
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceMenuAction.batchImport,
          icon: CupertinoIcons.qrcode_viewfinder,
          label: context.l10n.text('批量添加服务器'),
        ),
      ],
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ResourceMenuAction.grid:
        _refreshView(() {
          _layout = _ResourceLayout.grid;
          _selectedFolderKey = null;
        });
        await widget.preferences.setServerListLayout(ServerListLayout.grid);
      case _ResourceMenuAction.list:
        _refreshView(() {
          _layout = _ResourceLayout.list;
          _selectedFolderKey = null;
        });
        await widget.preferences.setServerListLayout(ServerListLayout.list);
      case _ResourceMenuAction.folder:
        _refreshView(() {
          _layout = _ResourceLayout.folder;
          _selectedFolderKey = null;
          _quickFolderKey = null;
        });
      case _ResourceMenuAction.search:
        await _toggleResourceSearch();
      case _ResourceMenuAction.hideFolderFilter:
        final hidden = !widget.preferences.hideResourceFolderFilter;
        if (hidden) _refreshView(() => _quickFolderKey = null);
        await widget.preferences.setHideResourceFolderFilter(hidden);
      case _ResourceMenuAction.privacy:
        final ui = widget.preferences.playerUiPreferences;
        await widget.preferences.setPlayerUiPreferences(
          ui.copyWith(serverPrivacyMode: !ui.serverPrivacyMode),
        );
      case _ResourceMenuAction.statistics:
        await widget.preferences.setShowServerStatistics(
          !widget.preferences.showServerStatistics,
        );
      case _ResourceMenuAction.lastOpened:
        await widget.preferences.setShowServerLastOpened(
          !widget.preferences.showServerLastOpened,
        );
      case _ResourceMenuAction.hiddenSpace:
        if (widget.session.spaceLocked) {
          if (await PrivateSpaceControls(context, widget.session).verify()) {
            await widget.preferences.setShowPrivateServers(true);
          }
        } else if (widget.session.lockEnabled) {
          widget.session.lockSpace();
        } else {
          await widget.preferences.setShowPrivateServers(
            !widget.preferences.showPrivateServers,
          );
        }
      case _ResourceMenuAction.lockSettings:
        await PrivateSpaceControls(context, widget.session).configure();
      case _ResourceMenuAction.batchImport:
        await widget.onBatchImport();
    }
  }

  Future<void> _toggleResourceSearch() async {
    final visible = !_searchVisible;
    _refreshView(() {
      if (CoveCupertinoLayout.isAndroidPad(context)) {
        _padSearchVisible = visible;
      } else {
        _phoneSearchVisible = visible;
      }
      if (!visible) _searchController.clear();
    });
    if (!CoveCupertinoLayout.isAndroidPad(context)) {
      await widget.preferences.setShowResourceSearch(visible);
    }
  }

  List<CoveCupertinoAnchoredMenuItem<_RemoteCardAction>> _remoteMenuItems() => [
    CoveCupertinoAnchoredMenuItem(
      value: _RemoteCardAction.open,
      icon: CupertinoIcons.folder_open,
      label: context.l10n.text('打开'),
    ),
    CoveCupertinoAnchoredMenuItem(
      value: _RemoteCardAction.edit,
      icon: CupertinoIcons.pencil,
      label: context.l10n.text('编辑'),
    ),
    CoveCupertinoAnchoredMenuItem(
      value: _RemoteCardAction.delete,
      icon: CupertinoIcons.trash,
      label: context.l10n.text('删除'),
      destructive: true,
      separatorBefore: true,
    ),
  ];

  Future<void> _showRemoteConnectionMenu(
    RemoteMediaConnection connection,
    Rect anchor,
  ) async {
    final selected = await showCoveCupertinoAnchoredMenu<_RemoteCardAction>(
      context,
      anchorRect: anchor,
      barrierLabel: context.l10n.text('关闭远程连接选项'),
      items: _remoteMenuItems(),
    );
    if (!mounted || selected == null) return;
    await _handleRemoteAction(connection, selected);
  }

  Future<void> _handleRemoteAction(
    RemoteMediaConnection connection,
    _RemoteCardAction selected,
  ) async {
    switch (selected) {
      case _RemoteCardAction.open:
        await _openRemoteConnection(connection);
      case _RemoteCardAction.edit:
        await _editRemoteConnection(connection: connection);
      case _RemoteCardAction.delete:
        await _removeRemoteConnection(connection);
    }
  }

  Future<void> _showServerMenu(Server server, Rect anchor) async {
    final selected = await showCoveCupertinoAnchoredMenu<_ServerMenuAction>(
      context,
      anchorRect: anchor,
      barrierLabel: context.l10n.text('关闭服务器选项'),
      items: [
        if (widget.session.loginExpired(server))
          CoveCupertinoAnchoredMenuItem(
            value: _ServerMenuAction.reauthenticate,
            icon: CupertinoIcons.arrow_clockwise,
            label: context.l10n.text('重新登录'),
          ),
        CoveCupertinoAnchoredMenuItem(
          value: _ServerMenuAction.edit,
          icon: CupertinoIcons.pencil,
          label: context.l10n.text('编辑'),
        ),
        if (server.kind.hasRoutes)
          CoveCupertinoAnchoredMenuItem(
            value: _ServerMenuAction.routes,
            icon: CupertinoIcons.arrow_2_squarepath,
            label: context.l10n.text('切换线路'),
          ),
        CoveCupertinoAnchoredMenuItem(
          value: _ServerMenuAction.icon,
          icon: CupertinoIcons.photo,
          label: context.l10n.text('更换图标'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ServerMenuAction.statistics,
          separatorBefore: true,
          icon: CupertinoIcons.chart_bar,
          label: context.l10n.text('资源统计'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ServerMenuAction.configuration,
          icon: CupertinoIcons.gear,
          label: context.l10n.text('资源设置'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ServerMenuAction.private,
          icon: server.isPrivate
              ? CupertinoIcons.eye
              : CupertinoIcons.eye_slash,
          label: context.l10n.text(server.isPrivate ? '取消隐藏' : '隐藏资源'),
        ),
        CoveCupertinoAnchoredMenuItem(
          value: _ServerMenuAction.delete,
          icon: CupertinoIcons.trash,
          label: context.l10n.text('删除'),
          destructive: true,
          separatorBefore: true,
        ),
      ],
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ServerMenuAction.reauthenticate:
        await widget.onReauthenticate(server);
      case _ServerMenuAction.edit:
        await widget.onEditServer(server);
      case _ServerMenuAction.routes:
        await widget.onServerRoutes(server);
      case _ServerMenuAction.icon:
        await widget.onChangeServerIcon(server);
      case _ServerMenuAction.statistics:
        await widget.onShowServerStatistics(server);
      case _ServerMenuAction.configuration:
        await _showResourceSettings(server);
      case _ServerMenuAction.private:
        await widget.onPrivate(server, !server.isPrivate);
      case _ServerMenuAction.delete:
        await widget.onDeleteServer(server);
    }
  }

  Future<void> _showResourceSettings(Server server) async {
    _ResourceSettingsAction? editing;
    var draft = '';
    final selected = await showCoveAdaptiveSheet<_ResourceSettingsAction>(
      context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, update) {
          final action = editing;
          void back() => update(() => editing = null);
          void edit(_ResourceSettingsAction next) {
            if (!CoveCupertinoLayout.usesAndroidStyle(context)) {
              Navigator.pop(context, next);
              return;
            }
            draft = next == _ResourceSettingsAction.note
                ? server.note
                : widget.preferences.serverFolder(server.id) ?? '';
            update(() => editing = next);
          }

          final note = action == _ResourceSettingsAction.note;
          return PopScope<_ResourceSettingsAction>(
            canPop: action == null,
            onPopInvokedWithResult: (popped, result) {
              if (!popped && action != null) back();
            },
            child: action == null
                ? _resourceSettingsSheet(context, server, edit)
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: back,
                              child: Icon(
                                CupertinoIcons.chevron_back,
                                color: CoveCupertinoColors.primaryText(context),
                                semanticLabel: context.l10n.text('返回'),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                context.l10n.text(note ? '修改备注' : '设置服务器文件夹'),
                                textAlign: TextAlign.center,
                                style: CoveCupertinoTypography.navigationTitle(
                                  context,
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => Navigator.pop(context, action),
                              child: Text(context.l10n.text('保存')),
                            ),
                          ],
                        ),
                        Text(
                          server.displayName,
                          textAlign: TextAlign.center,
                          style: CoveCupertinoTypography.settingsDescription(
                            context,
                          ),
                        ),
                        const SizedBox(height: 12),
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            shape: CoveShape.md,
                            color: CoveCupertinoColors.groupedSurface(context),
                          ),
                          child: CupertinoTextFormFieldRow(
                            style: CoveCupertinoTypography.settingsTitle(
                              context,
                            ),
                            initialValue: draft,
                            onChanged: (value) => draft = value,
                            maxLength: note ? 24 : 32,
                            autofocus: true,
                            padding: EdgeInsets.zero,
                            placeholder: context.l10n.text(
                              note ? '备注' : '文件夹名称',
                            ),
                            decoration: null,
                          ),
                        ),
                        if (!note) ...[
                          const SizedBox(height: 8),
                          Text(
                            context.l10n.text('留空即可移出文件夹'),
                            style: CoveCupertinoTypography.settingsDescription(
                              context,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          );
        },
      ),
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ResourceSettingsAction.reauthenticate:
        await widget.onReauthenticate(server);
      case _ResourceSettingsAction.password:
        await widget.onChangeServerPassword(server);
      case _ResourceSettingsAction.note:
        if (editing == null) {
          await widget.onNote(server);
        } else {
          await widget.session.updateMetadata(
            server,
            note: draft,
            routeName: server.routeName,
          );
        }
      case _ResourceSettingsAction.folder:
        if (editing == null) {
          await widget.onFolder(server);
        } else {
          await widget.preferences.setServerFolder(server.id, draft);
        }
      case _ResourceSettingsAction.retention:
        final days = await chooseRetentionDays(context, server);
        if (days != null && mounted) {
          await widget.session.setKeepAliveDays(server, days);
        }
      case _ResourceSettingsAction.aggregation:
        await widget.session.setIncludeInAggregation(
          server,
          !server.includeInAggregation,
        );
    }
  }
}
