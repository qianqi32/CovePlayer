import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:flutter/services.dart';

import '../../app/cove_settings.dart';
import '../../app/cove_feedback.dart';
import '../../core/mcp/mcp_controller.dart';

class McpSettingsPage extends StatefulWidget {
  const McpSettingsPage({super.key});
  @override
  State<McpSettingsPage> createState() => _McpSettingsState();
}

class _McpSettingsState extends State<McpSettingsPage> {
  bool advanced = false, history = false;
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

  Future<void> _network(McpController c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('配置使用的网络'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('自动（优先 Wi-Fi）'),
          ),
          for (final net in c.networks)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, net.name),
              child: Text('${net.label} · ${net.name}\n${net.ip}'),
            ),
        ],
      ),
    );
    if (name != null && name != c.config.network) {
      await c.apply(c.config.update(network: name));
    }
  }

  Future<void> _qr(McpController c) async {
    Timer? timer;
    try {
      await showDialog<void>(
        context: context,
        builder: (context) {
          timer ??= Timer(const Duration(seconds: 60), () {
            if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
              Navigator.pop(context);
            }
          });
          return AlertDialog(
            title: const Text('扫码获取 MCP 配置'),
            scrollable: true,
            content: ListenableBuilder(
              listenable: c,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (c.running && c.selected != null)
                    QrImageView(
                      data: c.clientConfig,
                      size: 248,
                      backgroundColor: Colors.white,
                      semanticsLabel: 'MCP 配置二维码',
                    )
                  else
                    const Text('局域网地址不可用'),
                  const SizedBox(height: 12),
                  const Text('含访问密钥，仅供可信设备扫描。60 秒后关闭，密钥仍然有效。'),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      );
    } finally {
      timer?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = McpController.shared;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final settings = c.config;
        final scope = settings.allowLan ? '可信局域网内' : '本机';
        final permission = !settings.allowPlaybackControl
            ? '只读查询'
            : settings.allowWatchUpdates
            ? '查询、控播和修改已看与收藏'
            : '查询媒体并控制播放';
        final net = c.selected;
        return CoveSettingsPage(
          title: 'MCP 远程控制',
          children: [
            CoveSettingsSection(
              description:
                  '$scope持有密钥的客户端可$permission。${settings.allowLan ? "请仅在可信网络使用，HTTP 未加密。" : ""}',
              children: [
                CoveSettingsSwitchTile(
                  icon: Icons.hub_outlined,
                  title: '启用 MCP',
                  subtitle:
                      c.error ?? (c.running ? '运行中 · $permission' : '未运行'),
                  value: settings.enabled,
                  enabled: !c.busy,
                  onChanged: (v) => c.apply(settings.update(enabled: v)),
                ),
              ],
            ),
            if (c.running && !c.busy && (!settings.allowLan || net != null))
              CoveSettingsSection(
                title: '连接客户端',
                children: [
                  CoveSettingsTile(
                    icon: Icons.copy,
                    title: '一键复制 MCP 配置',
                    subtitle: '包含地址和访问密钥，可直接粘贴到客户端',
                    onTap: () => _copy(context, true),
                  ),
                  if (net != null)
                    CoveSettingsTile(
                      icon: Icons.qr_code_2,
                      title: '展示配对二维码',
                      onTap: () => _qr(c),
                    ),
                  CoveSettingsTile(
                    icon: Icons.link,
                    title: '${net?.label ?? "本机"} · 复制地址',
                    subtitle: c.url,
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: c.url));
                      if (context.mounted) showCoveFeedback(context, '地址已复制');
                    },
                  ),
                ],
              ),
            CoveSettingsSection(
              children: [
                CoveSettingsTile(
                  icon: Icons.tune,
                  title: '高级设置',
                  trailing: Icon(
                    advanced ? Icons.expand_less : Icons.expand_more,
                  ),
                  onTap: () => setState(() => advanced = !advanced),
                ),
                if (advanced) ..._advanced(c),
              ],
            ),
            _history(c),
          ],
        );
      },
    );
  }

  Widget _history(McpController c) => CoveSettingsSection(
    children: [
      CoveSettingsTile(
        icon: Icons.history,
        title: '最近调用记录',
        subtitle: '仅在内存保留最近 30 条',
        trailing: Icon(history ? Icons.expand_less : Icons.expand_more),
        onTap: () => setState(() => history = !history),
      ),
      if (history) ...[
        CoveSettingsTile(
          icon: Icons.clear_all,
          title: '清空记录',
          enabled: c.audit.isNotEmpty,
          onTap: c.clear,
        ),
        for (final e in c.audit)
          CoveSettingsTile(
            icon: e.success ? Icons.check_circle_outline : Icons.error_outline,
            title: e.name,
            subtitle:
                '${e.time.toString().split('.').first} · ${e.ip} · ${e.ms} ms',
          ),
      ],
    ],
  );

  List<Widget> _advanced(McpController c) {
    final settings = c.config;
    return [
      CoveSettingsSwitchTile(
        icon: Icons.computer,
        title: '仅允许本机访问',
        value: !settings.allowLan,
        enabled: !c.busy,
        onChanged: (v) => c.apply(settings.update(allowLan: !v)),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.visibility_outlined,
        title: '只读模式',
        subtitle: '仅提供查询工具',
        value: !settings.allowPlaybackControl,
        enabled: !c.busy,
        onChanged: (v) => c.apply(settings.update(control: !v)),
      ),
      CoveSettingsSwitchTile(
        icon: Icons.favorite_border,
        title: '允许修改已看和收藏',
        value: settings.allowPlaybackControl && settings.allowWatchUpdates,
        enabled: !c.busy && settings.allowPlaybackControl,
        onChanged: (v) => c.apply(settings.update(watch: v)),
      ),
      CoveSettingsTile(
        icon: Icons.numbers,
        title: '监听端口',
        subtitle: settings.port.toString(),
        enabled: !c.busy,
        onTap: () => _port(context, c),
      ),
      if (settings.allowLan && c.running) ...[
        CoveSettingsTile(
          icon: Icons.wifi,
          title: '网络接口',
          subtitle: settings.network.isEmpty
              ? '自动（优先 Wi-Fi）'
              : settings.network,
          enabled: !c.busy,
          onTap: () => _network(c),
        ),
        CoveSettingsTile(
          icon: Icons.link,
          title: '本机地址',
          subtitle: c.localUrl,
          onTap: () => Clipboard.setData(ClipboardData(text: c.localUrl)),
        ),
      ],
      if (c.running) ...[
        CoveSettingsTile(
          icon: Icons.key,
          title: '复制 Bearer 密钥',
          subtitle: c.masked,
          onTap: () => _copy(context, false),
        ),
        CoveSettingsTile(
          icon: Icons.refresh,
          title: '重置密钥',
          subtitle: '重置后原客户端需要重新配置',
          enabled: !c.busy,
          onTap: () => c.apply(settings, reset: true),
        ),
      ],
    ];
  }
}
