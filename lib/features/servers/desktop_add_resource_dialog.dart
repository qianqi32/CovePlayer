part of 'login_page.dart';

extension _DesktopAddResourceDialog on _LoginPageState {
  Widget _group(List<Widget> fields) => CoveDesktopSurface(
    radius: 14,
    padding: const EdgeInsets.all(12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: fields,
    ),
  );
  Widget _desktopDialog({required String title, required Widget body}) =>
      CoveDesktopDialog(
        constraints: const BoxConstraints(maxWidth: 680),
        title: Text(title),
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 196,
              child: SingleChildScrollView(
                child: Column(
                  spacing: 5,
                  children: [
                    for (final kind in ServerKind.values)
                      ListTile(
                        key: ValueKey('desktop-source-${kind.name}'),
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: ServerKindIcon(kind, size: 24),
                        title: Text(kind.label),
                        selected: _kind == kind,
                        selectedTileColor: desktopSoftFill(context),
                        onTap: _busy || _editing ? null : () => _pickKind(kind),
                      ),
                    if (!_editing && widget.onFileSource != null) ...[
                      const Divider(),
                      for (final (name, icon) in [
                        ('WebDAV', Icons.cloud_outlined),
                        ('SMB', Icons.lan_outlined),
                        ('本地文件夹', Icons.folder_outlined),
                      ])
                        ListTile(
                          dense: true,
                          leading: Icon(icon, size: 21),
                          title: Text(name),
                          onTap: _busy
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  widget.onFileSource!(name);
                                },
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _kind == ServerKind.plex
                  ? body
                  : SingleChildScrollView(child: body),
            ),
          ],
        ),
        actions: [
          if (_kind != ServerKind.plex)
            Row(
              spacing: 10,
              children: [
                CoveDesktopPill(
                  onPressed: _busy ? null : _testConnection,
                  child: Text(_testingConnection ? '正在测试…' : '测试连接'),
                ),
                const Spacer(),
                CoveDesktopPill(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                CoveDesktopPill(
                  selected: true,
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _submitting
                        ? '正在保存…'
                        : _editing
                        ? '保存'
                        : '连接并保存',
                  ),
                ),
              ],
            ),
        ],
      );
}

class _DesktopServerProxy extends StatelessWidget {
  const _DesktopServerProxy({required this.preferences});
  final AppPreferences preferences;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) {
      const service = CoveNetworkService.mediaServer;
      final route = preferences.proxyRoute(service);
      final custom =
          route.mode == CoveProxyMode.http ||
          route.mode == CoveProxyMode.socks5;
      return Row(
        children: [
          Expanded(
            child: Text(
              custom ? '媒体服务器代理 · 已自定义，请在网络设置中管理' : '使用系统代理（所有媒体服务器）',
            ),
          ),
          CoveDesktopSwitch(
            checked: route.mode != CoveProxyMode.direct,
            onChanged: custom
                ? null
                : (enabled) async {
                    try {
                      await preferences.setProxyRoute(
                        service,
                        CoveProxyRoute(
                          mode: enabled
                              ? CoveProxyMode.system
                              : CoveProxyMode.direct,
                        ),
                      );
                    } catch (_) {
                      if (context.mounted) {
                        showCoveFeedback(
                          context,
                          '保存代理配置失败',
                          severity: CoveFeedbackSeverity.error,
                        );
                      }
                    }
                  },
          ),
        ],
      );
    },
  );
}
