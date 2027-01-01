part of 'webdav_backup_page.dart';

extension _WebdavRestoreActions on _WebDavBackupPageState {
  Future<void> _restore() async {
    final l10n = context.l10n;
    final preflight = await _run((configuration) async {
      final backup = await _service.download(configuration);
      if (!mounted) return null;
      final encrypted = _service.isEncryptedBackup(backup);
      final decoded = await _decodeRemoteBackup(backup, configuration);
      if (decoded == null) return null;
      return _service.preflightRestore(
        decoded,
        preferences: widget.preferences,
        wasEncrypted: encrypted,
        validateServerPlaybackHistory:
            ServerPlaybackHistoryStore.validateServerPlaybackHistoryBackup,
      );
    });
    if (preflight == null || !mounted) return;

    await _applyRestorePreflight(preflight, l10n);
  }

  Future<void> _restoreHistory() async {
    final l10n = context.l10n;
    final versions = await _run(
      (configuration) => _service.listBackupVersions(configuration),
    );
    if (versions == null || !mounted) return;
    if (versions.isEmpty) {
      _showMessage(l10n.text('没有可用历史备份'));
      return;
    }
    final selected = await showCoveChoiceDialog<WebDavBackupVersion>(
      context,
      title: l10n.text('选择历史备份'),
      subtitle: l10n.text('选择后将校验备份内容。'),
      value: versions.first,
      presentation: CoveChoicePresentation.adaptiveSheet,
      choices: [
        for (final version in versions)
          CoveChoiceOption(
            value: version,
            label: version.isLatest
                ? l10n.text('最新备份')
                : _backupCreatedAtLabel(version.createdAt!),
            description: version.fileName,
            icon: version.isLatest
                ? Icons.cloud_done_outlined
                : Icons.history_rounded,
          ),
      ],
    );
    if (selected == null || !mounted) return;
    final preflight = await _run((configuration) async {
      final backup = await _service.downloadVersion(configuration, selected);
      if (!mounted) return null;
      final encrypted = _service.isEncryptedBackup(backup);
      final decoded = await _decodeRemoteBackup(backup, configuration);
      if (decoded == null) return null;
      return _service.preflightRestore(
        decoded,
        preferences: widget.preferences,
        wasEncrypted: encrypted,
        validateServerPlaybackHistory:
            ServerPlaybackHistoryStore.validateServerPlaybackHistoryBackup,
      );
    });
    if (preflight == null || !mounted) return;
    await _applyRestorePreflight(preflight, l10n);
  }

  Future<void> _applyRestorePreflight(
    WebDavRestorePreflight preflight,
    CoveLocalizations l10n,
  ) async {
    final hasSessions = preflight.includesLoginSessions;
    final restored = [
      if (preflight.hasPreferences) '应用偏好',
      if (hasSessions) '服务器会话',
      if (preflight.serverPlaybackHistory != null) '服务器观看记录',
      if (preflight.proxyRoutes != null) '网络代理（含认证凭据）',
      if (preflight.aiSubtitleService != null) 'AI 字幕服务（含 API 密钥）',
      if (preflight.traktAccount != null) 'Trakt 授权与关注（旧令牌可能失效）',
    ].join('、');
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: l10n.text('确认恢复'),
      message: '将恢复：$restored。未包含的内容保持不变；字体文件和应用图标需在目标设备重新设置。该操作完成后无法从应用内撤销。',
      confirmLabel: l10n.text('恢复'),
      icon: Icons.restore_rounded,
    );
    if (!confirmed || !mounted) return;

