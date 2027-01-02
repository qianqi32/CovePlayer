part of 'home_page.dart';

class _WatchingTab extends StatelessWidget {
  const _WatchingTab({required this.sessionController, required this.onAdd});

  final SessionController sessionController;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final server =
        sessionController.activeServer ?? sessionController.servers.firstOrNull;
    if (server != null) {
      return WatchingPage(server: server);
    }
    return CovePageScaffold(
      title: context.l10n.text('观看'),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.l10n.text('添加媒体来源后，这里会显示继续观看和历史记录'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              CoveButton(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                child: Text(context.l10n.text('添加媒体来源')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _LibraryMenuAction {
  search,
  sortDefault,
  sortLastOpened,
  grid,
  list,
  showUserName,
  showLastOpened,
  showPrivate,
  showStatistics,
  batchImport,
}

enum _MediaSourceType {
  emby,
  jellyfin,
  plex,
  fnos,
  localMedia,
  remoteMedia,
  batch,
  migration,
}

enum _WindowsMediaWorkspace { local, remote, scraped, widgets }

class _MediaSourceOption extends StatelessWidget {
  const _MediaSourceOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.description,
    this.autofocus = false,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final String? description;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CoveInteractiveSurface(
      onTap: onTap,
      autofocus: autofocus,
      semanticLabel: label,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: SizedBox.square(dimension: 42, child: Center(child: icon)),
        title: Text(
          label,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: description == null
            ? null
            : Text(
                description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
      ),
    );
  }
}

class _ServerFolderBar extends StatelessWidget {
  const _ServerFolderBar({
    required this.folders,
    required this.selectedFolder,
    required this.onSelected,
  });

  final List<String> folders;
  final String? selectedFolder;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          CoveSelectionChip(
            label: context.l10n.text('全部服务器'),
            selected: selectedFolder == null,
            onPressed: () => onSelected(null),
          ),
          for (final folder in folders) ...[
            const SizedBox(width: 8),
            CoveSelectionChip(
              label: folder,
              selected: selectedFolder == folder,
              onPressed: () => onSelected(folder),
            ),
          ],
        ],
      ),
    ),
  );
}

class _ServerFolderBarDelegate extends SliverPersistentHeaderDelegate {
  const _ServerFolderBarDelegate({
    required this.folders,
    required this.selectedFolder,
    required this.onSelected,
  });

  final List<String> folders;
  final String? selectedFolder;
  final ValueChanged<String?> onSelected;

  @override
  double get minExtent => 56;

  @override
  double get maxExtent => 56;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: _ServerFolderBar(
      folders: folders,
      selectedFolder: selectedFolder,
      onSelected: onSelected,
    ),
  );

  @override
  bool shouldRebuild(covariant _ServerFolderBarDelegate oldDelegate) =>
      folders != oldDelegate.folders ||
      selectedFolder != oldDelegate.selectedFolder;
}

/// Keeps the library actions identical across compact and wide layouts.
class _LibraryOptionsButton extends StatelessWidget {
  const _LibraryOptionsButton({
    required this.preferences,
    required this.onAction,
    required this.onShowOptions,
  });

  final AppPreferences preferences;
  final Future<void> Function(_LibraryMenuAction action) onAction;
  final Future<void> Function() onShowOptions;

