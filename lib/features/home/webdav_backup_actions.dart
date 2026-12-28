part of 'webdav_backup_page.dart';

extension _WebdavBackupActions on _WebDavBackupPageState {
  Future<void> _backup() async {
    final sections = Set<WebDavBackupSection>.of(_sections);
    final includeSessions = sections.contains(
      WebDavBackupSection.serverSessions,
    );
    if (includeSessions &&
        widget.sessionController.spaceLocked &&
        widget.sessionController.hasPrivateServers) {
      showCoveFeedback(context, '请先解锁隐藏空间再备份全部服务器');
      return;
    }
    final l10n = context.l10n;
    final uploaded = await _run((configuration) async {
      await widget.preferences.catalogs?.refresh();
      final backup = await _service.encryptBackup(
        _service.buildBackup(
          preferences: widget.preferences,
          servers: widget.sessionController.servers,
          includeLoginSessions: includeSessions,
          sections: sections,
          forEncryption: true,
          serverPlaybackHistory:
              sections.contains(WebDavBackupSection.playbackHistory)
              ? await LocalMediaStateStore.shared.exportServerPlaybackHistory()
              : null,
          traktAccount: sections.contains(WebDavBackupSection.traktAccount)
              ? await widget.preferences.trakt.exportBackupJson()
              : null,
        ),
        configuration.password,
      );
      if (_latestOnly) {
        await _service.uploadLatestOnly(configuration, backup);
      } else {
        await _service.uploadWithHistory(configuration, backup);
      }
      return true;
    });
    if (!mounted) return;
    if (uploaded == true) {
      _showMessage(l10n.text('备份已上传'), severity: CoveFeedbackSeverity.success);
    }
  }

