part of 'home_page.dart';

extension _HomeSettingsNetwork on _SettingsTabState {
  List<Widget> _networkTiles(BuildContext context) => [
    ..._bitrateTiles(context),
    ..._proxyTiles(context),
  ];

  List<Widget> _bitrateTiles(BuildContext context) => [
    CoveSettingsTile(
      icon: Icons.wifi_outlined,
      title: context.l10n.text('Wi-Fi 最大码率'),
      subtitle: context.l10n.text(
        _maxBitrateLabel(preferences.wifiMaxBitrateMbps),
      ),
      onTap: () => _showMaxBitratePicker(context, preferences, wifi: true),
    ),
    if (!isWindowsDesktop)
      CoveSettingsTile(
        icon: Icons.network_cell_outlined,
        title: context.l10n.text('移动网络最大码率'),
        subtitle: context.l10n.text(
          _maxBitrateLabel(preferences.mobileMaxBitrateMbps),
        ),
        onTap: () => _showMaxBitratePicker(context, preferences, wifi: false),
      ),
  ];

  List<Widget> _proxyTiles(BuildContext context) => [
    for (final service in CoveNetworkService.values)
      CoveSettingsTile(
        icon: _proxyServiceIcon(service),
        title: context.l10n.text(_proxyServiceLabel(service)),
        subtitle: _proxyRouteLabel(preferences.proxyRoute(service)),
        onTap: () => _editProxyRoute(context, service),
      ),
    if (!kIsWeb)
      CoveSettingsTile(
        icon: Icons.network_check_outlined,
        title: context.l10n.text('测试代理'),
        description: context.l10n.text('检查已保存代理能否访问指定地址'),
        onTap: () => _testProxyRoute(context),
      ),
  ];

