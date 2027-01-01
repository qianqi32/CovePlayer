part of 'home_page.dart';

extension _HomeSettingsServices on _SettingsTabState {
  void _openMcp(BuildContext context) => Navigator.of(context).push(
    covePageRoute<void>(
      preferences: preferences,
      builder: (_) => const McpSettingsPage(),
    ),
  );

  void _openWebhooks(BuildContext context) => Navigator.of(context).push(
    covePageRoute<void>(
      preferences: preferences,
      builder: (_) => const SubscriptionWebhookSettingsPage(),
    ),
  );
  List<Widget> _syncTiles(BuildContext context) => [
    if (McpController.supported)
      CoveSettingsTile(
        icon: Icons.hub_outlined,
        title: 'MCP 远程控制（Agent）',
        subtitle: '客户端连接、权限和调用记录',
        onTap: () => _openMcp(context),
      ),
    CoveSettingsTile(
      title: '订阅 Webhook',
      icon: Icons.webhook,
      onTap: () => _openWebhooks(context),
    ),
    CoveSettingsTile(
      title: 'MoviePilot',
      icon: CupertinoIcons.bookmark_fill,
      onTap: () => Navigator.of(context).push(
        covePageRoute<void>(
          preferences: preferences,
          builder: (_) => const MoviePilotSettingsPage(),
        ),
      ),
    ),
    CoveSettingsTile(
      icon: Icons.translate_outlined,
      title: 'AI 翻译',
      subtitle: preferences.hasAiSubtitleApiKey ? '翻译服务已配置' : '翻译服务未配置',
      onTap: () => _openAiSubtitleSettings(context),
    ),
    CoveSettingsTile(
      icon: Icons.movie_filter_outlined,
      title: 'TMDB',
      subtitle: '资料服务密钥与连接',
      onTap: () => _openTmdbSettings(context),
    ),
    if (!isWindowsDesktop)
      CoveSettingsTile(
        icon: Icons.sync_alt_outlined,
        title: '同步',
        onTap: () => Navigator.of(context).push(
          covePageRoute<void>(
            preferences: preferences,
            builder: (_) => SyncSettingsPage(preferences: preferences),
          ),
        ),
      ),
  ];

  void _openTmdbSettings(BuildContext context) {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: preferences,
        builder: (_) => TmdbSettingsPage(preferences: preferences),
      ),
    );
  }

  void _openAiSubtitleSettings(BuildContext context) {
    Navigator.of(context).push(
      covePageRoute<void>(
        preferences: preferences,
        builder: (_) => AiSubtitleSettingsPage(preferences: preferences),
      ),
    );
  }

  List<Widget> _privacyTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.visibility_off_outlined,
      title: '临时无痕播放',
      subtitle: '新打开的播放会话暂停记录进度、观影统计及追剧上报，重启后关闭。服务器仍可能记录访问。',
      value: preferences.privatePlayback,
      onChanged: preferences.setPrivatePlayback,
    ),
    if (sessionController.lockEnabled && !sessionController.spaceLocked)
      CoveSettingsTile(
        icon: Icons.lock_clock_outlined,
        title: '立即锁定隐藏空间',
        onTap: () => sessionController.lockSpace(),
      ),
    CoveSettingsSwitchTile(
      icon: CupertinoIcons.eye,
      title: '显示隐藏服务器',
      value: !sessionController.spaceLocked && preferences.showPrivateServers,
      onChanged: (show) async {
        if (show &&
            sessionController.spaceLocked &&
            !await PrivateSpaceControls(context, sessionController).verify()) {
          return;
        }
        await preferences.setShowPrivateServers(show);
      },
    ),
    CoveSettingsSwitchTile(
      icon: Icons.lock_outline,
      title: '隐藏空间锁定',
      subtitle: sessionController.deviceLockSupported
          ? '使用系统生物识别或锁屏密码，未设置锁屏时使用应用 PIN'
          : '使用应用 PIN 解锁',
      value: sessionController.lockEnabled,
      onChanged: (v) async {
        final controls = PrivateSpaceControls(context, sessionController);
        if (v) {
          await controls.verify(setup: true);
        } else if (await controls.verify()) {
          await sessionController.disableSpaceLock();
        }
      },
    ),
    if (sessionController.lockEnabled)
      CoveSettingsTile(
        icon: Icons.timer_outlined,
        title: '自动锁定',
        value: sessionController.immediateLock ? '立即' : '1 分钟',
        onTap: () =>
            PrivateSpaceControls(context, sessionController).configure(),
      ),
    if (sessionController.spaceLocked)
      CoveSettingsTile(
        icon: Icons.lock_open,
        title: '解锁隐藏空间',
        onTap: () async {
          if (await PrivateSpaceControls(context, sessionController).verify()) {
            await preferences.setShowPrivateServers(true);
          }
        },
      ),
  ];

  List<Widget> _dataTiles(BuildContext context) => [
    ..._privacyTiles(context),
    if (!isWindowsDesktop) ...downloadSettingsTiles(context, preferences),
  ];

  List<Widget> _backupTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.backup_outlined,
      title: context.l10n.text('备份'),
      subtitle: context.l10n.text('WebDAV 备份、恢复范围与会话授权'),
      onTap: () => Navigator.of(context).push(
        covePageRoute<void>(
          preferences: preferences,
          builder: (_) => WebDavBackupPage(
            preferences: preferences,
            sessionController: sessionController,
          ),
        ),
      ),
    ),
  ];

  List<Widget> _aboutTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.info_outline,
      title: context.l10n.text('关于 CovePlayer'),
      subtitle: context.l10n.text('版本、开源项目与应用说明'),
      onTap: () => Navigator.of(context).push(
        covePageRoute<void>(
          preferences: preferences,
          builder: (_) => AboutPage(
            preferences: preferences,
            sessionController: sessionController,
          ),
        ),
      ),
    ),
  ];

  List<Widget> _diagnosticsTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.network_check,
      title: '连接诊断',
      onTap: () => Navigator.of(context).push(
        covePageRoute<void>(
          preferences: preferences,
          builder: (_) =>
              NetworkDiagnosticsPage(sessionController: sessionController),
        ),
      ),
    ),
    CoveSettingsTile(
      icon: Icons.article_outlined,
      title: '日志',
      onTap: () => _openDiagnostics(context),
    ),
  ];
}
