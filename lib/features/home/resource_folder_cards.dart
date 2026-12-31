part of 'cupertino_resources_page.dart';

class _ResourceFolderEntry {
  const _ResourceFolderEntry({
    required this.key,
    required this.title,
    required this.servers,
    required this.fileCount,
  });

  final String key;
  final String title;
  final List<Server> servers;
  final int fileCount;

  int get totalCount => servers.length + fileCount;
}

class _FolderGroupCard extends StatelessWidget {
  const _FolderGroupCard({
    required this.entry,
    required this.session,
    required this.onTap,
  });

  final _ResourceFolderEntry entry;
  final SessionController session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = CoveCupertinoColors.groupedSurface(context);
    var onlineCount = 0;
    var offlineCount = 0;
    for (final server in entry.servers) {
      final reachable = session.serverReachability(server);
      if (reachable == false) {
        offlineCount++;
      } else if (reachable == true) {
        onlineCount++;
      }
    }
    final previewServers = entry.servers.take(4).toList();
    final extraCount = entry.servers.length - previewServers.length;

    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            left: 0,
            child: Container(
              width: 68,
              height: 18,
              decoration: ShapeDecoration(
                color: surface,
                shape: RoundedSuperellipseBorder(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(8),
                  ),
                ),
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 7),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: ShapeDecoration(
              color: surface,
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.label.resolveFrom(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: ShapeDecoration(
                        color: CupertinoColors.tertiarySystemFill.resolveFrom(
                          context,
                        ),
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(1000),
                        ),
                      ),
                      child: Text(
                        '${entry.totalCount}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (entry.servers.isNotEmpty)
                  Row(
                    children: [
                      if (onlineCount > 0) ...[
                        _statusCountPill(
                          context,
                          color: CupertinoColors.systemGreen,
                          icon: CupertinoIcons.check_mark_circled,
                          count: onlineCount,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (offlineCount > 0)
                        _statusCountPill(
                          context,
                          color: CupertinoColors.systemRed,
                          icon: CupertinoIcons.xmark_circle,
                          count: offlineCount,
                        ),
                    ],
                  )
                else
                  Text(
                    context.l10n.text('本地与远程挂载'),
                    style: CoveCupertinoTypography.metadata(context),
                  ),
                const Spacer(),
                if (previewServers.isNotEmpty)
                  SizedBox(
                    height: 30,
                    child: Stack(
                      children: [
                        for (var i = 0; i < previewServers.length; i++)
                          Positioned(
                            left: i * 21.0,
                            child: _miniAvatar(context, previewServers[i]),
                          ),
                        if (extraCount > 0)
                          Positioned(
                            left: previewServers.length * 21.0,
                            child: Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: CupertinoColors.tertiarySystemFill
                                    .resolveFrom(context),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '+$extraCount',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: CupertinoColors.secondaryLabel
                                      .resolveFrom(context),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Icon(
                    CupertinoIcons.folder_fill,
                    size: 24,
                    color: material.Theme.of(context).colorScheme.primary,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusCountPill(
    BuildContext context, {
    required Color color,
    required IconData icon,
    required int count,
  }) {
    final resolved = CupertinoDynamicColor.resolve(color, context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: ShapeDecoration(
        color: resolved.withValues(alpha: .14),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(1000),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: resolved),
          const SizedBox(width: 3),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: resolved,
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniAvatar(BuildContext context, Server server) {
    final icon = server.icon;
    Widget image;
    if (icon == null || icon.isEmpty) {
      image = Padding(
        padding: const EdgeInsets.all(5),
        child: _resourceDefaultIcon(server),
      );
    } else if (icon.startsWith('asset:')) {
      image = Image.asset(icon.substring('asset:'.length), fit: BoxFit.cover);
    } else {
      image = CovePosterImage(
        imageUrl: icon,
        httpHeaders: ServerIconCache.headersFor(server, icon),
        cacheKey: ServerIconCache.keyFor(icon),
        cacheManager: CoveImageCacheManager.instance,
        fit: BoxFit.cover,
      );
    }
    return Container(
      width: 28,
      height: 28,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: icon?.trim().isNotEmpty == true
              ? const Color(0x00000000)
              : serverIconBackground.resolveFrom(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
      child: image,
    );
  }
}

Widget _sourceFolderIcon(Color color, {double size = 26}) => SizedBox.square(
  dimension: size,
  child: Stack(
    alignment: Alignment.center,
    children: [
      Icon(CupertinoIcons.folder_fill, size: size, color: color),
      Positioned(
        left: size * .08,
        right: size * .08,
        bottom: size * .12,
        height: size * .46,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(size * .14),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(color, CupertinoColors.white, .34)!, color],
            ),
          ),
        ),
      ),
    ],
  ),
);

LinearGradient _resourceCardGradient(
  BuildContext context, {
  required Color accent,
  required bool grid,
}) {
  final surface = CoveCupertinoColors.groupedSurface(context);
  final dark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
  final strength = grid ? (dark ? .24 : .20) : (dark ? .18 : .14);
  return LinearGradient(
    begin: grid ? Alignment.bottomLeft : Alignment.centerLeft,
    end: grid ? Alignment.topRight : Alignment.centerRight,
    stops: const [0, .42, 1],
    colors: [
      surface,
      Color.lerp(surface, accent, dark ? .08 : .06)!,
      Color.lerp(surface, accent, strength)!,
    ],
  );
}

class _CupertinoFileSourceCard extends StatelessWidget {
  const _CupertinoFileSourceCard({
    required this.grid,
    required this.icon,
    required this.tint,
    required this.title,
    required this.detail,
    required this.onOpen,
    this.onMore,
  });

  final bool grid;
  final IconData icon;
  final Color tint;
  final String title;
  final String detail;
  final VoidCallback onOpen;
  final Future<void> Function(Rect anchor)? onMore;

  @override
  Widget build(BuildContext context) {
    final resolvedTint = CupertinoDynamicColor.resolve(tint, context);
    final radius = BorderRadius.circular(grid ? 16 : 20);
    return Semantics(
      button: true,
      label: '$title，$detail',
      child: Container(
        height: grid ? null : _resourceFileListHeight(context),
        decoration: ShapeDecoration(
          gradient: _resourceCardGradient(
            context,
            accent: resolvedTint,
            grid: grid,
          ),
          shape: RoundedSuperellipseBorder(borderRadius: radius),
        ),
        child: ClipRSuperellipse(
          borderRadius: radius,
          child: material.Material(
            color: const Color(0x00000000),
            child: material.InkWell(
              onTap: onOpen,
              child: grid
                  ? Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _title(context, 14)),
                              const SizedBox(width: 4),
                              _icon(34, resolvedTint),
                            ],
                          ),
                          const Spacer(),
                          Row(
                            children: [
                              Expanded(child: _secondary(context, detail, 12)),
                              if (onMore != null) _moreButton(context),
                            ],
                          ),
                        ],
                      ),
                    )
                  : _listContent(context, resolvedTint),
            ),
          ),
        ),
      ),
    );
  }

  Widget _listContent(BuildContext context, Color resolvedTint) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    child: Row(
      children: [
        _icon(38, resolvedTint),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(context, 16),
              const SizedBox(height: 3),
              _secondary(context, detail, 13),
            ],
          ),
        ),
        if (onMore != null)
          _moreButton(context)
        else
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Icon(
              CupertinoIcons.chevron_forward,
              size: 16,
              color: CupertinoColors.tertiaryLabel.resolveFrom(context),
            ),
          ),
      ],
    ),
  );

  Widget _moreButton(BuildContext context) => Builder(
    builder: (anchorContext) => CupertinoButton(
      minimumSize: const Size.square(28),
      padding: EdgeInsets.zero,
      onPressed: () {
        final box = anchorContext.findRenderObject();
        if (box is RenderBox && box.hasSize) {
          unawaited(onMore!(box.localToGlobal(Offset.zero) & box.size));
        }
      },
      child: Icon(
        CupertinoIcons.ellipsis,
        size: 16,
        color: CupertinoColors.secondaryLabel.resolveFrom(context),
      ),
    ),
  );

  Widget _icon(double size, Color resolvedTint) {
    if (icon == CupertinoIcons.folder_fill) {
      return _sourceFolderIcon(resolvedTint, size: size);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: resolvedTint.withValues(alpha: .16),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: resolvedTint, size: size * .52),
    );
  }

  Widget _title(BuildContext context, double fontSize) => Text(
    title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.18,
      fontWeight: FontWeight.w600,
      color: CupertinoColors.label.resolveFrom(context),
    ),
  );

  Widget _secondary(BuildContext context, String value, double fontSize) =>
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.2,
          color: CupertinoColors.secondaryLabel.resolveFrom(context),
        ),
      );
}

