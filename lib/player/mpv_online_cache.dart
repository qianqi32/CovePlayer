import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../core/network/cove_http_client.dart';
import 'mpv_cache_store_stub.dart'
    if (dart.library.io) 'mpv_cache_store_io.dart';

class MpvOnlineCache {
  MpvOnlineCache(this.scope, this.limit, {this.onReuse});
  final void Function()? onReuse;
  static final _preloaded = <String>{};
  Set<String>? _adopted;

  static const blockSize = 1024 * 1024;
  static int _active = 0;
  static bool _clearing = false;
  static int hitBytes = 0;
  static int preloadBytes = 0;
  static String status = '尚未使用';
  static Future<int> usage() => MpvCacheStore.usage();
  static Future<void> clear() async {
    if (_active > 0 || _clearing) throw StateError('请先关闭使用缓存的播放器');
    _clearing = true;
    try {
      await MpvCacheStore.trim(0);
      _preloaded.clear();
      hitBytes = preloadBytes = 0;
      status = '已清空';
    } finally {
      _clearing = false;
    }
  }

  final String scope;
  final int limit;
  // MPV 连续短 Range 的起点只差几 KiB，但多个请求会同时读取后面几块。
  // 覆盖当前块、相邻块和代理最多 4 MiB 的前读窗口，避免相互淘汰。
  static const _recentBlockLimit = 6;
  final _recent = <int, Uint8List>{};
  final _pending = <int, Future<Uint8List>>{};
  late final String _key;
  late final int _size;
  late final Future<http.StreamedResponse> Function(int, int, int) _fetch;
  String? _etag;
  bool _registered = false;
  bool _closed = false;
  bool _disk = true;
  int reused = 0;

  void _unregister() {
    if (!_registered) return;
    _registered = false;
    _active--;
  }

  Future<bool> prepare(
    Uri source,
    Map<String, String> headers,
    Map<String, String> response,
    int size,
    Future<http.StreamedResponse> Function(int, int, int) fetch,
  ) async {
    final tag = response['etag'];
    if (tag != null && tag.startsWith('"') && tag.endsWith('"')) _etag = tag;
    final version = source.queryParameters.entries
        .where((e) => e.key.toLowerCase() == 'tag')
        .firstOrNull
        ?.value;
    if (_closed ||
        _clearing ||
        limit <= 0 ||
        (_etag == null && (version == null || version.trim().isEmpty))) {
      status = '未启用或缺少可靠版本标识';
      return false;
    }
    if (_preloaded.length > 128) _preloaded.clear();
    _registered = true;
    _active++;
    _size = size;
    _fetch = fetch;
    final names = headers.keys.toList()..sort();
    final identity = jsonEncode([
      scope,
      source
          .replace(
            queryParameters: {
              for (final entry in source.queryParametersAll.entries)
                if (!const {
                  'api_key',
                  'token',
                  'playsessionid',
                  'x-emby-token',
                  'x-emby-device-id',
                }.contains(entry.key.toLowerCase()))
                  entry.key: entry.value,
            },
          )
          .toString(),
      size,
      _etag,
      for (final name in names) [name, headers[name]],
      CoveNetworkSecurity.ignoreInvalidCertificates,
      CoveNetworkSecurity.routeFor(CoveNetworkService.mediaServer).toJson(),
    ]);
    _key = md5.convert(utf8.encode(identity)).toString();
    try {
      await MpvCacheStore.trim(limit);
      if (_closed) {
        _unregister();
        return false;
      }
      status = '分段缓存已启用';
    } on Object {
      if (_closed) {
        _unregister();
        return false;
      }
      _disk = false;
      status = '磁盘不可用，使用网络读取';
    }
    return _disk && !_closed;
  }

