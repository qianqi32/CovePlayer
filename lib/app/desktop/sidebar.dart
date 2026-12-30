part of '../cove_navigation.dart';

extension _Sidebar on _CoveWindowsNavigationViewState {
  Widget _sidebar(BuildContext context) {
    Widget tile(
      IconData icon,
      String title,
      bool selected,
      VoidCallback action,
    ) => ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      selected: selected,
      selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
      selectedColor: Theme.of(context).colorScheme.onPrimaryContainer,
      leading: Icon(icon),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: action,
    );
    return Positioned(
      left: 0,
      top: 0,
      bottom: 0,
      width: 220,
      child: Material(
        key: const ValueKey('windows-cinema-sidebar'),
        color: CoveWindowsFluentTokens.paneBackground(
          Theme.of(context).brightness,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    for (
                      int i = 0;
                      i < math.min(3, widget.destinations.length);
                      i++
                    )
                      _dock(i, rail: true),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(10, 22, 0, 8),
                      child: Text('当前服分区'),
                    ),
                    for (final s in widget.serverSectionDestinations.where(
                      (s) => s.id.startsWith('library-'),
                    ))
                      tile(s.icon, s.label, s.selected, s.onSelected),
                    Row(
                      children: [
                        const Expanded(child: Text('  服务器')),
                        IconButton(
                          onPressed: _addResource,
                          icon: const Icon(Icons.add, size: 18),
                        ),
                      ],
                    ),
                    for (final server in widget.servers)
                      _CinemaSidebarServerTile(
                        server: server,
                        compact: false,
                        active: server.selected,
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  const Expanded(
                    child: Text('CovePlayer\n${CoveAppVersion.releaseVersion}'),
                  ),
                  _theme,
                  if (widget.destinations.length >= 4) _dock(3),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
