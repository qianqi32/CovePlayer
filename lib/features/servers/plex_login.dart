import '../../ui/typography.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Dialog;
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_modal.dart';
import '../home/cupertino_home_components.dart' show CoveCupertinoPage;
import 'server_kind_icon.dart';
import '../../core/network/abortable_http_request.dart';
import '../../core/network/cove_http_client.dart';
import 'server.dart';
import 'session_controller.dart';

typedef _Json = Map<String, dynamic>;

class PlexLogin extends StatefulWidget {
  const PlexLogin({
    super.key,
    required this.session,
    required this.existing,
    required this.page,
    required this.dialog,
  });
  final SessionController session;
  final Server? existing;
  final bool page;
  final bool dialog;
  @override
  State<PlexLogin> createState() => _PlexLoginState();
}

class _PlexLoginState extends State<PlexLogin> {
  final _client = CoveNetworkSecurity.createClient(
    allowInvalidCertificates: false,
  );
  final _address = TextEditingController();
  final _token = TextEditingController();
  final _pin = TextEditingController();
  late final _device =
      widget.existing?.deviceId ??
      base64Url.encode(List.generate(18, (_) => _random.nextInt(256)));
  final _random = Random.secure();
  bool _busy = false;
  String? _error;
  Uri? _authorization;
  List<_Json> _users = [];
  List<_Json> _resources = [];
  String? _account;
  String? _userId;
  String? _name;
  _Json? _selected;

  @override
  void initState() {
    super.initState();
    _address.text = widget.existing?.url ?? '';
  }

