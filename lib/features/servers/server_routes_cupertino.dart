part of 'server_routes_page.dart';

extension _CupertinoServerRoutes on _ServerRoutesPageState {
  Widget _buildCupertinoSheet({
    required Widget body,
    required Future<void> Function() onTestAll,
  }) {
    final testing = _testingUrls.isNotEmpty;
    final height = (MediaQuery.sizeOf(context).height * .78)
        .clamp(480.0, 720.0)
        .toDouble();
    return DefaultTextStyle(
      style: CupertinoTheme.of(context).textTheme.textStyle
          .copyWith(decoration: TextDecoration.none),
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                CoveCupertinoTokens.pageHorizontalInset,
                14,
                12,
                12,
              ),
              child: Row(
                children: [
                  _serverAvatar(CoveCupertinoTokens.controlSize),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _server.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.sectionTitle(context),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          context.l10n.text('线路管理'),
                          style: CoveCupertinoTypography.status(context),
                        ),
                      ],
                    ),
                  ),
                  if (_discovering) ...[
                    const CupertinoActivityIndicator(radius: 9),
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.text('发现线路中'),
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                    const SizedBox(width: 8),
                  ] else if (testing) ...[
                    const CupertinoActivityIndicator(radius: 9),
                    const SizedBox(width: 8),
                  ],
                  Semantics(
                    button: true,
                    label: context.l10n.text('关闭'),
                    child: CupertinoButton(
                      minimumSize: const Size.square(
                        CoveCupertinoTokens.controlSize,
                      ),
                      padding: EdgeInsets.zero,
                      color: CoveCupertinoColors.groupedSurface(context),
                      borderRadius: BorderRadius.circular(
                        CoveCupertinoTokens.floatingControlRadius,
                      ),
                      onPressed: () => Navigator.of(context).pop(_server),
                      child: Icon(
                        CupertinoIcons.xmark,
                        size: CoveCupertinoTokens.controlIconSize,
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: CoveCupertinoTokens.pageHorizontalInset,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CoveCupertinoGroupedSurface(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CoveCupertinoTokens.groupContentInset,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l10n.text('自动故障转移'),
                              style: CoveCupertinoTypography.body(context),
                            ),
                          ),
                          CoveCupertinoSwitch(
                            value: true,
                            onChanged: null,
                            label: context.l10n.text('自动故障转移'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        color: CoveCupertinoColors.groupedSurface(context),
                        foregroundColor: CupertinoColors.label.resolveFrom(
                          context,
                        ),
                        borderRadius: BorderRadius.circular(
                          CoveCupertinoTokens.formFieldRadius,
                        ),
                        onPressed:
                            _changingUrl == null && !testing && !_discovering
                            ? onTestAll
                            : null,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (testing)
                              const CupertinoActivityIndicator(radius: 8)
                            else
                              const Icon(CupertinoIcons.speedometer, size: 18),
                            const SizedBox(width: 6),
                            Text(context.l10n.text(testing ? '测速中' : '测速')),
                          ],
                        ),
                      ),
                      CupertinoButton(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        color: CoveCupertinoColors.groupedSurface(context),
                        foregroundColor: CupertinoColors.label.resolveFrom(
                          context,
                        ),
                        borderRadius: BorderRadius.circular(
                          CoveCupertinoTokens.formFieldRadius,
                        ),
                        onPressed: _changingUrl == null && !testing
                            ? _addManualRoute
                            : null,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.add, size: 18),
                            const SizedBox(width: 6),
                            Text(context.l10n.text('添加线路')),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoveCupertinoTokens.pageHorizontalInset,
                ),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _serverAvatar(double size) =>
      _CupertinoServerAvatar(server: _server, size: size);

  Widget _routeSelectionIndicator(bool selected) {
    final androidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected
            ? androidStyle
                  ? scheme.primary
                  : CupertinoColors.systemGreen.resolveFrom(context)
            : CupertinoColors.systemGrey6.resolveFrom(context),
      ),
      child: selected
          ? Icon(
              CupertinoIcons.check_mark,
              size: 17,
              color: androidStyle ? scheme.onPrimary : CupertinoColors.white,
            )
          : Center(
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: CupertinoColors.systemGrey.resolveFrom(context),
                ),
              ),
            ),
    );
  }

  Widget _cupertinoRouteTile(
    EmbyDomainRoute route, {
    required int index,
    required bool selected,
    required bool changing,
  }) {
    final testing = _testingUrls.contains(route.url);
    final probe = _probes[route.url];
    return Builder(
      key: ValueKey(route.url),
      builder: (anchorContext) => Semantics(
        button: true,
        label: '${route.name}, ${route.url}',
        onLongPress: () =>
            _showCupertinoRouteActions(route, selected, anchorContext),
        child: GestureDetector(
          onLongPress: () =>
              _showCupertinoRouteActions(route, selected, anchorContext),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: CupertinoColors.secondarySystemGroupedBackground
                  .resolveFrom(context),
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
            ),
            child: CupertinoButton(
              padding: const EdgeInsets.fromLTRB(8, 9, 8, 9),
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
              onPressed: changing ? null : () => _select(route),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Icon(
                        CupertinoIcons.ellipsis_vertical,
                        size: 18,
                        color: CupertinoColors.tertiaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _routeSelectionIndicator(selected),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          route.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.body(context),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${context.l10n.text('直连')} · ${route.url}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      ],
                    ),
                  ),
                  if (changing)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: CupertinoActivityIndicator(radius: 9),
                    )
                  else ...[
                    if (!testing && probe != null) ...[
                      Text(
                        probe.isVerified
                            ? '${probe.duration.inMilliseconds} ms'
                            : context.l10n.text('连接失败'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: probe.isVerified
                              ? CupertinoColors.systemGreen.resolveFrom(context)
                              : CupertinoColors.systemRed.resolveFrom(context),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    CupertinoButton(
                      minimumSize: const Size.square(36),
                      padding: EdgeInsets.zero,
                      color: CupertinoColors.systemGrey6.resolveFrom(context),
                      borderRadius: BorderRadius.circular(18),
                      onPressed: testing ? null : () => _test(route),
                      child: testing
                          ? const CupertinoActivityIndicator(radius: 8)
                          : const Icon(CupertinoIcons.speedometer, size: 18),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showCupertinoRouteActions(
    EmbyDomainRoute route,
    bool selected,
    BuildContext anchorContext,
  ) async {
    final action = await showCoveCupertinoAnchoredMenu<String>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭线路操作'),
      items: [
        const CoveCupertinoAnchoredMenuItem(
          value: 'edit',
          icon: CupertinoIcons.pencil,
          label: '编辑线路',
        ),
        if (!selected && !_isOrigin(route))
          const CoveCupertinoAnchoredMenuItem(
            value: 'delete',
            icon: CupertinoIcons.trash,
            label: '删除线路',
            destructive: true,
          ),
      ],
    );
    if (!mounted) return;
    if (action == 'edit') await _editRoute(route);
    if (action == 'delete') await _deleteRoute(route);
  }
}

class _CupertinoServerAvatar extends StatelessWidget {
  const _CupertinoServerAvatar({required this.server, required this.size});

  final Server server;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = server.icon?.trim();
    final fallback = Padding(
      padding: EdgeInsets.all(size * .18),
      child: ServerKindIcon(server.kind, size: size * .64),
    );
    return ClipOval(
      child: ColoredBox(
        color: CupertinoColors.systemGrey5.resolveFrom(context),
        child: SizedBox.square(
          dimension: size,
          child: icon == null || icon.isEmpty
              ? fallback
              : icon.startsWith('asset:')
              ? Image.asset(
                  icon.substring('asset:'.length),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                )
              : CovePosterImage(
                  imageUrl: icon,
                  httpHeaders: ServerIconCache.headersFor(server, icon),
                  cacheKey: ServerIconCache.keyFor(icon),
                  cacheManager: CoveImageCacheManager.instance,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => fallback,
                  errorWidget: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