  Future<Uint8List> _load(int offset, bool preload) async {
    final end = min(offset + blockSize, _size);
    final key = '${_key}_$offset.block';
    if (!preload && _adopted == null) {
      final blocks = _preloaded
          .where((block) => block.startsWith('${_key}_'))
          .toSet();
      _preloaded.removeAll(blocks);
      _adopted = blocks;
    }
    if (_disk) {
      try {
        final data = await MpvCacheStore.read(key, end - offset);
        if (_closed) throw StateError('播放已结束');
        if (data != null) {
          if (!preload) {
            hitBytes += data.length;
            if (reused == 0 && _adopted?.contains(key) == true) {
              reused = data.length;
              onReuse?.call();
            }
          }
          if (preload) _preloaded.add(key);
          return data;
        }
      } on Object {
        if (_closed) rethrow;
        status = '缓存读取失败，使用网络读取';
        _disk = false;
      }
    }
    _adopted?.remove(key);
    if (_closed) throw StateError('播放已结束');
    final response = await _fetch(offset, end, _size);
    if (_etag != null && response.headers['etag'] != _etag) {
      await response.stream.listen(null).cancel();
      throw StateError('媒体版本已变化');
    }
    final data = BytesBuilder(copy: false);
    await for (final bytes in response.stream.timeout(
      const Duration(seconds: 30),
    )) {
      if (_closed || data.length + bytes.length > end - offset) {
        throw StateError('分段读取已中止');
      }
      data.add(bytes);
    }
    if (data.length != end - offset) throw StateError('媒体分段不完整');
    final block = data.takeBytes();
    if (_disk && !_closed) {
      try {
        await MpvCacheStore.write(key, block, limit);
        if (_closed) throw StateError('播放已结束');
        if (preload) {
          preloadBytes += block.length;
          _preloaded.add(key);
        } else {
          _preloaded.remove(key);
        }
      } on Object {
        if (_closed) rethrow;
        status = '缓存写入失败，使用网络读取';
        _disk = false;
      }
    }
    return block;
  }

  Future<int> preload(int budget, Duration position, Duration? duration) async {
    final limit = min(_size, budget ~/ blockSize * blockSize);
    if (limit == 0) return 0;
    var head = limit;
    var start = limit;
    if (position > Duration.zero &&
        duration != null &&
        duration > position &&
        limit > blockSize &&
        _size > limit) {
      // 用文件头打开容器，其余预算覆盖估算起播点。变码率偏差由播放器实际 Range 请求纠正。
      head = blockSize;
      final estimate =
          (_size * (position.inMicroseconds / duration.inMicroseconds)).floor();
      final lastStart = (_size - limit + head) ~/ blockSize * blockSize;
      start =
          (estimate ~/ blockSize - 1).clamp(1, lastStart ~/ blockSize) *
          blockSize;
    }
    var bytes = 0;
    await for (final chunk in read(0, head, preload: true)) {
      bytes += chunk.length;
    }
    if (head < limit) {
      await for (final chunk in read(
        start,
        start + limit - head,
        preload: true,
      )) {
        bytes += chunk.length;
      }
    }
    return bytes;
  }

  Stream<List<int>> read(int start, int end, {bool preload = false}) async* {
    for (
      var offset = start ~/ blockSize * blockSize;
      offset < end;
      offset += blockSize
    ) {
      if (_closed) throw StateError('播放已结束');
      var block = _recent.remove(offset);
      if (block == null) {
        final pending = _pending.putIfAbsent(
          offset,
          () => _load(offset, preload),
        );
        try {
          block = await pending;
        } finally {
          if (identical(_pending[offset], pending)) _pending.remove(offset);
        }
        if (_closed) throw StateError('播放已结束');
      }
      if (!preload) {
        _recent[offset] = block;
        if (_recent.length > _recentBlockLimit) {
          _recent.remove(_recent.keys.first);
        }
      }
      if (preload && !_disk) throw StateError('预读无法保存');
      yield Uint8List.sublistView(
        block,
        max(0, start - offset),
        min(block.length, end - offset),
      );
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _recent.clear();
    _unregister();
  }
}
