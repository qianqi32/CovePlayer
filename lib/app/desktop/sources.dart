part of '../cove_navigation.dart';

extension _Sources on _CoveWindowsNavigationViewState {
  void _sources() {
    showGeneralDialog<void>(
      context: context,
      barrierLabel: '关闭',
      barrierDismissible: true,
      barrierColor: Colors.black26,
      pageBuilder: (ctx, _, _) {
        VoidCallback choose(VoidCallback action) => () {
          Navigator.pop(ctx);
          action();
        };
        return CoveWindowsFluentTheme(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 66, 14, 16),
              child: SizedBox(
                width: 342,
                child: CoveDesktopGlassPill(
                  strong: true,
                  radius: 22,
                  padding: const EdgeInsets.all(12),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final type in CoveWindowsMediaCategory.values) ...[
                        ListTile(
                          key: ValueKey('windows-media-category-${type.name}'),
                          title: Text(
                            type == CoveWindowsMediaCategory.online
                                ? '服务器'
                                : '文件服务',
                          ),
                          onTap: choose(
                            () => widget.onMediaCategoryChanged?.call(type),
                          ),
                        ),
                        if (type == CoveWindowsMediaCategory.online) ...[
                          for (final server in widget.servers)
                            DragTarget<CoveWindowsServerDestination>(
                              key: ValueKey(server.id),
                              onWillAcceptWithDetails: (details) =>
                                  server.onMoveBeforeOrAfter != null &&
                                  details.data.id != server.id,
                              onAcceptWithDetails: (details) =>
                                  server.onMoveBeforeOrAfter!(details.data.id),
                              builder: (context, hovering, rejected) =>
                                  Draggable<CoveWindowsServerDestination>(
                                    data: server,
                                    maxSimultaneousDrags:
                                        server.onMoveBeforeOrAfter == null
                                        ? 0
                                        : 1,
                                    feedback: Material(
                                      elevation: 5,
                                      borderRadius: BorderRadius.circular(8),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        child: Text(server.label),
                                      ),
                                    ),
                                    child: _CinemaSidebarServerTile(
                                      server: server,
                                      compact: false,
                                      active:
                                          server.selected ||
                                          hovering.isNotEmpty,
                                    ),
                                  ),
                            ),

                          for (final section
                              in widget.serverSectionDestinations)
                            ListTile(
                              leading: Icon(section.icon),
                              title: Text(section.label),
                              onTap: choose(section.onSelected),
                            ),
                          for (var i = 0; i < widget.destinations.length; i++)
                            ListTile(
                              leading: Icon(widget.destinations[i].icon),
                              title: Text(widget.destinations[i].label),
                              onTap: choose(() => widget.onSelected(i)),
                            ),
                        ] else
                          for (final source in widget.mediaSourceDestinations)
                            ListTile(
                              leading: Icon(source.icon),
                              title: Text(source.label),
                              onTap: choose(source.onSelected),
                            ),
                        for (final action
                            in type == CoveWindowsMediaCategory.online
                                ? widget.onlineMediaActions
                                : widget.fileServiceActions)
                          ListTile(
                            leading: Icon(action.icon),
                            title: Text(action.label),
                            onTap: action.onPressed == null
                                ? null
                                : choose(action.onPressed!),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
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
                          builder: (context, onPressed, _) => fluent.IconButton(
                            iconButtonMode: fluent.IconButtonMode.small,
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

    content = fluent.Tooltip(
      message: server.tooltip ?? server.label,
      child: content,
    );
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
