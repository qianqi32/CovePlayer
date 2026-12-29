part of 'home_page.dart';

extension _HomeServerActions on _HomePageState {
  Future<void> _showAddMediaSource() async {
    Widget buildSourcePicker(
      BuildContext context,
      ScrollController? scrollController,
    ) => CoveModalSheetContent(
      title: context.l10n.text('添加媒体源'),
      subtitle: context.l10n.text('选择要添加的媒体来源'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      scrollController: scrollController,
      content: Column(
        children: [
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.emby),
            label: 'Emby',
            autofocus: true,
            onTap: () => Navigator.of(context).pop(_MediaSourceType.emby),
          ),
          const Divider(height: 1, indent: 74, endIndent: 16),
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.jellyfin),
            label: 'Jellyfin',
            onTap: () => Navigator.of(context).pop(_MediaSourceType.jellyfin),
          ),
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.plex),
            label: 'Plex',
            onTap: () => Navigator.of(context).pop(_MediaSourceType.plex),
          ),
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.fnos),
            label: '飞牛影视',
            onTap: () => Navigator.of(context).pop(_MediaSourceType.fnos),
          ),
          const Divider(height: 1, indent: 74, endIndent: 16),
          if (!kIsWeb)
            _MediaSourceOption(
              icon: const Icon(Icons.folder_open_rounded, size: 32),
              label: context.l10n.text('本地文件夹'),
              onTap: () =>
                  Navigator.of(context).pop(_MediaSourceType.localMedia),
            ),
          if (!kIsWeb) const Divider(height: 1, indent: 74, endIndent: 16),
          _MediaSourceOption(
            icon: const Icon(Icons.cloud_outlined, size: 32),
            label: context.l10n.text('远程媒体'),
            onTap: () =>
                Navigator.of(context).pop(_MediaSourceType.remoteMedia),
          ),
        ],
      ),
    );
    final selection = await showCoveAdaptiveSheet<_MediaSourceType>(
      context,
      barrierLabel: context.l10n.text('关闭添加媒体源'),
      builder: (context) => buildSourcePicker(context, null),
      snapBuilder: (context, controller) =>
          buildSourcePicker(context, controller),
    );
    if (!mounted) return;
    switch (selection) {
      case _MediaSourceType.emby:
        await _showAddServer(ServerKind.emby);
      case _MediaSourceType.jellyfin:
        await _showAddServer(ServerKind.jellyfin);
      case _MediaSourceType.plex:
        await _showAddServer(ServerKind.plex);
      case _MediaSourceType.fnos:
        await _showAddServer(ServerKind.fnos);
      case _MediaSourceType.localMedia:
        await _addLocalMedia();
      case _MediaSourceType.remoteMedia:
        await _openRemoteMedia();
      case null:
        break;
    }
  }

  Future<void> _showAddServer([ServerKind? initialKind]) async {
    if (!await _restoreSessionBeforeServerMutation()) return;
    if (!mounted) return;
    Widget buildServerKindPicker(
      BuildContext context,
      ScrollController? scrollController,
    ) => CoveModalSheetContent(
      title: context.l10n.text('选择服务器类型'),
      subtitle: context.l10n.text('选择要连接的媒体服务器'),
      showDragHandle: MediaQuery.sizeOf(context).width < 720,
      scrollController: scrollController,
      content: Column(
        children: [
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.emby),
            label: 'Emby',
            description: context.l10n.text('功能丰富，可自部署的媒体服务器'),
            autofocus: true,
            onTap: () => Navigator.of(context).pop(ServerKind.emby),
          ),
          const Divider(height: 1, indent: 74, endIndent: 16),
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.jellyfin),
            label: 'Jellyfin',
            description: context.l10n.text('免费开源，无会员限制'),
            onTap: () => Navigator.of(context).pop(ServerKind.jellyfin),
          ),
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.plex),
            label: 'Plex',
            onTap: () => Navigator.of(context).pop(ServerKind.plex),
          ),
          _MediaSourceOption(
            icon: const ServerKindIcon(ServerKind.fnos),
            label: '飞牛影视',
            onTap: () => Navigator.of(context).pop(ServerKind.fnos),
          ),
        ],
      ),
    );
    final kind =
        initialKind ??
        await showCoveAdaptiveSheet<ServerKind>(
          context,
          barrierLabel: context.l10n.text('关闭选择服务器类型'),
          builder: (context) => buildServerKindPicker(context, null),
          snapBuilder: (context, controller) =>
              buildServerKindPicker(context, controller),
        );
    if (!mounted || kind == null) return;
    if (!isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      await _contentNavigator(context).push(
        covePageRoute<void>(
          preferences: widget.preferences,
          builder: (_) => LoginPage(
            sessionController: widget.sessionController,
            cupertinoPage: true,
            initialKind: kind,
          ),
        ),
      );
      return;
    }
    await showCoveDialog<void>(
      context,
      builder: (context) {
        if (isWindowsDesktop) {
          return LoginPage(
            sessionController: widget.sessionController,
            windowsDialog: true,
initialKind:kind,preferences:widget.preferences,onFileSource:(source){if(source=='本地文件夹'){unawaited(_addLocalMedia());}else{unawaited(_openRemoteMedia(addProtocol:source=='SMB'?RemoteMediaProtocol.smb:RemoteMediaProtocol.webDav));}},
          );
        }
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LoginPage(
                sessionController: widget.sessionController,
                embedded: true,
                initialKind: kind,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<bool> _restoreSessionBeforeServerMutation() async {
    if (!widget.sessionController.hasRestoreFailure) return true;
    await widget.sessionController.restore();
    if (!mounted) return false;
    if (widget.sessionController.hasRestoreFailure) {
      _showError(context.l10n.text('无法读取服务器数据'));
      return false;
    }
    return true;
  }

  void _showError(String message) {
    showCoveFeedback(context, message, severity: CoveFeedbackSeverity.error);
  }

  Future<void> _showBatchImport() async {
    if (!await _restoreSessionBeforeServerMutation()) return;
    if (!mounted) return;
    final input = TextEditingController();
    final raw = await showCoveDialog<String>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('批量添加服务器')),
        content: SizedBox(
          width: 480,
          child: CoveTextField(
            controller: input,
            minLines: 5,
            maxLines: 10,
            placeholder: context.l10n.text(
              '地址 | 用户名 | 密码 | 类型\nhttps://emby.example.com | alice | password | emby',
            ),
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('预览导入'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (raw == null) return;
    final parsed = parseBatchServers(raw);
    final drafts = parsed
        .where((entry) => entry.isValid)
        .map((entry) => entry.draft!)
        .toList();
    if (drafts.isEmpty) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('没有可导入的服务器，请检查文本格式'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    if (!mounted) return;
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(
          context.l10n.format('确认导入 {count} 个服务器', {'count': drafts.length}),
        ),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final draft in drafts)
                ListTile(
                  leading: Icon(
                    draft.kind == ServerKind.emby
                        ? Icons.video_library_outlined
                        : Icons.cloud_outlined,
                  ),
                  title: Text(draft.url),
                  subtitle: Text('${draft.username} · ${draft.kind.name}'),
                ),
              for (final invalid in parsed.where((entry) => !entry.isValid))
                ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(context.l10n.text('已跳过无效条目')),
                  subtitle: Text(invalid.error!),
                ),
            ],
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context, false),
          ),
          CoveDialogAction(
            label: context.l10n.text('开始验证并导入'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final results = await widget.sessionController.importBatch(drafts);
    if (!mounted) return;
    final failures = results.where((result) => !result.isSuccess).length;
    showCoveFeedback(
      context,
      failures == 0
          ? context.l10n.format('已导入 {count} 个服务器', {'count': results.length})
          : context.l10n.format('已导入 {success} 个，{failures} 个未能连接', {
              'success': results.length - failures,
              'failures': failures,
            }),
      severity: failures == 0
          ? CoveFeedbackSeverity.success
          : CoveFeedbackSeverity.warning,
    );
  }

  Future<void> _showServerEditor(
    Server server, {
    bool reauthenticate = false,
  }) async {
    final savedPassword = await widget.sessionController.savedPassword(server);
    if (!mounted) return;
    if (!isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      await _contentNavigator(context).push(
        covePageRoute<void>(
          preferences: widget.preferences,
          builder: (_) => LoginPage(
            sessionController: widget.sessionController,
            cupertinoPage: true,
            initialServer: server,
            reauthenticate: reauthenticate,
            initialSavedPassword: savedPassword,
            savedPasswordLoaded: true,
          ),
        ),
      );
      return;
    }
    await showCoveDialog<void>(
      context,
      builder: (context) {
        if (isWindowsDesktop) {
          return LoginPage(
            sessionController: widget.sessionController,
windowsDialog:true,preferences:widget.preferences,
            initialServer: server,
            reauthenticate: reauthenticate,
            initialSavedPassword: savedPassword,
            savedPasswordLoaded: true,
          );
        }
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440, maxHeight: 680),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: LoginPage(
                sessionController: widget.sessionController,
                embedded: true,
                initialServer: server,
                reauthenticate: reauthenticate,
                initialSavedPassword: savedPassword,
                savedPasswordLoaded: true,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openServerConfiguration(Server server) async {
    await _contentNavigator(context).push(
      covePageRoute<void>(
        preferences: widget.preferences,
        builder: (_) => ServerConfigurationPage(
          server: server,
          sessionController: widget.sessionController,
          preferences: widget.preferences,
        ),
      ),
    );
  }

  Future<void> _showServerStatistics(Server server) async {
    await showServerLibraryStatisticsDialog(context, server);
  }

  Future<void> _copyServerAddress(Server server) async {
    await Clipboard.setData(ClipboardData(text: server.url));
    if (mounted) {
      showCoveFeedback(context, context.l10n.text('服务器地址已复制'));
    }
  }

  Future<void> _moveWindowsServer(Server server, int offset) async {
    final servers = widget.sessionController.servers;
    final sourceIndex = servers.indexWhere((item) => item.id == server.id);
    final targetIndex = sourceIndex + offset;
    if (sourceIndex < 0 || targetIndex < 0 || targetIndex >= servers.length) {
      return;
    }
    await widget.sessionController.reorderServers(
      sourceId: server.id,
      targetId: servers[targetIndex].id,
    );
  }

  Future<void> _refreshServer(Server server) async {
    final password = await widget.sessionController.savedPassword(server);
    if (!mounted) return;
    if (password == null) {
      await _showServerEditor(server, reauthenticate: true);
      return;
    }
    try {
      await widget.sessionController.updateCredentials(
        server,
        kind: server.kind,
        serverUrl: server.originUrl,
        username: server.userName,
        password: password,
      );
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('重新登录成功'));
      }
    } on ServerAuthenticationException catch (error) {
      if (mounted) _showError(context.l10n.text(error.message));
    } on Object {
      if (mounted) _showError(context.l10n.text('网络异常，无法连接服务器'));
    }
  }

  Future<void> _showNoteEditor(Server server) async {
    final note = TextEditingController(text: server.note);
    final saved = await showCoveDialog<bool>(
      context,
      builder: (context) {
        final width = math.min(360.0, MediaQuery.sizeOf(context).width - 96);
        return CoveDialog(
          title: Text(context.l10n.text('修改备注')),
          content: SizedBox(
            width: width,
            child: CoveTextField(
              controller: note,
              label: context.l10n.text('备注'),
              maxLength: 24,
              autofocus: true,
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(context),
            ),
            CoveDialogAction(
              label: context.l10n.text('保存'),
              tone: CoveButtonTone.filled,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        );
      },
    );
    if (saved == true) {
      await widget.sessionController.updateMetadata(
        server,
        note: note.text,
        routeName: server.routeName,
      );
    }
    note.dispose();
  }

  Future<void> _showServerFolderEditor(Server server) async {
    final folder = TextEditingController(
      text: widget.preferences.serverFolder(server.id) ?? '',
    );
    final saved = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('设置服务器文件夹')),
        content: SizedBox(
          width: math.min(360.0, MediaQuery.sizeOf(context).width - 96),
          child: CoveTextField(
            controller: folder,
            label: context.l10n.text('文件夹名称'),
            placeholder: context.l10n.text('例如：公益服、付费服、保号服'),
            helperText: context.l10n.text('留空即可移出文件夹'),
            maxLength: 32,
            autofocus: true,
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (saved == true) {
      await widget.preferences.setServerFolder(server.id, folder.text);
    }
    folder.dispose();
  }

  Future<void> _openServerRoutes(Server server) async {
    if (isWindowsDesktop) {
      await showCoveDialog<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
          dialog: true,
        ),
      );
      return;
    }
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      await showCoveAdaptiveSheet<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
          sheet: true,
        ),
      );
      return;
    }
    await _contentNavigator(context).push(
      covePageRoute<void>(
        preferences: widget.preferences,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
        ),
      ),
    );
  }

  Future<void> _changeServerIcon(Server server) async {
    final String? icon;
    if (isWindowsDesktop) {
      icon = await showCoveDialog<String>(
        context,
        builder: (_) => ServerIconPage(server: server),
      );
    } else if (CoveDesignSystemScope.of(context) ==
        CoveInterfaceStyle.cupertino) {
      icon = await showCoveAdaptiveSheet<String>(
        context,
        longList: true,
        builder: (_) => ServerIconPage(server: server, cupertinoSheet: true),
      );
    } else {
      icon = await _contentNavigator(context).push<String>(
        covePageRoute<String>(
          preferences: widget.preferences,
          builder: (_) => ServerIconPage(server: server),
        ),
      );
    }
    if (icon != null) await widget.sessionController.updateIcon(server, icon);
  }

  Future<void> _handleWindowsServerAction(
    Server server,
    _WindowsServerMenuAction action,
  ) async {
    switch (action) {
      case _WindowsServerMenuAction.edit:
        await _showServerEditor(server);
      case _WindowsServerMenuAction.icon:
        await _changeServerIcon(server);
      case _WindowsServerMenuAction.configuration:
        await _openServerConfiguration(server);
      case _WindowsServerMenuAction.statistics:
        await _showServerStatistics(server);
      case _WindowsServerMenuAction.routes:
        await _openServerRoutes(server);
      case _WindowsServerMenuAction.reauthenticate:
        await _refreshServer(server);
      case _WindowsServerMenuAction.copyAddress:
        await _copyServerAddress(server);
      case _WindowsServerMenuAction.note:
        await _showNoteEditor(server);
      case _WindowsServerMenuAction.folder:
        await _showServerFolderEditor(server);
      case _WindowsServerMenuAction.private:
        await widget.sessionController.setPrivate(server, !server.isPrivate);
      case _WindowsServerMenuAction.password:
        await _changePassword(server);
      case _WindowsServerMenuAction.moveUp:
        await _moveWindowsServer(server, -1);
      case _WindowsServerMenuAction.moveDown:
        await _moveWindowsServer(server, 1);
      case _WindowsServerMenuAction.delete:
        await _deleteServer(server);
    }
  }

  Future<void> _changePassword(Server server) async {
    if (server.kind != ServerKind.emby) {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('当前仅支持 Emby 修改密码'),
          severity: CoveFeedbackSeverity.warning,
        );
      }
      return;
    }
    final current = TextEditingController();
    final next = TextEditingController();
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('修改密码')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CoveTextField(
              controller: current,
              obscureText: true,
              label: context.l10n.text('当前密码'),
            ),
            const SizedBox(height: 12),
            CoveTextField(
              controller: next,
              obscureText: true,
              label: context.l10n.text('新密码'),
            ),
          ],
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true && current.text.isNotEmpty && next.text.isNotEmpty) {
      try {
        await widget.sessionController.changePassword(
          server,
          currentPassword: current.text,
          newPassword: next.text,
        );
        if (mounted) {
          showCoveFeedback(context, context.l10n.text('密码已修改'));
        }
      } on ServerAuthenticationException catch (error) {
        if (mounted) _showError(context.l10n.text(error.message));
      } on Object {
        if (mounted) _showError(context.l10n.text('网络异常，无法连接服务器'));
      }
    }
    current.dispose();
    next.dispose();
  }

  Future<void> _deleteServer(Server server) async {
    final confirmed = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(context.l10n.text('删除服务器')),
        content: Text(
          context.l10n.format('删除 {name} 后无法恢复。', {'name': server.displayName}),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(context, false),
          ),
          CoveDialogAction(
            label: context.l10n.text('删除'),
            tone: CoveButtonTone.destructive,
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.preferences.setServerFolder(server.id, null);
      await widget.preferences.removeServerMediaPreferences(server.id);
      await widget.sessionController.remove(server);
      await widget.preferences.cleanupRemovedServerHomeReferences(
        server.id,
        remainingServerIds: widget.sessionController.storedServerIds,
      );
    }
  }

}