  Future<void> _testProxyRoute(BuildContext context) async {
    final available = CoveNetworkService.values
        .where(
          (service) =>
              preferences.proxyRoute(service).mode == CoveProxyMode.http ||
              preferences.proxyRoute(service).mode == CoveProxyMode.socks5,
        )
        .toList();
    if (available.isEmpty) {
      showCoveFeedback(context, '请先为至少一项服务配置代理');
      return;
    }
    final service = await showCoveChoiceDialog<CoveNetworkService>(
      context,
      title: '选择要检查的路由',
      value: available.first,
      choices: [
        for (final item in available)
          CoveChoiceOption(
            value: item,
            label: _proxyServiceLabel(item),
            description: _proxyRouteLabel(preferences.proxyRoute(item)),
          ),
      ],
    );
    if (service == null || !context.mounted) return;
    final target = TextEditingController();
    try {
      final uri = await showCoveDialog<Uri>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('测试目标'),
          content: CoveTextField(
            controller: target,
            label: 'HTTP(S) 地址',
            placeholder: 'https://example.com/',
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: '测试',
              tone: CoveButtonTone.filled,
              onPressed: () {
                final uri = Uri.tryParse(target.text.trim());
                if (uri == null ||
                    (uri.scheme != 'http' && uri.scheme != 'https') ||
                    uri.host.isEmpty ||
                    uri.userInfo.isNotEmpty) {
                  showCoveFeedback(
                    dialogContext,
                    '请输入不含账号密码的完整 HTTP(S) 地址',
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, uri);
              },
            ),
          ],
        ),
      );
      if (uri == null || !context.mounted) return;
      final route = preferences.proxyRoute(service);
      if (route.shouldBypass(uri)) {
        showCoveFeedback(context, '此地址按当前规则直连，无法用于测试代理路由');
        return;
      }
      final client = CoveNetworkSecurity.createClient(service: service);
      try {
        final response = await client
            .send(http.Request('HEAD', uri)..followRedirects = false)
            .timeout(const Duration(seconds: 15));
        await response.stream.drain<void>().timeout(
          const Duration(seconds: 15),
        );
        if (!context.mounted) return;
        showCoveFeedback(
          context,
          response.statusCode == 407
              ? '代理认证失败（HTTP 407）'
              : '已通过配置路由收到 HTTP ${response.statusCode} 响应',
          severity: response.statusCode == 407
              ? CoveFeedbackSeverity.error
              : CoveFeedbackSeverity.success,
        );
      } on Object {
        if (context.mounted) {
          showCoveFeedback(
            context,
            '代理路由请求失败，请检查地址、端口、认证和网络',
            severity: CoveFeedbackSeverity.error,
          );
        }
      } finally {
        client.close();
      }
    } finally {
      target.dispose();
    }
  }

  String _proxyServiceLabel(CoveNetworkService service) => switch (service) {
    CoveNetworkService.mediaServer => '媒体服务器路由',
    CoveNetworkService.webDav => 'WebDAV 路由',
    CoveNetworkService.metadata => '元数据服务路由',
    CoveNetworkService.danmaku => '弹幕服务路由',
    CoveNetworkService.updates => '更新检查路由',
    CoveNetworkService.trakt => 'Trakt 路由',
    CoveNetworkService.simkl => 'Simkl 路由',
    CoveNetworkService.wetrakr => 'WeTrakr 路由',
    CoveNetworkService.iconCatalog => '图标目录路由',
  };

  IconData _proxyServiceIcon(CoveNetworkService service) => switch (service) {
    CoveNetworkService.mediaServer => Icons.dns_outlined,
    CoveNetworkService.webDav => Icons.cloud_outlined,
    CoveNetworkService.metadata => Icons.manage_search_outlined,
    CoveNetworkService.danmaku => Icons.comment_outlined,
    CoveNetworkService.updates => Icons.system_update_alt_outlined,
    CoveNetworkService.trakt => Icons.sync_alt_outlined,
    CoveNetworkService.simkl => Icons.sync_alt_outlined,
    CoveNetworkService.wetrakr => Icons.sync_alt_outlined,
    CoveNetworkService.iconCatalog => Icons.image_search_outlined,
  };

  String _proxyRouteLabel(CoveProxyRoute route) => switch (route.mode) {
    CoveProxyMode.direct => '直连',
    CoveProxyMode.system => '使用系统代理',
    CoveProxyMode.http => 'HTTP ${route.host}:${route.port}',
    CoveProxyMode.socks5 => 'SOCKS5 ${route.host}:${route.port}',
  };

  Future<void> _editProxyRoute(
    BuildContext context,
    CoveNetworkService service,
  ) async {
    final current = preferences.proxyRoute(service);
    var mode = current.mode;
    final host = TextEditingController(text: current.host);
    final port = TextEditingController(
      text: current.port > 0 ? '${current.port}' : '',
    );
    final username = TextEditingController(text: current.username);
    final password = TextEditingController(text: current.password);
    final domains = TextEditingController(
      text: current.proxyDomains.join(', '),
    );
    var bypassLan = current.bypassLan;
    final useCupertinoControls =
        !isWindowsDesktop &&
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    final route = await showCoveDialog<CoveProxyRoute>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => CoveDialog(
          title: Text(context.l10n.text(_proxyServiceLabel(service))),
          content: SizedBox(
            width: 480,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .62,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (useCupertinoControls)
                      CoveSettingsChoiceTile<CoveProxyMode>(
                        icon: Icons.network_check_outlined,
                        title: context.l10n.text('路由方式'),
                        value: mode,
                        choices: [
                          CoveSettingsChoice(
                            value: CoveProxyMode.direct,
                            label: context.l10n.text('直连'),
                          ),
                          CoveSettingsChoice(
                            value: CoveProxyMode.system,
                            label: context.l10n.text('使用系统代理'),
                          ),
                          const CoveSettingsChoice(
                            value: CoveProxyMode.http,
                            label: 'HTTP 代理',
                          ),
                          if (!kIsWeb)
                            const CoveSettingsChoice(
                              value: CoveProxyMode.socks5,
                              label: 'SOCKS5 代理',
                            ),
                        ],
                        onSelected: (value) =>
                            setDialogState(() => mode = value),
                      )
                    else
                      DropdownButtonFormField<CoveProxyMode>(
                        initialValue: mode,
                        decoration: InputDecoration(
                          labelText: context.l10n.text('路由方式'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: CoveProxyMode.direct,
                            child: Text(context.l10n.text('直连')),
                          ),
                          DropdownMenuItem(
                            value: CoveProxyMode.system,
                            child: Text(context.l10n.text('使用系统代理')),
                          ),
                          const DropdownMenuItem(
                            value: CoveProxyMode.http,
                            child: Text('HTTP 代理'),
                          ),
                          if (!kIsWeb)
                            const DropdownMenuItem(
                              value: CoveProxyMode.socks5,
                              child: Text('SOCKS5 代理'),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => mode = value);
                          }
                        },
                      ),
                    if (mode == CoveProxyMode.http ||
                        mode == CoveProxyMode.socks5) ...[
                      const SizedBox(height: 14),
                      CoveTextField(
                        controller: host,
                        placeholder: context.l10n.text('代理主机，例如 192.168.1.2'),
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: port,
                        keyboardType: TextInputType.number,
                        placeholder: context.l10n.text('端口，例如 7890'),
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: username,
                        placeholder: context.l10n.text('用户名（可选）'),
                      ),
                      const SizedBox(height: 10),
                      CoveTextField(
                        controller: password,
                        obscureText: true,
                        placeholder: context.l10n.text('密码（可选）'),
                      ),
                      const SizedBox(height: 10),
                      if (mode == CoveProxyMode.socks5)
                        Text(
                          context.l10n.text(
                            'SOCKS5 用于应用请求及 Android 上的 EXO、MDK 视频流。',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                    if (mode != CoveProxyMode.direct) ...[
                      if (useCupertinoControls)
                        CoveSettingsSwitchTile(
                          icon: Icons.network_check_outlined,
                          title: context.l10n.text('局域网地址直连'),
                          value: bypassLan,
                          onChanged: (value) =>
                              setDialogState(() => bypassLan = value),
                        )
                      else
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(context.l10n.text('局域网地址直连')),
                          value: bypassLan,
                          onChanged: (value) =>
                              setDialogState(() => bypassLan = value),
                        ),
                      CoveTextField(
                        controller: domains,
                        label: context.l10n.text('仅这些域名走代理（可选）'),
                        placeholder: 'example.com, api.example.org',
                        helperText: context.l10n.text('逗号分隔；留空表示所有域名，包含子域名'),
                        maxLines: 2,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            CoveDialogAction(
              label: context.l10n.text('取消'),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: context.l10n.text('保存'),
              tone: CoveButtonTone.filled,
              onPressed: () {
                final parsedPort = int.tryParse(port.text.trim()) ?? 0;
                final proxyDomains = domains.text
                    .split(RegExp(r'[,\s]+'))
                    .where((domain) => domain.isNotEmpty)
                    .map((domain) => domain.toLowerCase())
                    .toSet()
                    .toList(growable: false);
                final value = CoveProxyRoute(
                  mode: mode,
                  host: host.text.trim(),
                  port: parsedPort,
                  username: username.text,
                  password: password.text,
                  bypassLan: bypassLan,
                  proxyDomains: proxyDomains,
                );
                if (!value.isConfigured) {
                  showCoveFeedback(
                    context,
                    context.l10n.text('请输入有效的代理主机、端口和域名'),
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
            ),
          ],
        ),
      ),
    );
    host.dispose();
    port.dispose();
    username.dispose();
    password.dispose();
    domains.dispose();
    if (route == null) return;
    await preferences.setProxyRoute(service, route);
  }
}
