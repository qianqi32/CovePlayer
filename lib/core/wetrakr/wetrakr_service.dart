import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../app/app_version.dart';
import '../config/cove_app_config.dart';
import '../storage/cove_secure_storage.dart';
import '../storage/pending_playback.dart';
import 'wetrakr_api.dart';
export 'wetrakr_api.dart' show DeviceCode, WeTrakrPkce, WeTrakrError;

class WeTrakrService extends ChangeNotifier {
  WeTrakrService(
    this.config, {
    http.Client? client,
    PendingPlayback? pending,
    this.isPrivate,
  }) : _api = WeTrakrApi(client),
       _pending = pending ?? PendingPlayback('wetrakr');
  final CoveAppConfig config;
  final bool Function()? isPrivate;
  int _revision = 0;
  int get revision => _revision;
  final WeTrakrApi _api;
  final PendingPlayback _pending;
  static const _key = 'wetrakr_account', _custom = 'wetrakr_custom_id';
  String _customId = '';
  String get customClientId => _customId;
  String get clientId =>
      _customId.isEmpty ? config.wetrakrClientId.trim() : _customId;
  Map<String, dynamic>? _account;
  bool get connected => _account != null && _account!['client_id'] == clientId;
  bool _preferredSync = true;
  bool get preferredSync => connected ? syncEnabled : _preferredSync;
  bool get syncEnabled => connected && _account!['enabled'] == true;
  bool get playbackSyncEnabled =>
      !_disposed && isPrivate?.call() != true && syncEnabled;
  int get pendingCount => _pending.length;
  bool _disposed = false;
  String? syncError;
  Future<void>? _loading;
  Future<void> _queue = Future.value();
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _api.close();
    super.dispose();
  }

  Future<void> load() => _loading ??= _load().catchError((Object e) {
    _loading = null;
    throw e;
  });
  Future<void> _load() async {
    _preferredSync =
        await coveSecureStorage.read(key: 'wetrakr_sync_enabled') != 'false';
    _customId = await coveSecureStorage.read(key: _custom) ?? '';
    final raw = await coveSecureStorage.read(key: _key);
    if (raw != null) {
      try {
        final data = jsonDecode(raw);
        if (data is Map<String, dynamic> &&
            data['access_token'] is String &&
            data['refresh_token'] is String) {
          _account = data;
        }
      } on FormatException {
        syncError = '账户信息损坏，请重新授权';
      }
    }
    if (connected) await _pending.load();
    _changed();
  }

  Future<T> _serial<T>(Future<T> Function() action) {
    final work = _queue.then((_) async {
      await load();
      return action();
    });
    _queue = work.then<void>(
      (_) {},
      onError: (Object e) {
        syncError = e is WeTrakrError ? e.message : 'WeTrakr 连接或存储失败';
        _changed();
      },
    );
    return work;
  }

  Future<void> setCustomClientId(String value) => _serial(() async {
    if (connected) throw const WeTrakrError('请先退出登录');
    await coveSecureStorage.write(key: _custom, value: value.trim());
    _customId = value.trim();
    _changed();
  });
  Future<void> _save(Map<String, dynamic> value) async {
    await coveSecureStorage.write(key: _key, value: jsonEncode(value));
    _account = value;
    syncError = null;
    _changed();
  }

  Future<void> _token(Map data, {bool refresh = false}) async {
    final access = data['access_token'],
        next = data['new_refresh_token'] ?? data['refresh_token'];
    if (access is! String ||
        access.isEmpty ||
        next is! String ||
        next.isEmpty) {
      throw const WeTrakrError('授权响应缺少令牌');
    }
    if (!refresh) {
      await _pending.clear();
      _revision++;
    }
    await _save({
      'client_id': clientId,
      'access_token': access,
      'refresh_token': next,
      'enabled': refresh ? _account!['enabled'] : _preferredSync,
    });
  }

  Future<DeviceCode> deviceCode() => _serial(
    () async => DeviceCode(
      await _api.request(
        clientId,
        '/oauth/device/code',
        body: {'client_id': clientId},
      ),
    ),
  );
  Future<bool> poll(DeviceCode code) => _serial(() async {
    void check() {
      if (code.cancelled || DateTime.now().isAfter(code.expires)) {
        throw const WeTrakrError('激活码已过期或取消');
      }
    }

    check();
    final data = await _api.request(
      clientId,
      '/oauth/device/token',
      body: {'client_id': clientId, 'code': code.code},
    );
    check();
    if (data['pending'] == true) return false;
    await _token(data);
    return true;
  });
  Future<void> exchange(WeTrakrPkce flow, String callback) => _serial(() async {
    await _token(
      await _api.request(
        clientId,
        '/oauth/token',
        body: {
          'client_id': clientId,
          'code': flow.parse(callback),
          'code_verifier': flow.verifier,
        },
      ),
    );
  });
  Future<Map> _authorized(String path, [Map? body]) async {
    if (!connected) throw const WeTrakrError('请先登录');
    Future<Map> send() => _api.request(
      clientId,
      path,
      body: body,
      token: _account!['access_token'],
    );
    try {
      return await send();
    } on WeTrakrError catch (e) {
      if (e.status != 401) rethrow;
    }
    await _token(
      await _api.request(
        clientId,
        '/oauth/token/refresh',
        body: {'refresh_token': _account!['refresh_token']},
      ),
      refresh: true,
    );
    return send();
  }

  Future<String?> accountName() => _serial(() async {
    if (!connected) return null;
    final data = await _authorized('/account/settings');
    final user = data['user'] is Map ? data['user'] as Map : data;
    return (user['username'] ?? user['name'] ?? user['id'] ?? '已连接').toString();
  });
  Future<Map> playing() => _serial(() => _authorized('/scrobble/playing'));
  Future<void> disconnect() => _serial(() async {
    try {
      if (connected) {
        await _api.request(
          clientId,
          '/oauth/logout',
          token: _account!['access_token'],
          body: {'refresh_token': _account!['refresh_token']},
          retry: false,
        );
      }
    } on Object {
      syncError = '远端登出失败，已退出本机账户';
    } finally {
      _revision++;
      _account = null;
      await Future.wait([
        coveSecureStorage.delete(key: _key),
        _pending.clear(),
      ]);
      _changed();
    }
  });
  Future<void> setSync(bool enabled) => _serial(() async {
    await coveSecureStorage.write(
      key: 'wetrakr_sync_enabled',
      value: enabled.toString(),
    );
    _preferredSync = enabled;
    if (!connected) {
      _changed();
      return;
    }
    _revision++;
    await _save({..._account!, 'enabled': enabled});
    if (!enabled) {
      await _pending.clear();
      _changed();
    }
  });
  Future<void> _submit(String key, String path, Map body) async {
    try {
      await _authorized(path, body);
      syncError = null;
    } catch (e) {
      await _pending.update(key, {'path': path, 'body': body});
      syncError = e is WeTrakrError ? e.message : '同步失败，已加入重试队列';
      _changed();
      return;
    }
    if (_pending.length > 0) {
      await _pending.update(key, null);
    }
    _changed();
  }

  Future<void> scrobble(
    String action,
    Map media,
    num progress, {
    required bool incognito,
  }) async {
    if (incognito) return;
    await _serial(() async {
      if (!playbackSyncEnabled) return;
      await _submit(jsonEncode(media), '/scrobble/$action', {
        ...media,
        'app_version': await CoveAppVersion.load(),
        'progress': progress.clamp(0, 100),
      });
    });
  }

  Future<void> history(
    List<Map> records,
    bool watched, {
    required bool incognito,
  }) async {
    if (incognito || records.isEmpty) return;
    return _serial(() async {
      if (!playbackSyncEnabled) return;
      final now = DateTime.now().toUtc().toIso8601String();
      final flags = <String, Object>{
        if (watched) ...{
          'status': 'watched',
          'tracked_at': now,
          'allow_rewatch': false,
        },
      };
      final body = <String, List<Map>>{};
      final shows = <String, List<Map>>{};
      for (final record in records) {
        final movie = record['movie'] as Map?;
        final item = movie ?? record['show'] as Map;
        final episode = record['episode'] as Map?;
        final group = body.putIfAbsent(
          movie == null ? 'shows' : 'movies',
          () => [],
        );
        if (episode == null) {
          group.add({...item, ...flags});
          continue;
        }
        final ids = item['ids'] as Map?;
        final identity = ids != null && ids.isNotEmpty
            ? jsonEncode(
                Map.fromEntries(
                  ids.entries.toList()..sort(
                    (a, b) => a.key.toString().compareTo(b.key.toString()),
                  ),
                ),
              )
            : jsonEncode([item['title'], item['year']]);
        final seasons = shows.putIfAbsent(identity, () {
          final list = <Map>[];
          group.add({...item, 'seasons': list});
          return list;
        });
        final season = episode['season'] as int;
        final existing = seasons
            .where((s) => s['number'] == season)
            .firstOrNull;
        final episodes = existing?['episodes'] as List<Map>? ?? <Map>[];
        if (existing == null) {
          seasons.add({'number': season, 'episodes': episodes});
        }
        if (!episodes.any((e) => e['number'] == episode['number'])) {
          episodes.add({'number': episode['number'], ...flags});
        }
      }
      await _submit(
        'history:${jsonEncode(records)}',
        watched ? '/sync/tracking' : '/sync/tracking/remove/last',
        body,
      );
    }).catchError((Object error) {
      syncError = '观影记录保存失败';
      _changed();
    });
  }

  Future<void> retryPending() async {
    try {
      await _serial(() async {
        if (!playbackSyncEnabled) return;
        for (final entry in _pending.entries) {
          if (!playbackSyncEnabled) return;
          final row = entry.value;
          await _authorized(row['path'], row['body']);
          await _pending.update(entry.key, null);
        }
        syncError = null;
        _changed();
      });
    } catch (e) {
      syncError = e is WeTrakrError ? e.message : '暂时无法补传';
      _changed();
    }
  }
}
