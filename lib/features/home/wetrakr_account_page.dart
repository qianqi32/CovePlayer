import '../../app/cove_fluent.dart';
import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart' as fluent;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/wetrakr/wetrakr_service.dart';

class WeTrakrAccountPage extends StatefulWidget {
  const WeTrakrAccountPage({super.key, required this.wetrakr});
  final WeTrakrService wetrakr;
  @override
  State<WeTrakrAccountPage> createState() => _AccountState();
}

class _AccountState extends State<WeTrakrAccountPage> {
  WeTrakrService get service => widget.wetrakr;
  final keyField = TextEditingController();
  String? name, message;
  DeviceCode? code;
  Timer? timer;
  bool busy = false;
  bool revealKey = false;
  @override
  void initState() {
    super.initState();
    _run(() async {
      await service.load();
      if (!mounted) return;
      keyField.text = service.customClientId;
      if (service.connected) name = await service.accountName();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    code?.cancelled = true;
    keyField.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } catch (e) {
      message = e is WeTrakrError ? e.message : '操作失败，请检查网络或授权配置';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _device() async {
    final current = await service.deviceCode();
    if (!mounted) return;
    setState(() => code = current);
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    try {
      while (!current.cancelled) {
        final until = DateTime.now().add(current.interval);
        while (!current.cancelled &&
            DateTime.now().isBefore(until) &&
            DateTime.now().isBefore(current.expires)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        if (current.cancelled) return;
        if (await service.poll(current)) {
          name = await service.accountName();
          return;
        }
      }
    } finally {
      timer?.cancel();
      code = null;
    }
  }

  Future<void> _browser() async {
    final flow = WeTrakrPkce();
    final callback = await FlutterWebAuth2.authenticate(
      url: flow.authorize(service.clientId).toString(),
      callbackUrlScheme: 'coveplayer',
    );
    await service.exchange(flow, callback);
    name = await service.accountName();
  }

  Future<void> _logout() async {
    final yes = await showCoveDialog<bool>(
      context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('退出 WeTrakr？'),
        content: const Text('将清除本机授权和待同步记录。'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出登录'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await service.disconnect();
      name = null;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: service,
    builder: (context, _) {
      final current = code;
      final status = message ?? service.syncError;
      return CoveSettingsPage(
        title: 'WeTrakr',
        children: [
          if (service.connected)
            CoveSettingsSection(
              children: [
                CoveSettingsTile(
                  icon: CupertinoIcons.person_circle,
                  title: name ?? '已连接',
                  onTap: busy
                      ? null
                      : () => _run(() async {
                          name = await service.accountName();
                        }),
                ),
                CoveSettingsSwitchTile(
                  icon: CupertinoIcons.play_circle,
                  title: '同步播放进度与观影记录',
                  value: service.syncEnabled,
                  onChanged: (v) => _run(() => service.setSync(v)),
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.refresh,
                  title: '立即重试',
                  value: '待同步 ${service.pendingCount}',
                  onTap: busy ? null : () => _run(service.retryPending),
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.square_arrow_right,
                  title: '退出登录',
                  onTap: busy ? null : () => _run(_logout),
                ),
              ],
            )
          else if (current != null)
            CoveSettingsSection(
              title: '等待设备授权',
              children: [
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      current.userCode,
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                  ),
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.doc_on_doc,
                  title: '复制激活码',
                  value:
                      '${current.expires.difference(DateTime.now()).inSeconds.clamp(0, 99999)} 秒',
                  onTap: () async {
                    await Clipboard.setData(
                      ClipboardData(text: current.userCode),
                    );
                    if (mounted) setState(() => message = '已复制激活码');
                  },
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.compass,
                  title: '打开激活页',
                  onTap: () => launchUrl(
                    Uri.parse('https://wetrakr.com/activate'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.xmark,
                  title: '取消授权',
                  onTap: () {
                    current.cancelled = true;
                    setState(() => code = null);
                  },
                ),
              ],
            )
          else ...[
            CoveSettingsSection(
              title: '自定义 Client ID（API Key）',
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Platform.isWindows
                      ? fluent.TextBox(
                          controller: keyField,
                          enabled: !busy,
                          obscureText: !revealKey,
                          placeholder: service.clientId.isEmpty
                              ? '请填写 WeTrakr API Key'
                              : '留空使用内置配置',
                          suffix: fluent.IconButton(
                            icon: Icon(
                              revealKey
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () =>
                                setState(() => revealKey = !revealKey),
                          ),
                        )
                      : CupertinoTextField(
                          controller: keyField,
                          enabled: !busy,
                          obscureText: !revealKey,
                          suffix: IconButton(
                            tooltip: revealKey ? '隐藏' : '显示',
                            onPressed: () =>
                                setState(() => revealKey = !revealKey),
                            icon: Icon(
                              revealKey
                                  ? CupertinoIcons.eye_slash
                                  : CupertinoIcons.eye,
                            ),
                          ),
                          autocorrect: false,
                          placeholder: service.clientId.isEmpty
                              ? '请填写 WeTrakr API Key'
                              : '留空使用内置配置',
                        ),
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.check_mark,
                  title: '保存',
                  onTap: busy
                      ? null
                      : () => _run(() async {
                          await service.setCustomClientId(keyField.text);
                          message = '已保存';
                        }),
                ),
                CoveSettingsTile(
                  icon: CupertinoIcons.link,
                  title: '前往 WeTrakr 获取 API Key',
                  description: '浏览器授权需配置回调 coveplayer://oauth/wetrakr',
                  onTap: () => launchUrl(Uri.parse('https://wetrakr.com')),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (Platform.isWindows)
                    CoveDesktopPill(selected:true,
                      onPressed: busy || service.clientId.isEmpty
                          ? null
                          : () => _run(_device),
                      child: const Text('设备码授权登录'),
                    )
                  else
                    CupertinoButton.filled(
                      onPressed: busy || service.clientId.isEmpty
                          ? null
                          : () => _run(_device),
                      child: const Text('设备码授权登录'),
                    ),
                  if (Platform.isWindows)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: CoveDesktopPill(
                        onPressed: busy || service.clientId.isEmpty
                            ? null
                            : () => _run(_browser),
                        child: const Text('浏览器一键授权（PKCE）'),
                      ),
                    ),
                  if (Platform.isAndroid)
                    CupertinoButton(
                      onPressed: busy || service.clientId.isEmpty
                          ? null
                          : () => _run(_browser),
                      child: const Text('浏览器一键授权（PKCE）'),
                    ),
                ],
              ),
            ),
          ],
          if (busy && current == null)
            const Center(child: CupertinoActivityIndicator()),
          if (status != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(status)),
        ],
      );
    },
  );
}
