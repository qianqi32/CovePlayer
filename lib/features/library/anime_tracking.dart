import '../../app/cove_feedback.dart';

import 'package:prism_ui/prism_ui.dart' as prism;

import '../../ui/cove_cupertino_switch.dart';

import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../home/cupertino_home_components.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_modal.dart';
import '../../core/network/abortable_http_request.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/storage/cove_secure_storage.dart';
import '../../core/storage/playback_records.dart';
import '../servers/server.dart';
import 'media_item.dart';

enum AnimeService {
  bangumi('Bangumi'),
  anilist('AniList');

  const AnimeService(this.label);
  final String label;
  String get automaticKey => 'anime_${name}_auto';
  String get key => 'anime_${name}_access';
}

class AnimeAccount {
  const AnimeAccount(this.token, this.name);
  final String token;
  final String name;

  static Future<AnimeAccount?> read(AnimeService service) async {
    final value = await coveSecureStorage.read(key: service.key);
    if (value == null || value.trim().isEmpty) return null;
    // 旧版本只保存了令牌。
    if (!value.startsWith('{')) return AnimeAccount(value, '');
    final data = jsonDecode(value);
    if (data is! Map || data['token'] is! String || data['name'] is! String) {
      throw const FormatException('追番账号配置损坏，请重新验证');
    }
    if ((data['token'] as String).trim().isEmpty) return null;
    return AnimeAccount(data['token'], data['name']);
  }

  static Future<List<AnimeService>> connected() async {
    final result = <AnimeService>[];
    for (final service in AnimeService.values) {
      if (await read(service) != null) result.add(service);
    }
    return result;
  }

  static Future<bool> automatic(AnimeService service) async =>
      await coveSecureStorage.read(key: service.automaticKey) != 'false';
}

class _AnimeClient {
  final _client = CoveNetworkSecurity.createClient(
    service: CoveNetworkService.metadata,
    allowInvalidCertificates: false,
  );
  void dispose() => _client.close();
  Future<Map<String, dynamic>> _send(
    AnimeService service,
    String token, {
    String path = '',
    String method = 'GET',
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final uri = service == AnimeService.bangumi
        ? Uri.https('api.bgm.tv', '/v0/$path', query)
        : Uri.https('graphql.anilist.co', '/');
    final response = await sendAbortableHttpRequest(
      client: _client,
      method: method,
      uri: uri,
      followRedirects: false,
      timeout: const Duration(seconds: 18),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: body == null ? null : jsonEncode(body),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException('${service.label} 请求失败（${response.statusCode}）');
    }
    if (response.statusCode == 204 || response.bodyBytes.isEmpty) return {};
    final result =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (result['errors'] != null) {
      throw const FormatException('AniList 拒绝请求，请检查授权和条目 ID');
    }
    return result;
  }

  Future<String> verify(AnimeService service, String token) async {
    final bangumi = service == AnimeService.bangumi;
    final result = bangumi
        ? await _send(service, token, path: 'me')
        : await _send(
            service,
            token,
            method: 'POST',
            body: const {'query': 'query {Viewer{id name}}'},
          );
    final profile = bangumi ? result : result['data']?['Viewer'];
    if (profile == null || profile['id'] == null) {
      throw const FormatException('无法验证账号，请检查令牌');
    }
    return (profile['nickname'] ??
            profile['name'] ??
            profile['username'] ??
            profile['id'])
        .toString();
  }
}

class AnimeTracking extends _AnimeClient {
  AnimeTracking(this.server, this.item);
  final Server server;
  final MediaItem item;
  static final _links = PlaybackRecords('anime_tracking_v1');
  String get _show => item.isSeries ? item.id : (item.seriesId ?? item.id);
  int get season => item.isSeries
      ? 1
      : item.isSeason
      ? (item.indexNumber ?? 1)
      : (item.parentIndexNumber ?? 1);
  String _key(AnimeService service) =>
      jsonEncode([server.id, server.userId, _show, season, service.name]);

