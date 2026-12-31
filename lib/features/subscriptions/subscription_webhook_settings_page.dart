import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_settings.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_modal.dart';
import 'subscription_webhook_models.dart';
import 'subscription_webhook_service.dart';

class SubscriptionWebhookSettingsPage extends StatefulWidget {
  const SubscriptionWebhookSettingsPage({super.key});
  @override
  State<SubscriptionWebhookSettingsPage> createState() => _SettingsState();
}

class _SettingsState extends State<SubscriptionWebhookSettingsPage> {
  Future<List<SubscriptionWebhook>> hooks = SubscriptionWebhookStore.list();
  Future<void> _edit([SubscriptionWebhook? hook]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => _Editor(hook)),
    );
    if (mounted && saved == true) {
      setState(() => hooks = SubscriptionWebhookStore.list());
    }
  }

  @override
  Widget build(BuildContext context) => CovePageScaffold(
    title: '订阅 Webhook',
    body: FutureBuilder<List<SubscriptionWebhook>>(
      future: hooks,
      builder: (context, snapshot) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CoveSettingsSection(
            children: [
              if (snapshot.hasError) const Text('读取订阅配置失败，请重试'),
              for (final hook in snapshot.data ?? const <SubscriptionWebhook>[])
                CoveSettingsTile(
                  icon: Icons.webhook,
                  title: hook.name,
                  subtitle: hook.preset.label,
                  value: hook.enabled ? '已启用' : '停用',
                  onTap: () => _edit(hook),
                ),
              CoveSettingsTile(
                icon: Icons.add,
                title: '添加订阅服务',
                onTap: () => _edit(),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('配置和凭据仅保存在本机安全存储中。MoviePilot 可在独立设置页配置。'),
          ),
        ],
      ),
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor(this.hook);
  final SubscriptionWebhook? hook;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final hook = widget.hook;
  late final id = hook?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
  late WebhookPreset preset = hook?.preset ?? WebhookPreset.custom;
  late final name = TextEditingController(text: hook?.name),
      url = TextEditingController(text: hook?.url),
      headers = TextEditingController(
        text: hook?.headersTemplate ?? preset.headers,
      ),
      body = TextEditingController(text: hook?.bodyTemplate ?? preset.body);
  final key = TextEditingController();
  late String method = hook?.method ?? 'POST';
  late bool enabled = hook?.enabled ?? true;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    if (hook != null) unawaited(_load());
  }

  Future<void> _load() async {
    busy = true;
    try {
      final secret = await SubscriptionWebhookStore.keyFor(hook!);
      if (mounted) {
        setState(() {
          key.text = secret;
          busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        showCoveFeedback(context, '读取凭据失败');
        Navigator.pop(context);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [name, url, headers, body, key]) {
      c.dispose();
    }
    super.dispose();
  }

  void _choose(WebhookPreset next) {
    if (preset == next) return;
    setState(() {
      preset = next;
      headers.text = next.headers;
      body.text = next.body;
      method = 'POST';
      url.text = next == WebhookPreset.telegram
          ? 'https://api.telegram.org${next.path}'
          : next.path;
      key.clear();
    });
  }

  Future<void> _submit({bool test = false, bool remove = false}) async {
    if (busy) return;
    if (remove || test) {
      final ok = await showCoveDialog<bool>(
        context,
        builder: (ctx) => CoveDialog(
          title: Text(remove ? '删除订阅服务？' : '发送测试请求？'),
          content: Text(remove ? '将同时清除本机凭据。' : '将向所填地址发送测试数据和已配置的鉴权信息。'),
          actions: [
            CoveDialogAction(label: '取消', onPressed: () => Navigator.pop(ctx)),
            CoveDialogAction(
              label: remove ? '删除' : '发送',
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    setState(() => busy = true);
    try {
      final config = SubscriptionWebhook(
        id: id,
        name: name.text.trim(),
        url: url.text.trim(),
        method: method,
        preset: preset,
        headersTemplate: headers.text.trim().isEmpty ? '{}' : headers.text,
        bodyTemplate: body.text,
        enabled: enabled,
      );
      const service = SubscriptionWebhookService();
      if (!remove) {
        service.render(
          config,
          SubscriptionWebhookService.sample,
          apiKey: key.text,
        );
      }
      if (test) {
        await service.send(
          config,
          SubscriptionWebhookService.sample,
          apiKey: key.text,
        );
        if (mounted) showCoveFeedback(context, '测试请求已被接受');
      } else {
        await SubscriptionWebhookStore.save(
          id,
          remove ? null : config,
          apiKey: key.text,
        );
        if (mounted) Navigator.pop(context, true);
      }
    } on FormatException catch (e) {
      if (mounted) showCoveFeedback(context, e.message);
    } catch (_) {
      if (mounted) showCoveFeedback(context, '无法处理订阅配置');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(String title, TextEditingController c, {int lines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            const SizedBox(height: 6),
            CoveTextField(
              controller: c,
              placeholder: title,
              maxLines: lines,
              autocorrect: false,
              enableSuggestions: false,
              obscureText: c == key,
            ),
          ],
        ),
      );
  @override
  Widget build(BuildContext context) => CovePageScaffold(
    title: '订阅服务',
    body: AbsorbPointer(
      absorbing: busy,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          CoveSettingsSection(
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.webhook,
                title: '启用',
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              CoveSettingsChoiceTile<WebhookPreset>(
                icon: Icons.dashboard_outlined,
                title: '模板',
                description: '切换模板将重置地址、请求头、密钥和请求体',
                value: preset,
                choices: [
                  for (final p in WebhookPreset.values)
                    CoveSettingsChoice(value: p, label: p.label),
                ],
                onSelected: _choose,
              ),
              CoveSettingsChoiceTile<String>(
                icon: Icons.send_outlined,
                title: '请求方法',
                value: method,
                choices: [
                  for (final m in ['POST', 'PUT', 'GET'])
                    CoveSettingsChoice(value: m, label: m),
                ],
                onSelected: (v) => setState(() => method = v),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _field('名称', name),
          _field('完整 HTTP(S) 地址', url),
          _field('API Key', key),
          _field('请求头 JSON', headers, lines: 3),
          if (method != 'GET') _field('请求体 JSON', body, lines: 6),
          const Text(
            '可用变量：{{title}}、{{originalTitle}}、{{year}}、{{tmdbId}}、{{imdbId}}、{{tvdbId}}、{{mediaType}}、{{seasons}}、{{apiKey}}。字符串加双引号，数字和数组可直接使用。',
          ),
          if (preset == WebhookPreset.sonarr || preset == WebhookPreset.radarr)
            const Text('请按服务端实际路径与质量配置修改 rootFolderPath 和 qualityProfileId。'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            children: [
              if (hook != null)
                TextButton(
                  onPressed: () => _submit(remove: true),
                  child: const Text('删除'),
                ),
              TextButton(
                onPressed: () => _submit(test: true),
                child: const Text('发送测试'),
              ),
              FilledButton(onPressed: () => _submit(), child: const Text('保存')),
            ],
          ),
        ],
      ),
    ),
  );
}