    _updateState(() => _busy = true);
    late final Map<String, Object?> previousPreferences;
    final previousProxyRoutes = widget.preferences
        .exportProxyRoutesBackupJson();
    final previousAiSubtitle = widget.preferences.exportAiSubtitleBackupJson();
    if (hasSessions &&
        widget.sessionController.spaceLocked &&
        widget.sessionController.hasPrivateServers) {
      _updateState(() => _busy = false);
      showCoveFeedback(context, '请先解锁隐藏空间再恢复服务器');
      return;
    }
    final previousServers = List<Server>.of(widget.sessionController.servers);
    final previousActiveServerId = widget.sessionController.activeServer?.id;
    Map<String, Object?>? previousHistory;
    Map<String, Object?>? previousTrakt;
    var preferencesChanged = false;
    var sessionsChanged = false;
    var historyChanged = false;
    var proxyChanged = false;
    var aiSubtitleChanged = false;
    var traktChanged = false;
    try {
      if (preflight.traktAccount != null) {
        previousTrakt = await widget.preferences.trakt.exportBackupJson();
      }
      if (preflight.serverPlaybackHistory != null) {
        previousHistory = await LocalMediaStateStore.shared
            .exportServerPlaybackHistory();
      }
      if (preflight.hasPreferences) {
        await widget.preferences.catalogs?.refresh();
        if (!mounted) return;
        previousPreferences = widget.preferences.toBackupJson();
        preferencesChanged = true;
        try {
          await widget.preferences.restoreSelectedBackupJson(
            preflight.preferences,
          );
        } on CatalogChangedDuringSync {
          // 目录冲突发生在写入前，保留同步期间的本地更改。
          preferencesChanged = false;
          rethrow;
        }
      }
      if (preflight.proxyRoutes != null) {
        proxyChanged = true;
        await widget.preferences.restoreProxyRoutesBackupJson(
          preflight.proxyRoutes!,
        );
      }
      if (preflight.aiSubtitleService != null) {
        aiSubtitleChanged = true;
        await widget.preferences.restoreAiSubtitleBackupJson(
          preflight.aiSubtitleService!,
        );
      }
      if (hasSessions) {
        sessionsChanged = true;
        await widget.sessionController.restoreServers(
          preflight.servers,
          activeServerId: previousActiveServerId,
        );
      }
      if (preflight.traktAccount != null) {
        traktChanged = true;
        await widget.preferences.trakt.restoreBackupJson(
          preflight.traktAccount!,
        );
      }
      if (preflight.serverPlaybackHistory != null) {
        historyChanged = true;
        await LocalMediaStateStore.shared.restoreServerPlaybackHistory(
          preflight.serverPlaybackHistory,
        );
      }
      if (!mounted) return;
      _showMessage(l10n.text('备份已恢复'), severity: CoveFeedbackSeverity.success);
    } catch (_) {
      var rollbackSucceeded = true;
      if (historyChanged && previousHistory != null) {
        try {
          await LocalMediaStateStore.shared.restoreServerPlaybackHistory(
            previousHistory,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (traktChanged && previousTrakt != null) {
        try {
          await widget.preferences.trakt.restoreBackupJson(previousTrakt);
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (sessionsChanged) {
        try {
          await widget.sessionController.restoreServers(
            previousServers,
            activeServerId: previousActiveServerId,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (preferencesChanged) {
        try {
          await widget.preferences.restoreBackupJson(previousPreferences);
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (aiSubtitleChanged) {
        try {
          await widget.preferences.restoreAiSubtitleBackupJson(
            previousAiSubtitle,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (proxyChanged) {
        try {
          await widget.preferences.restoreProxyRoutesBackupJson(
            previousProxyRoutes,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (mounted) {
        _showMessage(
          l10n.text(
            rollbackSucceeded ? '恢复失败，原数据已保留' : '恢复失败，部分原数据未能回滚，请检查当前配置',
          ),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) _updateState(() => _busy = false);
    }
  }

  Future<void> _copyLocalPreferences() async {
    _updateState(() => _busy = true);
    try {
      await widget.preferences.catalogs?.refresh();
      await Clipboard.setData(
        ClipboardData(
          text: _service.buildLocalConfigurationExport(
            preferences: widget.preferences,
          ),
        ),
      );
      if (mounted) {
        _showMessage(
          context.l10n.text('本地偏好已复制'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        _showMessage(
          context.l10n.text('无法访问剪贴板'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) _updateState(() => _busy = false);
    }
  }

  Future<void> _exportLocalPreferences() async {
    final l10n = context.l10n;
    _updateState(() => _busy = true);
    try {
      final fileName =
          'CovePlayer-preferences-${DateTime.now().millisecondsSinceEpoch}.json';
      await widget.preferences.catalogs?.refresh();
      final payload = _service.buildLocalConfigurationExport(
        preferences: widget.preferences,
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        final status =
            await const MethodChannel(CovePlatformChannels.documentExport)
                .invokeMethod<String>('exportJson', {
                  'fileName': fileName,
                  'content': payload,
                });
        if (status == 'cancelled') {
          if (mounted) _showMessage(l10n.text('已取消导出本地偏好'));
          return;
        }
        if (status != 'saved') throw StateError('Local backup export failed.');
      } else {
        final location = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [_localConfigurationTypeGroup],
        );
        if (location == null) {
          if (mounted) _showMessage(l10n.text('已取消导出本地偏好'));
          return;
        }
        await XFile.fromData(
          utf8.encode(payload),
          mimeType: 'application/json',
          name: fileName,
        ).saveTo(location.path);
      }
      if (mounted) {
        _showMessage(
          l10n.text('本地偏好已导出'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        _showMessage(
          l10n.text('导出本地偏好失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) _updateState(() => _busy = false);
    }
  }

  Future<void> _restoreLocalPreferences() async {
    await _restoreLocalPreferencesPayload(() async {
      final payload = await Clipboard.getData(Clipboard.kTextPlain);
      final value = payload?.text;
      if (value == null || value.trim().isEmpty) {
        throw const WebDavBackupException('剪贴板中没有可导入的本地偏好');
      }
      return value;
    });
  }

  Future<void> _restoreLocalPreferencesFromFile() async {
    await _restoreLocalPreferencesPayload(() async {
      final file = await openFile(
        acceptedTypeGroups: const [_localConfigurationTypeGroup],
      );
      if (file == null) return null;
      if (await file.length() >
          WebDavBackupService.localConfigurationMaxBytes) {
        throw const WebDavBackupException('本地配置文件过大');
      }
      return readXFileText(file);
    });
  }

  Future<void> _restoreLocalPreferencesPayload(
    Future<String?> Function() readPayload,
  ) async {
    _updateState(() => _busy = true);
    late final WebDavRestorePreflight preflight;
    try {
      final value = await readPayload();
      if (value == null) return;
      preflight = _service.preflightLocalConfigurationImport(
        value,
        preferences: widget.preferences,
      );
    } on WebDavBackupException catch (error) {
      if (mounted) {
        _showMessage(
          _localizedBackupError(context.l10n, error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    } on Object {
      if (mounted) {
        _showMessage(
          context.l10n.text('无法读取本地备份'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    } finally {
      if (mounted) _updateState(() => _busy = false);
    }
    if (!mounted) return;

    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('确认导入偏好'),
      message: context.l10n.format(
        '将恢复创建于 {date} 的外观、显示和播放偏好。登录会话不会导入；字体文件和应用图标需在目标设备重新设置。',
        {'date': _backupCreatedAtLabel(preflight.createdAt)},
      ),
      confirmLabel: context.l10n.text('导入偏好'),
      icon: Icons.content_paste_rounded,
    );
    if (!confirmed || !mounted) return;

    _updateState(() => _busy = true);
    try {
      await widget.preferences.catalogs?.refresh();
      if (!mounted) return;
      await widget.preferences.restoreBackupJson({
        ...preflight.preferences,
        'danmakuSeasonOffsets': widget.preferences
            .toBackupJson()['danmakuSeasonOffsets'],
      });
      if (mounted) {
        _showMessage(
          context.l10n.text('本地偏好已导入'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          context.l10n.text('导入偏好失败，请重试'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) _updateState(() => _busy = false);
    }
  }
}
