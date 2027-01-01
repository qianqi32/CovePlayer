import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_settings.dart';
import '../../app/cove_feedback.dart';
import '../../core/mcp/mcp_controller.dart';

class McpSettingsPage extends StatelessWidget {
  const McpSettingsPage({super.key});
  Future<void> _port(BuildContext context, McpController c) async {
    var value = c.config.port.toString();
    final port = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('监听端口'),
        content: TextFormField(
          initialValue: value,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 5,
          decoration: const InputDecoration(hintText: '1024–65535'),
          onChanged: (v) => value = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, int.tryParse(value) ?? 0),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (port != null) await c.apply(c.config.update(port: port));
  }

  Future<void> _copy(BuildContext context, bool json) async {
    try {
      await McpController.shared.copy(json);
      if (context.mounted) showCoveFeedback(context, '已复制，内容包含密钥，请勿分享');
    } on Object {
      if (context.mounted) showCoveFeedback(context, '复制失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = McpController.shared;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final settings = c.config;
        return CoveSettingsPage(
          title: 'MCP 远程控制',
          children: [
            _service(context, c),
            if (c.running)
              CoveSettingsSection(
                title: '连接客户端',
                children: [
                  CoveSettingsTile(
                    icon: Icons.link,
                    title: '本机地址',
                    subtitle: c.localUrl,
                    onTap: () =>
                        Clipboard.setData(ClipboardData(text: c.localUrl)),
                  ),
                  for (final ip in c.addresses)
                    CoveSettingsTile(
                      icon: Icons.wifi,
                      title: '局域网地址',
                      subtitle: 'http://$ip:${settings.port}/mcp',
                      onTap: () => Clipboard.setData(
                        ClipboardData(text: 'http://$ip:${settings.port}/mcp'),
                      ),
                    ),
                  CoveSettingsTile(
                    icon: Icons.key,
                    title: '复制 Bearer 密钥',
                    subtitle: c.masked,
                    onTap: () => _copy(context, false),
                  ),
                  CoveSettingsTile(
                    icon: Icons.copy,
                    title: '复制 MCP 配置 JSON',
                    subtitle: c.url,
                    onTap: () => _copy(context, true),
                  ),
                  CoveSettingsTile(
                    icon: Icons.refresh,
                    title: '重置密钥',
                    subtitle: '重置后原客户端需要重新配置',
                    onTap: () => c.apply(settings, reset: true),
                  ),
                ],
              ),
            CoveSettingsSection(
              title: '最近调用',
              children: [
                CoveSettingsTile(
                  icon: Icons.clear_all,
                  title: '清空记录',
                  subtitle: '仅在内存保留最近 30 条',
                  onTap: c.clear,
                ),
                for (final e in c.audit)
                  CoveSettingsTile(
                    icon: e.success
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    title: e.name,
                    subtitle:
                        '${e.time.toString().split('.').first} · ${e.ip} · ${e.ms} ms',
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _service(BuildContext context, McpController c) {
    final settings = c.config;
    return CoveSettingsSection(
      title: '服务',
      children: [
        CoveSettingsSwitchTile(
          icon: Icons.hub_outlined,
          title: '启用 MCP',
          subtitle: c.error ?? (c.running ? '运行中' : '未运行'),
          value: settings.enabled,
          enabled: !c.busy,
          onChanged: (v) => c.apply(settings.update(enabled: v)),
        ),
        CoveSettingsTile(
          icon: Icons.numbers,
          title: '监听端口',
          subtitle: settings.port.toString(),
          enabled: !c.busy,
          onTap: () => _port(context, c),
        ),
        CoveSettingsSwitchTile(
          icon: Icons.lan_outlined,
          title: '允许局域网设备连接',
          subtitle: 'HTTP 未加密。仅在可信网络开启，持有密钥的设备可以读取媒体和观看记录。',
          value: settings.allowLan,
          enabled: !c.busy,
          onChanged: (v) => c.apply(settings.update(allowLan: v)),
        ),
        CoveSettingsSwitchTile(
          icon: Icons.play_circle_outline,
          title: '允许播放控制与状态修改',
          subtitle: '允许启动、切换和停止播放，以及更改已看与收藏状态',
          value: settings.allowPlaybackControl,
          enabled: !c.busy,
          onChanged: (v) => c.apply(settings.update(control: v)),
        ),
      ],
    );
  }
}
