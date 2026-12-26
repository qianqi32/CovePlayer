import '../../ui/typography.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Dialog, Divider;
import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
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
  static const _divider = Divider(height: .5, thickness: .5, indent: 16);

  Widget _row(
    String title,
    VoidCallback action, {
    bool? expanded,
    bool selected = false,
    String? subtitle,
  }) => CupertinoButton(
    onPressed: _busy ? null : action,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: CoveCupertinoTypography.settingsTitle(context),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: CoveCupertinoTypography.settingsDescription(context),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AnimatedRotation(
          turns: expanded == true ? 0.25 : 0,
          duration: const Duration(milliseconds: 180),
          child: Icon(
            selected ? CupertinoIcons.check_mark : CupertinoIcons.chevron_right,
            size: 17,
            color: selected
                ? CupertinoColors.activeBlue.resolveFrom(context)
                : CupertinoColors.secondaryLabel.resolveFrom(context),
          ),
        ),
      ],
    ),
  );

  Widget _primary(String label, VoidCallback action, {bool loading = false}) =>
      SizedBox(
        height: 48,
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(14),
          child: CupertinoButton.filled(
            borderRadius: BorderRadius.zero,
            padding: EdgeInsets.zero,
            onPressed: _busy ? null : action,
            child: loading ? const CupertinoActivityIndicator() : Text(label),
          ),
        ),
      );

  Widget _serverCard(_Json resource) {
    final expanded = _expanded.contains(resource);
    return CoveCupertinoGroupedSurface(
      child: Column(
        children: [
          _row(
            resource['name'] as String,
            () => setState(() {
              if (expanded) {
                _expanded.remove(resource);
              } else {
                _expanded.add(resource);
              }
            }),
            expanded: expanded,
          ),
          if (expanded)
            for (final connection
                in (resource['connections'] as List).whereType<_Json>()) ...[
              _divider,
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
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final header = Align(
      alignment: widget.page ? Alignment.centerLeft : Alignment.centerRight,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.of(context).maybePop(),
        child: CoveCupertinoFloatingSurface(
          shape: BoxShape.circle,
          child: SizedBox.square(
            dimension: CoveCupertinoTokens.controlSize,
            child: Icon(
              widget.page ? CupertinoIcons.back : CupertinoIcons.xmark,
              size: 20,
              color: CupertinoColors.label.resolveFrom(context),
              semanticLabel: widget.page ? '返回' : '关闭',
            ),
          ),
        ),
      ),
    );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: header,
        ),
        Flexible(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: ServerKindIcon(ServerKind.plex, size: 52),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Plex',
                      textAlign: TextAlign.center,
                      style: CoveTextStyle.pageTitle.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '登录 Plex 账号查找服务器，或手动连接',
                      textAlign: TextAlign.center,
                      style: CoveCupertinoTypography.settingsDescription(
                        context,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _primary(
                      '使用 Plex 账号登录',
                      () => _run(_authorize),
                      loading: _busy,
                    ),
                    if (_authorization != null) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: CupertinoButton(
                          color: CupertinoColors.tertiarySystemFill.resolveFrom(
                            context,
                          ),
                          borderRadius: BorderRadius.circular(28),
                          onPressed: () => launchUrl(_authorization!),
                          child: Text(
                            '在浏览器中继续授权',
                            style: TextStyle(
                              color: CupertinoColors.activeBlue.resolveFrom(
                                context,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: Text(
                          _error!,
                          style: CoveTextStyle.footnote
                              .of(context)
                              .copyWith(
                                color: CupertinoColors.systemRed.resolveFrom(
                                  context,
                                ),
                              ),
                        ),
                      ),
                    if (_account != null) ...[
                      const SizedBox(height: 20),
                      CoveCupertinoGroupedSurface(
                        child: Column(
                          children: [
                            _row(
                              'Plex Home · ${_name ?? '选择用户'}',
                              () => _run(_home),
                            ),
                            for (final user in _users) ...[
                              _divider,
                              _row(user['title'] as String, () {
                                setState(() {
                                  _selected = user;
                                  _pin.clear();
                                });
                                if (user['protected'] != true) _run(_switch);
                              }, selected: user == _selected),
                            ],
                            if (_selected?['protected'] == true) ...[
                              _divider,
                              CoveCupertinoInputRow(
                                label: '家庭用户 PIN',
                                controller: _pin,
                                enabled: !_busy,
                                obscureText: true,
                                keyboardType: TextInputType.number,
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
                          ],
                        ),
                      ),
                    ],
                    if (_users.isEmpty)
                      for (final resource in _resources) ...[
                        const SizedBox(height: 16),
                        _serverCard(resource),
                      ],
                    const SizedBox(height: 20),
                    CoveCupertinoFormSection(
                      children: [
                        _row(
                          '手动连接',
                          () => setState(() => _manual = !_manual),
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
                            onPressed: _busy
                                ? null
                                : () => _run(
                                    () => _connect(
                                      _address.text.trim(),
                                      _token.text.trim(),
                                    ),
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    final background = CoveCupertinoColors.background(context);
    if (widget.page) {
      return CupertinoPageScaffold(
        backgroundColor: background,
        child: SafeArea(
          child: Align(alignment: Alignment.topCenter, child: body),
        ),
      );
    }
    if (widget.dialog) {
      return Dialog(
        backgroundColor: background,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: SizedBox(width: 440, child: body),
      );
    }
    return body;
  }
}