  @override
  Widget build(BuildContext context) {
    final tooltip = context.l10n.text('更多选项');
    if (MediaQuery.sizeOf(context).width < 720 &&
        CoveDesignSystemScope.of(context) != CoveInterfaceStyle.material3) {
      return IconButton(
        tooltip: tooltip,
        onPressed: onShowOptions,
        icon: const Icon(Icons.more_horiz_rounded),
      );
    }
    final actions = [
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.search),
        icon: Icons.search_rounded,
        label: _libraryMenuActionLabel(context, _LibraryMenuAction.search),
      ),
      CoveMenuAction(
        onPressed: () => onAction(
          preferences.serverListSort == ServerListSort.defaultOrder
              ? _LibraryMenuAction.sortLastOpened
              : _LibraryMenuAction.sortDefault,
        ),
        icon: Icons.sort_rounded,
        label: preferences.serverListSort == ServerListSort.defaultOrder
            ? context.l10n.text('排序：默认')
            : context.l10n.text('排序：上次观看日期'),
      ),
      CoveMenuAction(
        onPressed: () => onAction(
          preferences.serverListLayout == ServerListLayout.grid
              ? _LibraryMenuAction.list
              : _LibraryMenuAction.grid,
        ),
        icon: preferences.serverListLayout == ServerListLayout.grid
            ? Icons.view_list_rounded
            : Icons.grid_view_rounded,
        label: preferences.serverListLayout == ServerListLayout.grid
            ? context.l10n.text('切换为列表')
            : context.l10n.text('切换为网格'),
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showUserName),
        icon: preferences.showServerUserNames
            ? Icons.person_outline_rounded
            : Icons.person_off_outlined,
        label: context.l10n.text(
          preferences.showServerUserNames ? '隐藏用户名' : '显示用户名',
        ),
        selected: preferences.showServerUserNames,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showLastOpened),
        icon: preferences.showServerLastOpened
            ? Icons.schedule_rounded
            : Icons.schedule_outlined,
        label: context.l10n.text(
          preferences.showServerLastOpened ? '隐藏上次观看日期' : '显示上次观看日期',
        ),
        selected: preferences.showServerLastOpened,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showPrivate),
        icon: preferences.showPrivateServers
            ? Icons.lock_outline_rounded
            : Icons.lock_open_rounded,
        label: context.l10n.text(
          preferences.showPrivateServers ? '隐藏私密服务器' : '显示私密服务器',
        ),
        selected: preferences.showPrivateServers,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.showStatistics),
        icon: Icons.bar_chart_rounded,
        label: context.l10n.text(
          preferences.showServerStatistics ? '隐藏媒体库统计' : '显示媒体库统计',
        ),
        selected: preferences.showServerStatistics,
      ),
      CoveMenuAction(
        onPressed: () => onAction(_LibraryMenuAction.batchImport),
        icon: Icons.playlist_add_rounded,
        label: _libraryMenuActionLabel(context, _LibraryMenuAction.batchImport),
      ),
    ];
    return CoveMenuButton(
      actions: actions,
      minimumWidth: 236,
      builder: (context, onPressed, isOpen) => CoveIconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: const Icon(Icons.more_vert_rounded),
      ),
    );
  }
}

class _LibraryOptionsSheet extends StatelessWidget {
  const _LibraryOptionsSheet({
    required this.preferences,
    required this.onAction,
    this.scrollController,
  });

