import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/mdblist/mdblist_credentials.dart';
import '../../core/mdblist/mdblist_service.dart';
import '../../core/network/cove_http_client.dart';

class MdblistSettings extends StatefulWidget {
  const MdblistSettings({super.key});
  @override
  State<MdblistSettings> createState() => _MdblistSettingsState();
}

class _MdblistSettingsState extends State<MdblistSettings> {
  final service = MdblistService.shared;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await service.initialize();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) showCoveFeedback(context, 'MDBList 凭据读取或刷新失败');
    }
  }

  @override
  Widget build(BuildContext context) => CoveSettingsTile(
    icon: Icons.star_outline,
    title: '连接 MDBList',
    description: service.status,
    onTap: () async {
      await showCoveDialog<void>(context, builder: (_) => const _Connection());
      if (mounted) setState(() {});
    },
  );
}

class _Connection extends StatefulWidget {
  const _Connection();
  @override
  State<_Connection> createState() => _ConnectionState();
}

class _ConnectionState extends State<_Connection> {
  final input = TextEditingController();
  final client = CoveNetworkSecurity.createClient();
  final service = MdblistService.shared;
  bool busy = false;
  String? code, error;
  Uri? uri;
  @override
  void dispose() {
    client.close();
    input.dispose();
    super.dispose();
  }

  Future<void> submit(String action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (action == 'oauth') {
        final tokens = await MdblistOAuth(client).authorize((value, url) {
          setState(() {
            code = value;
            uri = url;
          });
        }, () => mounted);
        if (!mounted) return;
        await service.configure(tokens: tokens);
      } else if (action == 'save') {
        if (input.text.trim().isEmpty) throw const FormatException();
        await service.configure(apiKey: input.text.trim());
      } else {
        await service.configure();
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          code = null;
          error = '操作失败，请检查网络、授权状态或个人密钥后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CoveDialog(
    title: const Text('连接 MDBList'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(service.status),
          const Text('Data via MDBList'),
          const SizedBox(height: 12),
          if (code != null) ...[
            SelectableText('$uri'),
            SelectableText(
              code!,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () =>
                      Clipboard.setData(ClipboardData(text: code!)),
                  child: const Text('复制授权码'),
                ),
                TextButton(
                  onPressed: () =>
                      launchUrl(uri!, mode: LaunchMode.externalApplication),
                  child: const Text('打开授权页'),
                ),
              ],
            ),
            const Text('正在等待只读授权…'),
          ] else if (busy)
            const LinearProgressIndicator()
          else ...[
            const Text('仅申请只读权限。已授权时优先使用账号额度。'),
            const SizedBox(height: 16),
            CoveTextField(
              controller: input,
              label: '高级 · 个人 API Key',
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
            ),
          ],
          if (error != null) Text(error!),
        ],
      ),
    ),
    actions: [
      CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(context)),
      if (!busy) ...[
        CoveDialogAction(label: '断开并清除', onPressed: () => submit('clear')),
        CoveDialogAction(label: '保存密钥', onPressed: () => submit('save')),
        CoveDialogAction(
          label: '设备码授权',
          tone: CoveButtonTone.filled,
          onPressed: () => submit('oauth'),
        ),
      ],
    ],
  );
}
