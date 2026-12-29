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
      selectedTileColor: Colors.black,
      selectedColor: Colors.white,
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
              Row(children: [_toggle, const Spacer(), _search]),
              const SizedBox(height: 18),
              Expanded(
                child: ListView(
                  children: [
                    for (final s in widget.serverSectionDestinations)
                      tile(s.icon, s.label, s.selected, s.onSelected),
                    for (var i = 0; i < widget.destinations.length; i++)
                      if (widget.destinations[i] != widget.footerDestination)
                        tile(
                          widget.destinations[i].icon,
                          widget.destinations[i].label,
                          widget.selectedIndex == i,
                          () => widget.onSelected(i),
                        ),
                    for (final s in widget.mediaSourceDestinations)
                      tile(s.icon, s.label, s.selected, s.onSelected),
                    const SizedBox(height: 20),
                    const Text('  服务器'),
                    tile(Icons.dns_outlined, _source, false, _sources),
                  ],
                ),
              ),
              Row(
                children: [
                  const Expanded(
                    child: Text('CovePlayer\n${CoveAppVersion.releaseVersion}'),
                  ),
                  _theme,
                  if (widget.footerDestination != null)
                    CinemaButton(
                      Icons.settings_outlined,
                      '设置',
                      () => widget.onSelected(widget.destinations.length - 1),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