  Future<({String user, String title, String uid, int? progress, bool done})>
  _inspect(AnimeService service, String token, int id) async {
    if (service == AnimeService.bangumi) {
      final me = await _send(service, token, path: 'me');
      final subject = await _send(service, token, path: 'subjects/$id');
      if (subject['type'] != 2 || me['id'] == null) {
        throw const FormatException('请填写动画条目 ID');
      }
      return (
        user: me['nickname'] as String,
        title: subject['name'] as String,
        uid: me['id'].toString(),
        progress: null,
        done: false,
      );
    }
    final result = await _send(
      service,
      token,
      method: 'POST',
      body: {
        'query': r'query ($id:Int!){Viewer{id name} Media(id:$id,type:ANIME){title{userPreferred} mediaListEntry{progress status}}}',
        'variables': {'id': id},
      },
    );
    final viewer = result['data']['Viewer'];
    return (
      user: viewer['name'] as String,
      title: result['data']['Media']['title']['userPreferred'] as String,
      uid: viewer['id'].toString(),
      progress: result['data']['Media']['mediaListEntry']?['progress'] as int?,
      done: result['data']['Media']['mediaListEntry']?['status'] == 'COMPLETED',
    );
  }

  Future<void> _sync(
    AnimeService service,
    String token,
    int id,
    int progress,
    bool completed,
  ) async {
    if (service == AnimeService.anilist) {
      final result = await _send(
        service,
        token,
        method: 'POST',
        body: {
          'query': r'mutation ($id:Int!,$progress:Int!,$status:MediaListStatus!){SaveMediaListEntry(mediaId:$id,progress:$progress,status:$status){id progress status}}',
          'variables': {
            'id': id,
            'progress': progress,
            'status': completed ? 'COMPLETED' : 'CURRENT',
          },
        },
      );
      if (result['data']?['SaveMediaListEntry']?['id'] == null) {
        throw const FormatException('AniList 未确认保存');
      }
      return;
    }
    final episodes = <int>[];
    var offset = 0;
    while (episodes.length < progress) {
      final results = await _send(
        service,
        token,
        path: 'episodes',
        query: {
          'subject_id': '$id',
          'type': '0',
          'limit': '100',
          'offset': '$offset',
        },
      );
      final rows = results['data'] as List;
      for (final ep in rows) {
        if (episodes.length < progress) episodes.add(ep['id'] as int);
      }
      offset += rows.length;
      if (rows.isEmpty || offset >= (results['total'] as int)) break;
    }
    if (episodes.length != progress) {
      throw const FormatException('集数超出 Bangumi 正片范围');
    }
    final path = 'users/-/collections/$id';
    await _send(service, token, path: path, method: 'POST', body: {'type': 3});
    try {
      for (var start = 0; start < episodes.length; start += 50) {
        await _send(
          service,
          token,
          path: '$path/episodes',
          method: 'PATCH',
          body: {
            'episode_id': episodes.skip(start).take(50).toList(),
            'type': 2,
          },
        );
      }
      if (completed) {
        await _send(
          service,
          token,
          path: path,
          method: 'POST',
          body: {'type': 2},
        );
      }
    } on Object {
      throw const FormatException('Bangumi 收藏已保存，分集或完播状态未全部同步，请重试');
    }
  }

