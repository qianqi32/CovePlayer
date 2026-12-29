part of '../cove_navigation.dart';

extension _Sources on _CoveWindowsNavigationViewState {
  VoidCallback? get _addResource =>
      widget.onlineMediaActions.firstOrNull?.onPressed;
  void _sources(BuildContext anchor) => showCoveDesktopPopoverMenu(anchor, [
    for (final server in widget.servers)
      CoveWindowsMenuItem(
        label: server.label,
        selected: server.selected,
        onPressed: server.onSelected,
        icon: Icons.dns_outlined,
      ),
    CoveWindowsMenuItem(
      label: '管理资源库',
      icon: Icons.storage_rounded,
      separatorBefore: widget.servers.isNotEmpty,
      onPressed: () => widget.onSelected(2),
    ),
    CoveWindowsMenuItem(
      label: '添加资源',
      icon: Icons.add,
      onPressed: _addResource,
    ),
  ]);
}

class _CinemaSidebarServerTile extends StatefulWidget {
  const _CinemaSidebarServerTile({
    required this.server,
    required this.compact,
    required this.active,
  });

  final CoveWindowsServerDestination server;
  final bool compact;
  final bool active;

  @override
  State<_CinemaSidebarServerTile> createState() =>
      _CinemaSidebarServerTileState();
}

class _CinemaSidebarServerTileState extends State<_CinemaSidebarServerTile> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final fluentTheme = fluent.FluentTheme.of(context);
    final brightness = fluentTheme.brightness;
    final indicatorColor = CoveWindowsFluentTokens.selectedIndicatorColor(
      brightness,
    );
    final bg = widget.active
        ? CoveWindowsFluentTokens.selectedPillSurface(brightness)
        : _hovered
        ? (brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.04))
        : Colors.transparent;

    Widget content = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey('windows-server-${server.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Navigator.pop(context);
          server.onSelected();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 35,
          margin: const EdgeInsets.symmetric(vertical: 1.5),
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 0 : 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(
              CoveWindowsFluentTokens.controlRadius,
            ),
          ),
          child: widget.compact
              ? Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SizedBox.square(
                        dimension: 20,
                        child:
                            server.icon ??
                            const Icon(Icons.dns_rounded, size: 17),
                      ),
                      if (server.reachable == false)
                        const Positioned(
                          right: -3,
                          bottom: -3,
                          child: Icon(
                            Icons.link_off_rounded,
                            size: 11,
                            color: Color(0xFFD9383A),
                          ),
                        ),
                    ],
                  ),
                )
              : Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: 3,
                      height: widget.active ? 16 : 0,
                      decoration: BoxDecoration(
                        color: indicatorColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    SizedBox(width: widget.active ? 7 : 8),
                    SizedBox.square(
                      dimension: 18,
                      child:
                          server.icon ??
                          const Icon(Icons.dns_rounded, size: 16),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        server.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentTheme.typography.body?.copyWith(
                          fontSize: 13,
                          fontWeight: widget.active
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: widget.active
                              ? fluentTheme.resources.textFillColorPrimary
                              : fluentTheme.resources.textFillColorSecondary,
                        ),
                      ),
                    ),
                    if (server.reachable == false)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(start: 6),
                        child: Icon(
                          Icons.link_off_rounded,
                          size: 14,
                          color: Color(0xFFD9383A),
                        ),
                      ),
                    if (_hovered && server.menuActions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 2),
                        child: CoveMenuButton(
                          actions: server.menuActions,
                          minimumWidth: 220,
                          builder: (context, onPressed, _) => IconButton(
                            onPressed: onPressed,
                            icon: const Icon(
                              Icons.more_horiz_rounded,
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );

    content = Tooltip(message: server.tooltip ?? server.label, child: content);
    if (server.menuActions.isNotEmpty) {
      content = CoveWindowsContextFlyout(
        items: [
          for (final action in server.menuActions)
            CoveWindowsMenuItem(
              label: action.label,
              icon: action.icon,
              selected: action.selected,
              destructive: action.destructive,
              separatorBefore: action.separatorBefore,
              onPressed: () {
                Navigator.pop(context);
                action.onPressed?.call();
              },
            ),
        ],
        child: content,
      );
    }
    return content;
  }
}