  Future<void> _selectBackupSections() async {
    final selected = Set<WebDavBackupSection>.of(_sections);
    final result = await showCoveDialog<Set<WebDavBackupSection>>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => CoveDialog(
          title: const Text('备份内容'),
          content: SizedBox(
            width: 480,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 370),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (section, label, description) in const [
                    (
                      WebDavBackupSection.appPreferences,
                      '应用偏好',
                      '外观、播放、字幕、媒体库规则与组件订阅。新设备需重新关联媒体文件夹和字体。',
                    ),
                    (WebDavBackupSection.danmaku, '弹幕设置', '弹幕源、过滤与匹配记忆'),
                    (WebDavBackupSection.serverSessions, '服务器会话', '服务器地址与登录授权'),
                    (
                      WebDavBackupSection.playbackHistory,
                      '服务器观看记录',
                      '本机保存的服务器播放历史',
                    ),
                    (
                      WebDavBackupSection.networkProxy,
                      '网络代理',
                      '代理路由和认证凭据；仅写入加密的 WebDAV 备份',
                    ),
                    (
                      WebDavBackupSection.aiSubtitleService,
                      'AI 字幕服务',
                      '翻译、语音识别设置和 API 密钥；仅写入加密备份',
                    ),
                    (
                      WebDavBackupSection.traktAccount,
                      'Trakt 账号与关注',
                      'OAuth 授权、关注与待同步记录；旧令牌可能需要重新登录',
                    ),
                  ])
                    CoveSettingsSwitchTile(
                      icon: switch (section) {
                        WebDavBackupSection.appPreferences =>
                          Icons.tune_outlined,
                        WebDavBackupSection.danmaku => Icons.subtitles_outlined,
                        WebDavBackupSection.serverSessions =>
                          Icons.dns_outlined,
                        WebDavBackupSection.playbackHistory =>
                          Icons.history_outlined,
                        WebDavBackupSection.networkProxy => Icons.lan_outlined,
                        WebDavBackupSection.aiSubtitleService =>
                          Icons.auto_awesome_outlined,
                        WebDavBackupSection.traktAccount =>
                          Icons.account_circle_outlined,
                      },
                      title: label,
                      subtitle: description,
                      value: selected.contains(section),
                      onChanged: (value) => update(() {
                        if (value) {
                          selected.add(section);
                        } else {
                          selected.remove(section);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: '保存',
              tone: CoveButtonTone.filled,
              onPressed: () {
                if (selected.isEmpty) {
                  showCoveFeedback(dialogContext, '至少选择一项备份内容');
                  return;
                }
                Navigator.pop(dialogContext, selected);
              },
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    try {
      await _service.setBackupSections(result);
      if (mounted) _updateState(() => _sections = result);
    } on Object {
      if (mounted) {
        _showMessage('无法保存备份内容范围', severity: CoveFeedbackSeverity.error);
      }
    }
  }

  Future<String?> _requestPreviousBackupPassword() async {
    final password = TextEditingController();
    try {
      return await showCoveDialog<String>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('输入原备份密码'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('当前 WebDAV 密码无法解锁此备份。请输入备份时的 WebDAV 密码。'),
              const SizedBox(height: 12),
              CoveTextField(
                controller: password,
                obscureText: true,
                label: '原密码或旧备份口令',
              ),
            ],
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: '解锁备份',
              tone: CoveButtonTone.filled,
              onPressed: () {
                final value = password.text;
                if (value.isEmpty) {
                  showCoveFeedback(
                    dialogContext,
                    '请输入原密码或旧备份口令',
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
            ),
          ],
        ),
      );
    } finally {
      password.dispose();
    }
  }

  Future<Map<String, dynamic>?> _decodeRemoteBackup(
    Map<String, dynamic> backup,
    WebDavConfiguration configuration,
  ) async {
    if (!_service.isEncryptedBackup(backup)) {
      throw const WebDavBackupException('仅支持加密的 WebDAV 备份');
    }
    if (configuration.password.isNotEmpty) {
      try {
        return await _service.decodeBackup(
          backup,
          passphrase: configuration.password,
        );
      } on WebDavBackupAuthenticationException {
        if (!mounted) return null;
      }
    }
    final previousPassword = await _requestPreviousBackupPassword();
    if (previousPassword == null || !mounted) return null;
    return _service.decodeBackup(backup, passphrase: previousPassword);
  }

  Future<void> _sync() async {
    final l10n = context.l10n;
    final result = await _run<WebDavSyncResult?>(_performInteractiveSync);
    if (result == null || !mounted) return;
    switch (result.status) {
      case WebDavSyncStatus.synchronized:
        _showMessage(
          l10n.text('偏好已同步'),
          severity: CoveFeedbackSeverity.success,
        );
      case WebDavSyncStatus.unchanged:
        _showMessage(
          l10n.text('云端与本机偏好已一致'),
          severity: CoveFeedbackSeverity.success,
        );
      case WebDavSyncStatus.localChangesPreserved:
        _showMessage(
          l10n.text('同步期间偏好发生变化，已保留本机修改，请再次同步'),
          severity: CoveFeedbackSeverity.info,
        );
      case WebDavSyncStatus.requiresInitialChoice:
      case WebDavSyncStatus.conflicts:
        break;
    }
  }

  Future<WebDavSyncResult?> _performInteractiveSync(
    WebDavConfiguration configuration,
  ) async {
    final l10n = context.l10n;
    final autoSync = WebDavAutoSyncScope.of(context);
    WebDavSyncInitialChoice? initialChoice;
    Map<String, WebDavSyncConflictChoice>? conflictChoices;
    while (mounted) {
      final preview = await autoSync.synchronize(
        configuration,
        initialChoice: initialChoice,
        conflictChoices: conflictChoices,
      );
      if (!mounted) return null;
      initialChoice = null;
      conflictChoices = null;
      if (preview.status == WebDavSyncStatus.requiresInitialChoice) {
        final choice = await showCoveChoiceDialog<WebDavSyncInitialChoice>(
          context,
          title: l10n.text('首次同步'),
          subtitle: l10n.text('云端已有偏好，请选择本设备的初始状态。'),
          value: WebDavSyncInitialChoice.cloud,
          presentation: CoveChoicePresentation.adaptiveSheet,
          choices: [
            CoveChoiceOption(
              value: WebDavSyncInitialChoice.cloud,
              label: l10n.text('使用云端偏好'),
              description: l10n.text('将已同步的云端偏好应用到本设备'),
              icon: Icons.cloud_download_outlined,
            ),
            CoveChoiceOption(
              value: WebDavSyncInitialChoice.local,
              label: l10n.text('使用本机偏好'),
              description: l10n.text('以本设备当前偏好建立新的云端基线'),
              icon: Icons.cloud_upload_outlined,
            ),
          ],
        );
        if (choice == null || !mounted) return null;
        initialChoice = choice;
        continue;
      }
      if (preview.status == WebDavSyncStatus.conflicts) {
        final choice = await showCoveChoiceDialog<WebDavSyncConflictChoice>(
          context,
          title: l10n.text('同步冲突'),
          subtitle: l10n.format('本机与云端有 {count} 项偏好冲突。', {
            'count': preview.conflictingKeys.length,
          }),
          value: WebDavSyncConflictChoice.local,
          presentation: CoveChoicePresentation.adaptiveSheet,
          choices: [
            CoveChoiceOption(
              value: WebDavSyncConflictChoice.local,
              label: l10n.text('保留本机偏好'),
              description: l10n.text('冲突项使用本设备当前值'),
              icon: Icons.computer_outlined,
            ),
            CoveChoiceOption(
              value: WebDavSyncConflictChoice.cloud,
              label: l10n.text('使用云端偏好'),
              description: l10n.text('冲突项使用云端当前值'),
              icon: Icons.cloud_outlined,
            ),
          ],
        );
        if (choice == null || !mounted) return null;
        conflictChoices = <String, WebDavSyncConflictChoice>{
          for (final key in preview.conflictingKeys) key: choice,
        };
        continue;
      }
      return preview;
    }
    return null;
  }

  Future<void> _setAutoSync(bool enabled) async {
    final autoSync = WebDavAutoSyncScope.of(context);
    if (!enabled) {
      _updateState(() => _busy = true);
      try {
        await autoSync.setEnabled(false);
        if (mounted) {
          _showMessage(
            context.l10n.text('自动同步已关闭'),
            severity: CoveFeedbackSeverity.success,
          );
        }
      } on Object {
        if (mounted) {
          _showMessage(
            context.l10n.text('无法保存自动同步设置'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      } finally {
        if (mounted) _updateState(() => _busy = false);
      }
      return;
    }
    final result = await _run<WebDavSyncResult?>(_performInteractiveSync);
    if (result == null || !mounted) return;
    if (result.status == WebDavSyncStatus.synchronized ||
        result.status == WebDavSyncStatus.unchanged) {
      try {
        await autoSync.setEnabled(true);
        if (mounted) {
          _showMessage(
            context.l10n.text('自动同步已开启'),
            severity: CoveFeedbackSeverity.success,
          );
        }
      } on Object {
        if (mounted) {
          _showMessage(
            context.l10n.text('无法保存自动同步设置'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
      return;
    }
    if (result.status == WebDavSyncStatus.localChangesPreserved && mounted) {
      _showMessage(
        context.l10n.text('偏好发生变化，请再次开启自动同步'),
        severity: CoveFeedbackSeverity.info,
      );
    }
  }
}