  Future<void> onCompleted() async {
    try {
      if (!item.hasUnambiguousEpisodeNumber ||
          season < 1 ||
          item.seriesId == null) {
        return;
      }
      final links = await _links.read();
      final failed = <String>[];
      for (final service in AnimeService.values) {
        final link = links[_key(service)];
        if (link == null || link['auto'] != true) continue;
        try {
          if (!await AnimeAccount.automatic(service)) continue;
          final token = (await AnimeAccount.read(service))?.token;
          if (token == null) continue;
          final id = link['id'] as int;
          final info = await _inspect(service, token, id);
          if (info.uid != link['uid']) continue;
          final progress = item.indexNumber!;
          if (service == AnimeService.anilist) {
            final result = await _send(
              service,
              token,
              method: 'POST',
              body: {
                'query': r'query ($id:Int!){Media(id:$id,type:ANIME){episodes mediaListEntry{progress status}}}',
                'variables': {'id': id},
              },
            );
            final media = result['data']['Media'];
            final entry = media['mediaListEntry'];
            if (entry?['status'] == 'COMPLETED' ||
                (entry?['progress'] ?? 0) >= progress) {
              continue;
            }
            await _sync(
              service,
              token,
              id,
              progress,
              media['episodes'] == progress,
            );
          } else {
            final result = await _send(
              service,
              token,
              path: 'episodes',
              query: {
                'subject_id': '$id',
                'type': '0',
                'offset': '${progress - 1}',
                'limit': '1',
              },
            );
            final ep = (result['data'] as List).single;
            if (ep['sort'] != progress) throw const FormatException('条目集数不匹配');
            await _send(
              service,
              token,
              path: 'users/-/collections/-/episodes/${ep['id']}',
              method: 'PUT',
              body: {'type': 2},
            );
          }
        } on Object {
          failed.add(service.label);
        }
      }
      if (failed.isNotEmpty) {
        throw FormatException('${failed.join('、')} 追番同步失败，请在详情页重试');
      }
    } finally {
      dispose();
    }
  }
}

bool canTrackAnime(MediaItem item) =>
    const {'Series', 'Season', 'Episode'}.contains(item.type);

Future<void> showAnimeTrackingSheet(
  BuildContext context,
  Server server,
  MediaItem item,
  List<AnimeService> services,
) async {
  if (services.isEmpty) return;
  final desktop = const {
    TargetPlatform.windows,
    TargetPlatform.linux,
    TargetPlatform.macOS,
  }.contains(defaultTargetPlatform);
  final form = _TrackingDialog(
    AnimeTracking(server, item),
    services,
    desktop: desktop,
  );
  if (desktop) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: CupertinoPopupSurface(
            child: CoveDesignSystemScope(
              style: CoveInterfaceStyle.cupertino,
              child: SizedBox(width: 440, child: form),
            ),
          ),
        ),
      ),
    );
  } else {
    await showCoveAdaptiveSheet<void>(
      context,
      interfaceStyle: CoveInterfaceStyle.cupertino,
      longList: true,
      builder: (_) => form,
    );
  }
}

class _TrackingDialog extends StatefulWidget {
  final List<AnimeService> services;
  const _TrackingDialog(this.tracking, this.services, {required this.desktop});
  final bool desktop;
  final AnimeTracking tracking;
  @override
  State<_TrackingDialog> createState() => _TrackingDialogState();
}