  final AppPreferences preferences;
  final Future<void> Function(_LibraryMenuAction action) onAction;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) => CoveModalSheetContent(
      title: context.l10n.text('更多选项'),
      subtitle: context.l10n.text('浏览、显示与服务器管理'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      scrollController: scrollController,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CoveSettingsSection(
            title: context.l10n.text('浏览'),
            children: [
              CoveSettingsTile(
                icon: Icons.search_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.search,
                ),
                onTap: () => _closeAndRun(context, _LibraryMenuAction.search),
              ),
              CoveSettingsTile(
                icon: Icons.sort_rounded,
                title: context.l10n.text('排序方式'),
                subtitle: _libraryMenuActionLabel(
                  context,
                  preferences.serverListSort == ServerListSort.defaultOrder
                      ? _LibraryMenuAction.sortDefault
                      : _LibraryMenuAction.sortLastOpened,
                ),
                onTap: () => _chooseSort(context),
              ),
            ],
          ),
          CoveSettingsSection(
            title: context.l10n.text('显示'),
            children: [
              CoveSettingsTile(
                icon: Icons.dashboard_customize_rounded,
                title: context.l10n.text('布局'),
                subtitle: _libraryMenuActionLabel(
                  context,
                  preferences.serverListLayout == ServerListLayout.grid
                      ? _LibraryMenuAction.grid
                      : _LibraryMenuAction.list,
                ),
                onTap: () => _chooseLayout(context),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.person_outline_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showUserName,
                ),
                value: preferences.showServerUserNames,
                onChanged: (_) => onAction(_LibraryMenuAction.showUserName),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.schedule_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showLastOpened,
                ),
                value: preferences.showServerLastOpened,
                onChanged: (_) => onAction(_LibraryMenuAction.showLastOpened),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.visibility_off_outlined,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showPrivate,
                ),
                value: preferences.showPrivateServers,
                onChanged: (_) => onAction(_LibraryMenuAction.showPrivate),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.bar_chart_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.showStatistics,
                ),
                value: preferences.showServerStatistics,
                onChanged: (_) => onAction(_LibraryMenuAction.showStatistics),
              ),
            ],
          ),
          CoveSettingsSection(
            title: context.l10n.text('管理'),
            children: [
              CoveSettingsTile(
                icon: Icons.playlist_add_rounded,
                title: _libraryMenuActionLabel(
                  context,
                  _LibraryMenuAction.batchImport,
                ),
                onTap: () =>
                    _closeAndRun(context, _LibraryMenuAction.batchImport),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _closeAndRun(
    BuildContext context,
    _LibraryMenuAction action,
  ) async {
    Navigator.of(context).pop();
    await onAction(action);
  }

  Future<void> _chooseSort(BuildContext context) async {
    final selected = await showCoveChoiceSheet<ServerListSort>(
      context,
      title: context.l10n.text('排序方式'),
      value: preferences.serverListSort,
      choices: {
        ServerListSort.defaultOrder: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.sortDefault,
        ),
        ServerListSort.lastOpened: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.sortLastOpened,
        ),
      },
    );
    if (selected == null || selected == preferences.serverListSort) return;
    await onAction(
      selected == ServerListSort.defaultOrder
          ? _LibraryMenuAction.sortDefault
          : _LibraryMenuAction.sortLastOpened,
    );
  }

  Future<void> _chooseLayout(BuildContext context) async {
    final selected = await showCoveChoiceSheet<ServerListLayout>(
      context,
      title: context.l10n.text('布局'),
      value: preferences.serverListLayout,
      choices: {
        ServerListLayout.grid: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.grid,
        ),
        ServerListLayout.list: _libraryMenuActionLabel(
          context,
          _LibraryMenuAction.list,
        ),
      },
    );
    if (selected == null || selected == preferences.serverListLayout) return;
    await onAction(
      selected == ServerListLayout.grid
          ? _LibraryMenuAction.grid
          : _LibraryMenuAction.list,
    );
  }
}

String _libraryMenuActionLabel(
  BuildContext context,
  _LibraryMenuAction action,
) => context.l10n.text(switch (action) {
  _LibraryMenuAction.search => '搜索服务器',
  _LibraryMenuAction.sortDefault => '默认排序',
  _LibraryMenuAction.sortLastOpened => '按上次观看日期排序',
  _LibraryMenuAction.grid => '网格布局',
  _LibraryMenuAction.list => '列表布局',
  _LibraryMenuAction.showUserName => '显示用户名',
  _LibraryMenuAction.showLastOpened => '显示上次观看日期',
  _LibraryMenuAction.showPrivate => '显示私密服务器',
  _LibraryMenuAction.showStatistics => '显示媒体库统计',
  _LibraryMenuAction.batchImport => '批量添加服务器',
});

class _WindowsNavigatorBackObserver extends NavigatorObserver {
  _WindowsNavigatorBackObserver(this.canPopNotifier, this.onLibraryChanged);

  final ValueNotifier<bool> canPopNotifier;
  final ValueChanged<String?> onLibraryChanged;
  final _libraries = <Route<dynamic>, String>{};

  void _sync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator == null) return;
      onLibraryChanged(_libraries.values.lastOrNull);
      final latest = navigator?.canPop() ?? false;
      if (canPopNotifier.value != latest) {
        canPopNotifier.value = latest;
      }
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final args = route.settings.arguments;
    if (args is ServerLibraryArguments) _libraries[route] = args.library.id;
    _sync();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _libraries.remove(route);
    _sync();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      didPop(route, previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _libraries.remove(oldRoute);
    if (newRoute != null) didPush(newRoute, null);
    _sync();
  }
}