class _CupertinoReorderableServerCard extends StatefulWidget {
  const _CupertinoReorderableServerCard({
    super.key,
    required this.server,
    required this.grid,
    required this.gridHeight,
    required this.position,
    required this.onDragStarted,
    required this.onMove,
    required this.onDrop,
    required this.onDragCanceled,
    required this.onMore,
    required this.child,
  });

  final Server server;
  final bool grid;
  final double gridHeight;
  final Offset position;
  final VoidCallback onDragStarted;
  final void Function(String sourceId, String targetId) onMove;
  final Future<void> Function() onDrop;
  final VoidCallback onDragCanceled;
  final Future<void> Function(Rect anchor) onMore;
  final Widget child;

  @override
  State<_CupertinoReorderableServerCard> createState() =>
      _CupertinoReorderableServerCardState();
}

class _CupertinoReorderableServerCardState
    extends State<_CupertinoReorderableServerCard>
    with SingleTickerProviderStateMixin {
  var _dragging = false;
  late final AnimationController _move = AnimationController(vsync: this);
  Offset _startOffset = Offset.zero;
  double _dragDistance = 0;

  Offset get _offset =>
      _startOffset * (1 - Curves.easeOutCubic.transform(_move.value));

  @override
  void didUpdateWidget(covariant _CupertinoReorderableServerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position == widget.position) return;
    final duration = CoveMotion.duration(
      context,
      standard: CoveCupertinoTokens.stateDuration,
      reduced: Duration.zero,
    );
    if (_dragging ||
        oldWidget.grid != widget.grid ||
        duration == Duration.zero) {
      _startOffset = Offset.zero;
      _move.stop();
      return;
    }
    _startOffset = _offset + oldWidget.position - widget.position;
    _move.duration = duration;
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  void _setDragging(bool value) {
    if (mounted && _dragging != value) setState(() => _dragging = value);
  }

  void _showMenu() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    unawaited(widget.onMore(box.localToGlobal(Offset.zero) & box.size));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (details) => widget.onMove(details.data, widget.server.id),
      builder: (context, candidates, rejected) => Semantics(
        hint: '按住拖动调整顺序',
        onLongPress: _showMenu,
        child: LongPressDraggable<String>(
          data: widget.server.id,
          maxSimultaneousDrags: 1,
          hapticFeedbackOnStart: true,
          onDragStarted: () {
            _dragDistance = 0;
            _setDragging(true);
            widget.onDragStarted();
          },
          onDragUpdate: (details) => _dragDistance += details.delta.distance,
          onDragEnd: (details) {
            _setDragging(false);
            if (details.wasAccepted && _dragDistance > 8) {
              unawaited(widget.onDrop());
            } else {
              widget.onDragCanceled();
              if (details.wasAccepted) _showMenu();
            }
          },
          feedback: IgnorePointer(
            child: SizedBox(
              width: constraints.maxWidth,
              height: widget.grid
                  ? widget.gridHeight
                  : _resourceServerListHeight(context, widget.server),
              child: widget.child,
            ),
          ),
          child: AnimatedBuilder(
            animation: _move,
            builder: (context, child) => Transform.translate(
              offset: _offset,
              transformHitTests: false,
              child: child,
            ),
            child: Opacity(opacity: _dragging ? 0 : 1, child: widget.child),
          ),
        ),
      ),
    ),
  );
}