class _TrackingDialogState extends State<_TrackingDialog> {
  final _id = TextEditingController();
  final _episodes = TextEditingController();
  late AnimeService _service = widget.services.first;
  bool _busy = false, _saved = false, _auto = false, _done = false;
  String? _error;
  AnimeTracking get _tracking => widget.tracking;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tracking.dispose();
    _id.dispose();
    _episodes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _busy = true;
    _error = null;
    _saved = false;
    _auto = false;
    _done = false;
    _id.clear();
    _episodes.text =
        '${_tracking.item.type == 'Episode' && _tracking.item.isPlayed ? _tracking.item.indexNumber ?? 0 : 0}';
    try {
      final link = (await AnimeTracking._links
          .read())[_tracking._key(_service)];
      if (!mounted) return;
      _saved = link != null;
      _auto = link?['auto'] == true;
      _id.text = link?['id']?.toString() ?? '';
    } on Object {
      _error = '读取追番账号失败';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool remove = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    var synced = false;
    try {
      final key = _tracking._key(_service);
      final links = {...await AnimeTracking._links.read()};
      if (remove) {
        links.remove(key);
        await AnimeTracking._links.save(links, changed: key);
      } else {
        final id = int.tryParse(_id.text.trim());
        final progress = int.tryParse(_episodes.text.trim());
        if (id == null ||
            id <= 0 ||
            progress == null ||
            progress < 0 ||
            progress > 5000) {
          throw const FormatException('请填写有效的条目 ID 和已看集数');
        }
        final token = (await AnimeAccount.read(_service))?.token;
        if (token == null || token.isEmpty) {
          throw const FormatException('请在设置中重新连接账号');
        }
        final info = await _tracking._inspect(_service, token, id);
        if (!mounted) return;
        final confirm = await prism.showFloatingDialog<bool>(
          context: context,
          child: Center(
            child: Builder(
              builder: (context) => CoveCupertinoAlert(
                title: Text(info.title),
                content: Text(
                  '${_service.label} · ${info.user}\n第 ${_tracking.season} 季绑定此条目，${_done ? '标记看完' : '标记在看'}。${_service == AnimeService.bangumi ? '标记前 $progress 集已看' : '当前进度 ${info.progress ?? 0} 集${info.done ? '（已看完）' : ''}，将改为 $progress 集'}。',
                ),
                actions: [
                  CoveCupertinoAlertAction(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消'),
                  ),
                  CoveCupertinoAlertAction(
                    primary: true,
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('同步'),
                  ),
                ],
              ),
            ),
          ),
        );
        if (confirm != true) return;
        await _tracking._sync(_service, token, id, progress, _done);
        synced = true;
        links[key] = {'id': id, 'uid': info.uid, 'auto': _auto};
        await AnimeTracking._links.save(links, changed: key);
      }
      if (mounted) Navigator.pop(context);
    } on Object catch (error) {
      _error = synced
          ? '远端已同步，本地账号或绑定保存失败'
          : error is FormatException && error.source == null
          ? error.message
          : '同步未完成，请检查网络、账号权限和条目 ID';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget toggle(String label, bool value, ValueChanged<bool> change) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: CoveCupertinoTypography.settingsTitle(context),
                ),
              ),
              CoveCupertinoSwitch(
                value: value,
                onChanged: _busy ? null : change,
              ),
            ],
          ),
        );
    return CoveModalSheetContent(
      title: '关联追番条目',
      subtitle: widget.services.length == 1 ? _service.label : null,
      showDragHandle: !widget.desktop,
      contentPadding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.services.length > 1)
            prism.SegmentedControl<AnimeService>(
              value: _service,
              segments: [
                for (final service in widget.services) (service, service.label),
              ],
              onChanged: (service) {
                if (_busy || service == _service) return;
                setState(() => _service = service);
                _load();
              },
            ),
          const SizedBox(height: 18),
          CoveCupertinoFormSection(
            children: [
              CoveCupertinoInputRow(
                label: '第 ${_tracking.season} 季条目 ID',
                controller: _id,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                placeholder: '请输入条目 ID',
              ),
              CoveCupertinoInputRow(
                label: '已看集数',
                controller: _episodes,
                enabled: !_busy,
                keyboardType: TextInputType.number,
              ),
            ],
          ),
          const SizedBox(height: 16),
          CoveCupertinoFormSection(
            children: [
              toggle('标记看完', _done, (value) => setState(() => _done = value)),
              if (_tracking.season > 0)
                toggle(
                  '本季自动同步',
                  _auto,
                  (value) => setState(() => _auto = value),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: const TextStyle(color: CupertinoColors.systemRed),
              ),
            ),
          CoveCupertinoFormSection(
            children: [
              CoveCupertinoFormAction(
                '核对并同步',
                busy: _busy,
                onPressed: () => _save(),
              ),
              if (_saved)
                CoveCupertinoFormAction(
                  '解除本季关联',
                  destructive: true,
                  onPressed: _busy ? null : () => _save(remove: true),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class AnimeSyncAccountPage extends StatefulWidget {
  const AnimeSyncAccountPage(this.service, {super.key});
  final AnimeService service;
  @override
  State<AnimeSyncAccountPage> createState() => _AnimeSyncAccountPageState();
}

class _AnimeSyncAccountPageState extends State<AnimeSyncAccountPage> {
  final _token = TextEditingController();
  final _client = _AnimeClient();
  AnimeService get service => widget.service;
  AnimeAccount? _account;
  bool _busy = true;
  bool _automatic = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = service;
    _run(() async {
      _account = await AnimeAccount.read(current);
      if (!mounted) return;
      _automatic = await AnimeAccount.automatic(current);
      if (!mounted) return;
      if (_account?.name == '') await _verify(_account!.token);
    });
  }

  @override
  void dispose() {
    _token.dispose();
    _client.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (e) {
      _error = e is FormatException && e.source == null
          ? e.message
          : '操作失败，请检查网络、令牌或本机存储';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify(String token) async {
    if (token.isEmpty) throw const FormatException('请输入访问令牌');
    final name = await _client.verify(service, token);
    if (!mounted) return;
    await coveSecureStorage.write(
      key: service.key,
      value: jsonEncode({'token': token, 'name': name}),
    );
    _account = AnimeAccount(token, name);
    if (mounted) _token.clear();
  }

  Future<void> _disconnect() async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: '清除绑定',
      message: '清除本机的 ${service.label} 账号并停止同步？',
      confirmLabel: '清除绑定',
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    await _run(() async {
      await coveSecureStorage.delete(key: service.key);
      _account = null;
      if (mounted) _token.clear();
    });
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: service.label,
    role: CoveCupertinoPageRole.standard,
    children: [
      Center(
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset(
            'assets/images/${service.name}.png',
            width: 56,
            height: 56,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Center(
        child: Text(
          _account == null
              ? (_busy ? '读取中…' : '未连接')
              : _account!.name.isEmpty
              ? '已连接'
              : '已连接 · ${_account!.name}',
        ),
      ),
      const SizedBox(height: 20),
      CoveCupertinoFormSection(
        title: '账号',
        children: [
          CoveCupertinoInputRow(
            label: '访问令牌',
            controller: _token,
            enabled: !_busy,
            obscureText: true,
            placeholder: _account == null ? '输入访问令牌' : '输入新令牌或留空沿用',
          ),
          CoveCupertinoFormAction(
            '获取访问令牌 ↗',
            onPressed: _busy
                ? null
                : () => _run(() async {
                    final url = service == AnimeService.bangumi
                        ? 'https://next.bgm.tv/demo/access-token'
                        : 'https://anilist.co/settings/developer';
                    if (!await launchUrl(
                      Uri.parse(url),
                      mode: LaunchMode.externalApplication,
                    )) {
                      throw const FormatException('无法打开授权页面');
                    }
                  }),
          ),
        ],
      ),
      const SizedBox(height: 16),
      CoveCupertinoFormSection(
        footer: _error,
        children: [
          CoveCupertinoFormAction(
            '验证并保存',
            busy: _busy,
            onPressed: () => _run(() async {
              final input = _token.text.trim();
              await _verify(input.isEmpty ? _account?.token ?? '' : input);
              if (context.mounted) showCoveFeedback(context, '验证成功，已保存');
            }),
          ),
          if (_account != null)
            CoveCupertinoFormAction(
              '清除绑定',
              destructive: true,
              onPressed: _busy ? null : _disconnect,
            ),
        ],
      ),
      const SizedBox(height: 20),
      CoveCupertinoFormSection(
        title: '同步偏好',
        footer: '仅同步已关联并开启本季自动同步的剧集。',
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Expanded(
                  child: Text('播完自动同步已关联剧集', style: TextStyle(fontSize: 15.5)),
                ),
                CoveCupertinoSwitch(
                  value: _automatic,
                  onChanged: _busy
                      ? null
                      : (value) => _run(() async {
                          await coveSecureStorage.write(
                            key: service.automaticKey,
                            value: '$value',
                          );
                          _automatic = value;
                        }),
                ),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}
