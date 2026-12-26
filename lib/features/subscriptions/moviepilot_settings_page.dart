import 'package:flutter/cupertino.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../home/cupertino_home_components.dart';
import '../library/tmdb_api.dart';
import 'moviepilot_service.dart';

String _message(Object error) =>
    error is FormatException && error.message.startsWith('MoviePilot')
    ? error.message
    : '请检查服务器地址、网络与登录信息';

class MoviePilotSettingsPage extends StatefulWidget {
  const MoviePilotSettingsPage({super.key, this.onConfigured});
  final ValueChanged<bool>? onConfigured;
  @override
  State<MoviePilotSettingsPage> createState() => _MoviePilotSettingsPageState();
}

class _MoviePilotSettingsPageState extends State<MoviePilotSettingsPage> {
  final url = TextEditingController(),
      user = TextEditingController(),
      secret = TextEditingController();
  MoviePilotAuthMode mode = MoviePilotAuthMode.apiToken;
  bool busy = true, configured = false;
  List<Map<String, dynamic>>? rows;
  String? status;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final service = await MoviePilotService.read();
      if (service == null) return;
      service.close();
      if (!mounted) return;
      mode = service.mode;
      url.text = service.base.toString();
      user.text = service.username;
      secret.text = service.secret;
      configured = true;
    } on Object {
      status = '无法读取 MoviePilot 配置';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    url.dispose();
    user.dispose();
    secret.dispose();
    super.dispose();
  }

  Future<void> _check({bool save = false, bool remove = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      status = null;
      rows = null;
    });
    final onConfigured = widget.onConfigured;
    MoviePilotService? service;
    try {
      if (remove) {
        await MoviePilotService.remove();
        onConfigured?.call(false);
        if (!mounted) return;
        secret.clear();
        user.clear();
        url.clear();
        configured = false;
        status = '已清除配置';
        return;
      }
      service = MoviePilotService(
        baseUrl: url.text,
        username: user.text.trim(),
        secret: secret.text,
        mode: mode,
      );
      final list = await service.subscriptions();
      if (!mounted) return;
      if (save) {
        await service.save();
        onConfigured?.call(true);
        configured = true;
      }
      rows = list;
      status = save ? '连接成功，已保存' : '连接成功';
    } on Object catch (e) {
      status = _message(e);
    } finally {
      service?.close();
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(
    String label,
    TextEditingController controller,
    String placeholder,
  ) => CoveCupertinoInputRow(
    label: label,
    controller: controller,
    enabled: !busy,
    placeholder: placeholder,
    obscureText: controller == secret,
    keyboardType: controller == url ? TextInputType.url : TextInputType.text,
    onChanged: (_) {
      if (rows != null || status != null) {
        setState(() {
          rows = null;
          status = null;
        });
      }
    },
  );
  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: 'MoviePilot 订阅',
    role: CoveCupertinoPageRole.standard,
    children: [
      prism.SegmentedControl<MoviePilotAuthMode>(
        value: mode,
        segments: const [
          (MoviePilotAuthMode.apiToken, 'API Token'),
          (MoviePilotAuthMode.usernamePassword, '账号密码'),
        ],
        onChanged: (v) {
          if (!busy && v != mode) {
            setState(() {
              mode = v;
              secret.clear();
              rows = null;
              status = null;
            });
          }
        },
      ),
      const SizedBox(height: 16),
      CoveCupertinoFormSection(
        title: '服务器信息',
        footer: '填写 MoviePilot 服务地址。验证成功后，登录信息会保存在本机。',
        children: [
          _field('服务地址', url, 'https://moviepilot.example.com'),
          if (mode == MoviePilotAuthMode.usernamePassword)
            _field('用户名', user, '输入 MoviePilot 账号'),
          if (mode == MoviePilotAuthMode.apiToken)
            _field('API Token', secret, '输入 API Token')
          else
            _field('密码', secret, '输入密码'),
        ],
      ),
      const SizedBox(height: 16),
      CoveCupertinoFormSection(
        children: [
          CoveCupertinoFormAction(
            '验证并保存',
            busy: busy,
            onPressed: () => _check(save: true),
          ),
          CoveCupertinoFormAction(
            '测试连接并查看订阅',
            onPressed: busy ? null : () => _check(),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (status != null) Center(child: Text(status!)),
      if (rows != null) ...[
        const SizedBox(height: 16),
        CoveCupertinoSectionTitle('当前订阅（${rows!.length}）'),
        if (rows!.isNotEmpty)
          CoveCupertinoGroupedSurface(
            child: Column(
              children: [
                for (final r in rows!)
                  CupertinoListTile(
                    title: Text('${r['name'] ?? '未命名'}'),
                    subtitle: Text(
                      [
                        r['type'],
                        r['year'],
                        if (r['season'] != null) '第 ${r['season']} 季',
                      ].whereType<Object>().join(' · '),
                    ),
                  ),
              ],
            ),
          ),
      ],
      if (configured) ...[
        const SizedBox(height: 16),
        CoveCupertinoFormSection(
          children: [
            CoveCupertinoFormAction(
              '清除配置',
              destructive: true,
              onPressed: busy ? null : () => _check(remove: true),
            ),
          ],
        ),
      ],
    ],
  );
}

class MoviePilotButton extends StatefulWidget {
  const MoviePilotButton({super.key, required this.item, required this.season});
  final TmdbDiscoveryItem item;
  final int? season;
  @override
  State<MoviePilotButton> createState() => _MoviePilotButtonState();
}

class _MoviePilotButtonState extends State<MoviePilotButton> {
  MoviePilotService? service;
  bool? subscribed;
  bool busy = false;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    service?.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final config = await MoviePilotService.read();
      if (!mounted) {
        config?.close();
        return;
      }
      if (config == null) return;
      service = config;
      await _run(false);
    } on Object {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> _run(bool add) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      if (add) {
        await service!.subscribe(widget.item, widget.season);
        subscribed = true;
      } else {
        final rows = await service!.subscriptions();
        subscribed = rows.any(
          (r) => MoviePilotService.matches(r, widget.item, widget.season),
        );
      }
    } on Object catch (e) {
      failed = true;
      subscribed = null;
      if (add && mounted) showCoveFeedback(context, _message(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (service == null && !failed) return const SizedBox.shrink();
    final season = widget.season == null ? '' : ' · 第 ${widget.season} 季';
    return CupertinoButton(
      onPressed: busy || subscribed == true
          ? null
          : () => service == null ? _load() : _run(subscribed == false),
      child: busy
          ? const CupertinoActivityIndicator()
          : Text(
              failed
                  ? 'MoviePilot 查询失败，点按重试'
                  : subscribed == true
                  ? '已订阅$season'
                  : '订阅到 MoviePilot$season',
            ),
    );
  }
}