  @override
  void dispose() {
    _client.close();
    _address.dispose();
    _token.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<dynamic> _request(Uri uri, {String? token, bool post = false}) async {
    final res = await sendAbortableHttpRequest(
      client: _client,
      method: post ? 'POST' : 'GET',
      uri: uri,
      timeout: const Duration(seconds: 15),
      followRedirects: false,
      headers: plexHeaders(_device, token),
    );
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw FormatException('Plex 请求失败（${res.statusCode}）');
    }
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      throw const FormatException('无效的 Plex 响应');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FormatException catch (e) {
      _error = e.message;
    } on Object {
      _error = '连接 Plex 失败，请检查线路或重新授权';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _authorization = null;
        });
      }
    }
  }

  Future<void> _authorize() async {
    final pin = await _request(
      Uri.https('plex.tv', '/api/v2/pins', {'strong': 'true'}),
      post: true,
    );
    if (!mounted) return;
    final query = Uri(
      queryParameters: {
        'clientID': _device,
        'code': pin['code'] as String,
        'context[device][product]': 'CovePlayer',
      },
    ).query;
    final url = Uri.parse('https://app.plex.tv/auth#?$query');
    setState(() => _authorization = url);
    await launchUrl(url, mode: LaunchMode.externalApplication);
    final until = DateTime.now().add(
      Duration(seconds: pin['expiresIn'] as int? ?? 300),
    );
    while (mounted && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return;
      final result = await _request(
        Uri.https('plex.tv', '/api/v2/pins/${pin['id']}'),
      );
      final token = result['authToken'] as String?;
      if (token == null || token.isEmpty) continue;
      _account = token;
      await _discover(token);
      return;
    }
    throw const FormatException('授权已过期，请重新登录');
  }

  Future<void> _home() async {
    final data = await _request(
      Uri.https('clients.plex.tv', '/api/v2/home/users'),
      token: _account,
    );
    _users = (data['users'] as List).whereType<_Json>().toList();
    if (_users.isEmpty) throw const FormatException('未找到 Plex Home 成员');
  }

  Future<void> _switch() async {
    final user = _selected!;
    final result = await _request(
      Uri.https(
        'clients.plex.tv',
        '/api/v2/home/users/${Uri.encodeComponent(user['uuid'] as String)}/switch',
        {if (_pin.text.isNotEmpty) 'pin': _pin.text},
      ),
      token: _account,
      post: true,
    );
    if (!mounted) return;
    _pin.clear();
    await _discover(result['authToken'] as String);
  }

  Future<void> _discover(String token) async {
    final user = await _request(
      Uri.https('plex.tv', '/api/v2/user'),
      token: token,
    );
    final data = await _request(
      Uri.https('plex.tv', '/api/v2/resources', {
        'includeHttps': '1',
        'includeRelay': '1',
        'includeIPv6': '1',
      }),
      token: token,
    );
    final userId = (user['uuid'] ?? user['id'])?.toString();
    final name = (user['title'] ?? user['username'])?.toString();
    if (userId == null) throw const FormatException('未获取 Plex 用户标识');
    final resources = (data as List)
        .whereType<_Json>()
        .where(
          (r) =>
              r['provides'].toString().split(',').contains('server') &&
              r['accessToken'] is String,
        )
        .toList();
    if (resources.isEmpty) throw const FormatException('此用户没有可连接的媒体服务器');
    _resources = resources;
    _expanded.clear();
    if (resources.length == 1) _expanded.add(resources.single);
    _name = name;
    _userId = userId;
    _users = [];
    _selected = null;
  }

  Future<void> _connect(String input, String token, {_Json? resource}) async {
    if (input.isEmpty || token.isEmpty) {
      throw const FormatException('请输入服务器地址和 Plex Token');
    }
    final explicit = input.contains('://');
    var uri = Uri.tryParse(explicit ? input : 'http://$input');
    if (uri == null ||
        !['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('服务器地址无效');
    }
    if (!explicit && !uri.hasPort) uri = uri.replace(port: 32400);
    final base = uri.toString().replaceFirst(RegExp(r'/+$'), '');
    final root =
        (await _request(Uri.parse('$base/'), token: token))['MediaContainer']
            as _Json;
    final machine = root['machineIdentifier'] as String?;
    if (machine == null ||
        machine.isEmpty ||
        (resource != null && machine != resource['clientIdentifier'])) {
      throw const FormatException('服务器标识不匹配');
    }
    final library = await _request(
      Uri.parse('$base/library/sections'),
      token: token,
    );
    if (library['MediaContainer'] == null) {
      throw const FormatException('无法读取媒体库');
    }
    if (!mounted) return;
    final account = resource == null ? 'Plex' : _name;
    // 手动凭据不发送给云端。独立本地用户标识避免共享服务器的不同账号串用缓存。
    final existing = widget.session.servers
        .where(
          (s) =>
              s.kind == ServerKind.plex &&
              s.id.startsWith('plex:$machine:local-') &&
              s.token == token,
        )
        .firstOrNull;
    final user = resource == null
        ? existing?.userId ??
              'local-$_device-${DateTime.now().microsecondsSinceEpoch}'
        : _userId!;
    final routes = <String>{base};
    if (resource != null) {
      for (final c in (resource['connections'] as List).whereType<_Json>()) {
        final route = Uri.tryParse(c['uri'] as String? ?? '');
        if (route != null &&
            route.scheme == 'https' &&
            route.host.isNotEmpty &&
            route.userInfo.isEmpty &&
            !route.hasQuery &&
            !route.hasFragment) {
          routes.add(route.origin);
        }
      }
    }
    if (!mounted) return;
    await widget.session.savePlex(
      Server(
        id: 'plex:$machine:$user',
        kind: ServerKind.plex,
        url: base,
        token: token,
        userId: user,
        userName: account?.isNotEmpty == true ? account! : 'Plex',
        deviceId: _device,
        serverName: root['friendlyName'] as String? ?? uri.host,
        allowDownloads:
            resource?['owned'] == true ||
            resource?['allowSync'] == true ||
            root['allowSync'] == true,
        verifiedRouteUrls: [base],
        manualRoutes: [
          for (final url in routes.skip(1))
            ServerRoutePreference(name: Uri.parse(url).host, url: url),
        ],
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  late bool _manual = widget.existing != null;
  final _expanded = <_Json>{};

  Widget _badgeIcon(IconData icon, Color color) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(8),
    ),
    alignment: Alignment.center,
    child: Icon(icon, size: 17, color: CupertinoColors.white),
  );

  Widget _row(
    String title,
    VoidCallback action, {
    Widget? leading,
    bool? expanded,
    bool selected = false,
    bool loading = false,
    String? subtitle,
  }) => CupertinoButton(
    onPressed: _busy ? null : action,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    child: Row(
      children: [
        if (leading != null) ...[leading, const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: CoveCupertinoTypography.settingsTitle(context),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: CoveCupertinoTypography.settingsDescription(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (loading)
          const CupertinoActivityIndicator(radius: 9)
        else
          AnimatedRotation(
            turns: expanded == true ? 0.25 : 0,
            duration: const Duration(milliseconds: 180),
            child: Icon(
              selected
                  ? CupertinoIcons.check_mark
                  : CupertinoIcons.chevron_right,
              size: 16,
              color: selected
                  ? CoveCupertinoColors.selectionAccent(context)
                  : CupertinoColors.tertiaryLabel.resolveFrom(context),
            ),
          ),
      ],
    ),
  );

  Widget _serverCard(_Json resource) {
    final expanded = _expanded.contains(resource);
    return CoveCupertinoFormSection(
      title: resource['name'] as String,
      children: [
        _row(
          expanded ? '收起连接线路' : '选择连接线路',
          () => setState(() {
            if (expanded) {
              _expanded.remove(resource);
            } else {
              _expanded.add(resource);
            }
          }),
          leading: _badgeIcon(
            CupertinoIcons.desktopcomputer,
            const Color(0xFFE5A00D),
          ),
          expanded: expanded,
        ),
        if (expanded)
          for (final connection
              in (resource['connections'] as List).whereType<_Json>())
            _row(
              connection['relay'] == true
                  ? '中继'
                  : connection['local'] == true
                  ? '局域网'
                  : '远程',
              () => _run(
                () => _connect(
                  connection['uri'],
                  resource['accessToken'],
                  resource: resource,
                ),
              ),
              subtitle: connection['uri'] as String,
            ),
      ],
    );
  }

  List<Widget> _sections() => [
    const SizedBox(height: 6),
    const Center(child: ServerKindIcon(ServerKind.plex, size: 54)),
    const SizedBox(height: 10),
    Text(
      'Plex',
      textAlign: TextAlign.center,
      style: CoveTextStyle.pageTitle.of(context, emphasized: true),
    ),
    const SizedBox(height: 4),
    Text(
      '登录账号自动发现服务器，或填写地址手动连接',
      textAlign: TextAlign.center,
      style: CoveCupertinoTypography.settingsDescription(context),
    ),
    const SizedBox(height: 22),
    if (_error != null) ...[
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: ShapeDecoration(
          color: CupertinoColors.systemRed
              .resolveFrom(context)
              .withValues(alpha: .10),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Row(
          children: [
            Icon(
              CupertinoIcons.exclamationmark_circle_fill,
              size: 17,
              color: CupertinoColors.systemRed.resolveFrom(context),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _error!,
                style: CoveTextStyle.footnote
                    .of(context)
                    .copyWith(
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
    ],
    CoveCupertinoFormSection(
      title: '账号授权',
      footer: '通过浏览器登录 Plex 账号并自动发现名下服务器',
      children: [
        _row(
          '使用 Plex 账号登录',
          () => _run(_authorize),
          leading: _badgeIcon(
            CupertinoIcons.person_crop_circle_fill,
            const Color(0xFFE5A00D),
          ),
          subtitle: '推荐 · 自动发现全部线路',
          loading: _busy && _authorization == null && !_manual,
        ),
        if (_authorization != null)
          _row(
            '在浏览器中继续授权',
            () => launchUrl(_authorization!),
            leading: _badgeIcon(CupertinoIcons.globe, const Color(0xFF007AFF)),
          ),
      ],
    ),
    if (_account != null) ...[
      const SizedBox(height: 18),
      CoveCupertinoFormSection(
        title: 'Plex Home',
        children: [
          _row(
            _name ?? '选择用户',
            () => _run(_home),
            leading: _badgeIcon(
              CupertinoIcons.group_solid,
              const Color(0xFF5856D6),
            ),
          ),
          for (final user in _users)
            _row(user['title'] as String, () {
              setState(() {
                _selected = user;
                _pin.clear();
              });
              if (user['protected'] != true) _run(_switch);
            }, selected: user == _selected),
          if (_selected?['protected'] == true)
            CoveCupertinoInputRow(
              label: '家庭用户 PIN',
              controller: _pin,
              enabled: !_busy,
              obscureText: true,
              keyboardType: TextInputType.number,
              placeholder: '输入 PIN',
              suffix: CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: _busy ? null : () => _run(_switch),
                child: const Icon(
                  CupertinoIcons.check_mark,
                  semanticLabel: '确认',
                ),
              ),
            ),
        ],
      ),
    ],
    if (_users.isEmpty)
      for (final resource in _resources) ...[
        const SizedBox(height: 18),
        _serverCard(resource),
      ],
    const SizedBox(height: 18),
    CoveCupertinoFormSection(
      title: '手动连接',
      footer: '地址与 Token 仅保存在本机',
      children: [
        _row(
          _manual ? '收起手动连接' : '使用地址与 Token 连接',
          () => setState(() => _manual = !_manual),
          leading: _badgeIcon(CupertinoIcons.link, const Color(0xFF8E8E93)),
          expanded: _manual,
        ),
        if (_manual) ...[
          CoveCupertinoInputRow(
            label: '服务器地址',
            controller: _address,
            enabled: !_busy,
            keyboardType: TextInputType.url,
            placeholder: '192.168.1.10:32400',
          ),
          CoveCupertinoInputRow(
            label: 'Plex Token',
            controller: _token,
            enabled: !_busy,
            obscureText: true,
            placeholder: '输入 Plex Token',
          ),
          CoveCupertinoFormAction(
            '连接',
            busy: _busy && _manual,
            onPressed: _busy
                ? null
                : () => _run(
                    () => _connect(_address.text.trim(), _token.text.trim()),
                  ),
          ),
        ],
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final sections = _sections();
    if (widget.page) {
      return CoveCupertinoPage(
        title: '连接 Plex',
        role: CoveCupertinoPageRole.standard,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: sections,
              ),
            ),
          ),
        ],
      );
    }
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CoveModalHeader(title: '连接 Plex'),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: sections,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    if (widget.dialog) {
      return Dialog(
        backgroundColor: CoveCupertinoColors.background(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: SizedBox(width: 440, child: body),
      );
    }
    return body;
  }
}
