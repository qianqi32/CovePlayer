part of 'cupertino_resources_page.dart';

extension _ResourceToolbar on _CupertinoResourcesPageState {
  Widget _resourceSettingsSheet(
    BuildContext context,
    Server server,
    ValueChanged<_ResourceSettingsAction> edit,
  ) {
    final folder = widget.preferences.serverFolder(server.id) ?? '未分组';
    final isEmby = server.kind == ServerKind.emby;
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _resourceAvatar(context, server),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.preferences.playerUiPreferences.serverPrivacyMode
                          ? '服务器'
                          : server.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: CupertinoColors.label.resolveFrom(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.preferences.playerUiPreferences.serverPrivacyMode
                          ? server.kind.label
                          : '${server.routeName} · ${server.kind.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context),
                    ),
                  ],
                ),
              ),
              CupertinoButton(
                minimumSize: const Size.square(36),
                padding: EdgeInsets.zero,
                color: CupertinoColors.secondarySystemGroupedBackground
                    .resolveFrom(context),
                borderRadius: BorderRadius.circular(18),
                onPressed: () => Navigator.of(context).pop(),
                child: Icon(
                  CupertinoIcons.xmark,
                  size: 16,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _bentoTile(
                  context,
                  icon: CupertinoIcons.arrow_clockwise,
                  label: '重新登录',
                  onTap: () =>
                      Navigator.of(context)
                          .pop(_ResourceSettingsAction.reauthenticate),
                ),
              ),
              if (isEmby) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _bentoTile(
                    context,
                    icon: CupertinoIcons.lock,
                    label: '修改密码',
                    onTap: () =>
                        Navigator.of(context)
                            .pop(_ResourceSettingsAction.password),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: _bentoTile(
                  context,
                  icon: CupertinoIcons.pencil,
                  label: '修改备注',
                  onTap: () => edit(_ResourceSettingsAction.note),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _bentoTile(
                  context,
                  icon: CupertinoIcons.folder,
                  label: '分组 · $folder',
                  onTap: () => edit(_ResourceSettingsAction.folder),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _bentoTile(
                  context,
                  icon: server.includeInAggregation
                      ? CupertinoIcons.nosign
                      : CupertinoIcons.sparkles,
                  label: server.includeInAggregation ? '禁用聚合' : '启用聚合',
                  highlighted: !server.includeInAggregation,
                  onTap: () =>
                      Navigator.of(context)
                          .pop(_ResourceSettingsAction.aggregation),
                ),
              ),
            ],
          ),
          if (server.kind == ServerKind.emby ||
              server.kind == ServerKind.jellyfin) ...[
            const SizedBox(height: 14),
            CoveCupertinoGroupedSurface(
              child: CupertinoListTile(
                leading: Icon(
                  CupertinoIcons.calendar,
                  color: CoveCupertinoColors.secondaryText(context),
                ),
                title: const Text('保号周期'),
                additionalInfo: Text(
                  (server.keepAliveDays ?? 0) > 0
                      ? '${server.keepAliveDays} 天'
                      : '无需保号',
                ),
                trailing: const CupertinoListTileChevron(),
                onTap: () =>
                    Navigator.pop(context, _ResourceSettingsAction.retention),
              ),
            ),
          ],
          const SizedBox(height: 14),
          CoveCupertinoGroupedSurface(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.text('STRM 直链播放'),
                          style: CoveCupertinoTypography.body(context),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.l10n.text('根据媒体来源自动检测直链地址'),
                          style: CoveCupertinoTypography.metadata(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  CoveCupertinoSwitch(
                    value: true,
                    onChanged: null,
                    label: context.l10n.text('STRM 直链播放'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bentoTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    bool highlighted = false,
    required VoidCallback onTap,
  }) {
    final surface = CoveCupertinoColors.groupedSurface(context);
    final accent = CoveCupertinoColors.controlAccent(context);
    final labelColor = highlighted
        ? accent
        : CupertinoColors.label.resolveFrom(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: ShapeDecoration(
          color: highlighted
              ? accent.withValues(alpha: .12)
              : surface.withValues(alpha: .64),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 21, color: labelColor),
            const SizedBox(height: 7),
            Text(
              context.l10n.text(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.footnote
                  .of(context)
                  .copyWith(color: labelColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resourceAvatar(BuildContext context, Server server) =>
      ClipRSuperellipse(
        borderRadius: CoveRadius.md,
        child: SizedBox.square(
          dimension: 46,
          child: ColoredBox(
            color: server.icon?.trim().isNotEmpty == true
                ? const Color(0x00000000)
                : serverIconBackground.resolveFrom(context),
            child: _resourceIcon(context, server),
          ),
        ),
      );

  Widget _resourceIcon(BuildContext context, Server server) {
    final icon = server.icon;
    if (icon == null || icon.isEmpty) {
      return ColoredBox(
        color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: _resourceDefaultIcon(server),
        ),
      );
    }
    if (icon.startsWith('asset:')) {
      return Image.asset(icon.substring('asset:'.length), fit: BoxFit.cover);
    }
    return CovePosterImage(
      imageUrl: icon,
      httpHeaders: ServerIconCache.headersFor(server, icon),
      cacheKey: ServerIconCache.keyFor(icon),
      cacheManager: CoveImageCacheManager.instance,
      fit: BoxFit.cover,
    );
  }

  Future<void> _showAddPopover(BuildContext anchorContext) async {
    final selected = await showCoveCupertinoAnchoredMenu<_ResourceAddAction>(
      context,
      anchorContext: anchorContext,
      barrierLabel: context.l10n.text('关闭添加资源'),
      items: [
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceAddAction.webDav,
          label: 'WebDAV',
          leading: _sourceFolderIcon(CupertinoColors.systemGreen),
        ),
        if (!kIsWeb) ...[
          CoveCupertinoAnchoredMenuItem(
            value: _ResourceAddAction.smb,
            label: 'SMB',
            leading: _sourceFolderIcon(CupertinoColors.systemPink),
          ),
          CoveCupertinoAnchoredMenuItem(
            value: _ResourceAddAction.local,
            label: context.l10n.text('本地文件'),
            leading: _sourceFolderIcon(
              material.Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
        for (final (kind, action, label) in const [
          (ServerKind.emby, _ResourceAddAction.emby, 'Emby'),
          (ServerKind.jellyfin, _ResourceAddAction.jellyfin, 'Jellyfin'),
          (ServerKind.plex, _ResourceAddAction.plex, 'Plex'),
          (ServerKind.fnos, _ResourceAddAction.fnos, '飞牛影视'),
        ])
          CoveCupertinoAnchoredMenuItem(
            value: action,
            label: context.l10n.text(label),
            leading: ServerKindIcon(kind),
            separatorBefore: kind == ServerKind.emby,
          ),
        CoveCupertinoAnchoredMenuItem(
          value: _ResourceAddAction.importMenu,
          icon: CupertinoIcons.square_arrow_down,
          label: context.l10n.text('导入服务器'),
          submenuTitle: context.l10n.text('导入服务器'),
          separatorBefore: true,
          children: [
            CoveCupertinoAnchoredMenuItem(
              value: _ResourceAddAction.importText,
              icon: CupertinoIcons.doc_on_clipboard,
              label: context.l10n.text('批量粘贴文本'),
            ),
            CoveCupertinoAnchoredMenuItem(
              value: _ResourceAddAction.importFile,
              icon: CupertinoIcons.folder,
              label: context.l10n.text('从备份文件导入'),
            ),
          ],
        ),
      ],
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _ResourceAddAction.importMenu:
        break;
      case _ResourceAddAction.importText:
        return widget.onBatchImport();
      case _ResourceAddAction.importFile:
        final decoded = await pickAndDecodeBackupFile(context);
        if (decoded != null && mounted) {
          await confirmServerImport(
            context,
            decoded,
            widget.session,
            widget.preferences,
          );
        }
        return;
      case _ResourceAddAction.emby:
        await widget.onAddServer(ServerKind.emby);
      case _ResourceAddAction.jellyfin:
        await widget.onAddServer(ServerKind.jellyfin);
      case _ResourceAddAction.plex:
        await widget.onAddServer(ServerKind.plex);
      case _ResourceAddAction.fnos:
        await widget.onAddServer(ServerKind.fnos);
      case _ResourceAddAction.local:
        await widget.onAddLocal();
      case _ResourceAddAction.webDav:
        await _editRemoteConnection(protocol: RemoteMediaProtocol.webDav);
      case _ResourceAddAction.smb:
        await _editRemoteConnection(protocol: RemoteMediaProtocol.smb);
    }
    await _loadSupplementarySources(showLoading: false);
  }

  Widget _resourceToolbar(BuildContext context) => CoveCupertinoGlassGroup(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        CoveCupertinoMenuAnchor(
          onPointerOpen: _showAddPopover,
          builder: (anchor) => CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.add,
            label: context.l10n.text('添加资源'),
            onPressed: () => _showAddPopover(anchor),
          ),
        ),
        if (_refreshing)
          const SizedBox.square(
            dimension: 40,
            child: CupertinoActivityIndicator(),
          )
        else
          CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.refresh,
            label: context.l10n.text('刷新'),
            onPressed: _refresh,
          ),
        CoveCupertinoMenuAnchor(
          onPointerOpen: _showMenu,
          builder: (anchor) => CoveCupertinoGlassIconButton(
            icon: CupertinoIcons.ellipsis,
            label: context.l10n.text('资源选项'),
            onPressed: () => _showMenu(anchor),
          ),
        ),
      ],
    ),
  );

  Widget _reminder() {
    final now = DateTime.now();
    final day = now.toIso8601String().split('T').first;
    final due =
        widget.session.servers
            .where(
              (s) =>
                  (!s.isPrivate || widget.preferences.showPrivateServers) &&
                  (s.remainingDays(now) ?? 99) <= 2,
            )
            .toList()
          ..sort(
            (a, b) => a.remainingDays(now)!.compareTo(b.remainingDays(now)!),
          );
    if (!widget.preferences.retentionReminders ||
        due.isEmpty ||
        widget.preferences.dismissedRetentionDay == day) {
      return const SizedBox.shrink();
    }
    final first = due.first;
    Future<void> open() async {
      final selected = due.length == 1
          ? first
          : await showCoveChoiceDialog<Server>(
              context,
              title: '保号提醒',
              value: null,
              choices: [
                for (final server in due)
                  CoveChoiceOption(
                    value: server,
                    label: server.displayName,
                    description: server.retentionLabel,
                  ),
              ],
            );
      if (mounted &&
          selected != null &&
          widget.session.servers.any((s) => s.id == selected.id)) {
        await widget.onOpen(selected);
      }
    }

    return Row(
      children: [
        Expanded(
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: open,
            child: Text(
              '${first.displayName}${due.length > 1 ? " 等${due.length}个来源" : ""} · ${first.retentionLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: CupertinoColors.systemOrange.resolveFrom(context),
                fontSize: 14,
              ),
            ),
          ),
        ),
        CupertinoButton(
          onPressed: () => widget.preferences.setDismissedRetentionDay(day),
          child: const Icon(CupertinoIcons.xmark, size: 15),
        ),
      ],
    );
  }
}
