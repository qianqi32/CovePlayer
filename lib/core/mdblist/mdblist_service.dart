import 'dart:async';

import 'package:flutter/foundation.dart';

import '../network/cove_http_client.dart';
import '../storage/cove_secure_storage.dart';
import 'mdblist_batch_queue.dart';
import 'mdblist_cache.dart';
import 'mdblist_client.dart';
import 'mdblist_models.dart';
import 'mdblist_credentials.dart';

class MdblistService extends ChangeNotifier {
  static final shared = MdblistService();
  final _transport = CoveNetworkSecurity.createClient();
  final _queue = MdblistBatchQueue();
  final _pending = <String, Map<int, Completer<List<MdblistRating>>>>{};
  Timer? _timer;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  MdblistCache? _cache;
  MdblistClient? _client;
  int? _until;
  int _generation = 0;
  DateTime? _retry;
  bool get enabled => _client != null;
  String get status {
    final c = _client;
    if (c == null) return '未连接';
    final label = c.accessToken != null ? '已授权' : '使用个人 API Key';
    if (c.cooling) return '$label · 额度冷却中';
    return c.remaining == null
        ? label
        : '$label · 剩余 ${c.remaining}/${c.limit ?? "—"}';
  }

  Future<void> initialize() {
    if (_until != null && DateTime.now().millisecondsSinceEpoch >= _until!) {
      _loading = null;
      _until = null;
    }
    return _loading ??= _load(_generation)
        .onError((Object e, StackTrace stack) {
          _loading = null;
          Error.throwWithStackTrace(e, stack);
        });
  }

  Future<void> _load(int generation) async {
    var data = await MdblistCredentials.read();
    if (generation != _generation ||
        data['token'] == null && data['key'] == null) {
      return;
    }
    if (data['until'] != null &&
        data['until'] <= DateTime.now().millisecondsSinceEpoch + 60000) {
      final response = await MdblistOAuth(_transport).refresh(data['refresh']);
      if (generation != _generation) return;
      await (_writes = _writes.then(
        (_) => MdblistCredentials.save(response, previous: data['refresh']),
      ));
      data = await MdblistCredentials.read();
    }
    final rows = await MdblistCache.store.read();
    if (generation != _generation) return;
    _cache = MdblistCache(rows);
    _client = MdblistClient(
      _transport,
      accessToken: data['token'],
      apiKey: data['key'],
    );
    _until = (data['until'] as int?)?.toInt();
    if (_until != null) _until = _until! - 60000;
  }

  Future<void> configure({String? apiKey, Map? tokens}) async {
    _generation++;
    _client = null;
    _cache = null;
    _until = null;
    _retry = null;
    _loading = null;
    await _writes.catchError((Object _) {});
    _writes = Future.value();
    if (tokens != null) {
      await MdblistCredentials.save(tokens);
    } else if (apiKey != null) {
      await coveSecureStorage.write(
        key: MdblistCredentials.personal,
        value: apiKey,
      );
    } else {
      await MdblistCredentials.clear();
      await MdblistCache.store.clear();
    }
    await initialize();
    notifyListeners();
  }

  Future<List<MdblistRating>> ratings(
    String type,
    int id, {
    bool visible = false,
  }) async {
    try {
      if (_retry?.isAfter(DateTime.now()) ?? false) {
        return _cache?.get('$type:$id') ?? [];
      }
      await initialize();
      if (!enabled) return [];
      final hit = _cache!.get('$type:$id');
      if (hit != null) return hit;
      if (_client!.cooling) return [];
      if (!visible) {
        await _fetch(type, [id], true);
        return _cache?.get('$type:$id') ?? [];
      }
      final pending = _pending.putIfAbsent(type, () => {});
      _timer ??= Timer(const Duration(milliseconds: 150), _flush);
      return await pending
          .putIfAbsent(id, Completer<List<MdblistRating>>.new)
          .future;
    } catch (_) {
      _retry = DateTime.now().add(const Duration(seconds: 30));
      return [];
    }
  }

  Future<void> _flush() async {
    _timer = null;
    final work = Map.of(_pending);
    _pending.clear();
    final cache = _cache;
    for (final entry in work.entries) {
      try {
        if (cache == null) continue;
        for (final batch in _queue.take(
          mediaType: entry.key,
          ids: entry.value.keys,
          cache: cache,
        )) {
          if (cache != _cache || _client!.cooling) break;
          await _fetch(batch.mediaType, batch.ids, false);
        }
      } catch (_) {
        _retry = DateTime.now().add(const Duration(seconds: 30));
      } finally {
        for (final item in entry.value.entries) {
          item.value.complete(_cache?.get('${entry.key}:${item.key}') ?? []);
        }
      }
    }
  }

  Future<void> _fetch(String type, List<int> ids, bool detail) async {
    final cache = _cache!;
    final result = await _client!.fetch(type, ids, detail: detail);
    if (_cache != cache) return;
    for (final id in ids) {
      cache.put('$type:$id', result[id] ?? []);
    }
    final rows = Map.of(cache.rows);
    await (_writes = _writes
        .catchError((Object _) {})
        .then((_) => MdblistCache.store.save(rows)));
  }
}
