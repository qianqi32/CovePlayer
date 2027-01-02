import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../core/network/webdav_range_proxy.dart';
import 'bluray_iso.dart';
import 'bluray_block_cache.dart';
import 'mpv_tls_relay.dart';
import 'platform_channel_contract.dart';

class BlurayStream {
  static const _documents = MethodChannel(CovePlatformChannels.documentTree);
  MpvTlsRelay? _remote;
  File? _local;
  int? _descriptor;
  WebDavRangeProxy? _proxy;
  bool _closed = false;
  final _blocks = <int, BlurayBlockCache>{};
  Map<String, Object>? index;
  List<Duration> chapters = const [];

  Future<Stream<List<int>>> _read(int start, int end) async {
    if (_closed) throw StateError('蓝光播放已结束');
    if (_local != null) return _local!.openRead(start, end);
    return _remote!.readBytes(start, end);
  }

  Stream<List<int>> _clip(List<DiscExtent> parts, int start, int end) async* {
    for (final part in parts) {
      if (end <= 0) break;
      if (start < part.length) {
        yield* await _read(
          part.offset + start.clamp(0, part.length),
          part.offset + end.clamp(0, part.length),
        );
      }
      start -= part.length;
      end -= part.length;
    }
  }

  Future<String> open(
    Uri uri,
    Map<String, String> headers, {
    bool indexed = false,
  }) async {
    final int size;
    if (uri.scheme == 'content' || uri.scheme == 'file') {
      if (uri.scheme == 'content') {
        final fd = await _documents.invokeMethod<int>('openPreviewFile', {
          'uri': uri.toString(),
        });
        if (fd == null) throw const FormatException('无法打开蓝光文件');
        if (_closed) {
          await _documents.invokeMethod<void>('closePreviewFile', fd);
          throw StateError('蓝光播放已结束');
        }
        _descriptor = fd;
        _local = File('/proc/self/fd/$fd');
      } else {
        _local = File.fromUri(uri);
      }
      size = await _local!.length();
    } else if (uri.scheme == 'http' || uri.scheme == 'https') {
      _remote = MpvTlsRelay(uri, headers);
      size = await _remote!.probeSize();
    } else {
      throw const FormatException('蓝光播放需要本地文件或支持分段读取的地址');
    }
    final iso = BlurayIso(size, (offset, length) async {
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in await _read(offset, offset + length)) {
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    });
    final title = await iso.mainTitle();
    if (_closed) throw StateError('蓝光播放已结束');
    chapters = title.chapters;
    List<DiscExtent> parts(Uri key) => title.clips[int.parse(key.path)].extents;
    int length(Uri key) =>
        parts(key).fold(0, (total, part) => total + part.length);
    if (indexed) index = iso.index?.parameters;
    final ts = index != null;
    int outputSize(Uri key) => ts ? length(key) ~/ 192 * 188 : length(key);
    BlurayBlockCache blocks(Uri key) {
      final id = int.parse(key.path);
      if (!_blocks.containsKey(id)) {
        _blocks.clear();
        _blocks[id] = BlurayBlockCache(length(key), (start, end) async {
          final bytes = BytesBuilder(copy: false);
          await for (final chunk in _clip(parts(key), start, end)) {
            bytes.add(chunk);
          }
          if (bytes.length != end - start) {
            throw const FormatException('蓝光读取不完整');
          }
          return bytes.takeBytes();
        });
      }
      return _blocks[id]!;
    }

    final proxy = WebDavRangeProxy(
      stat: (key) async => WebDavProxyFile(
        name: ts ? 'movie.ts' : 'movie.m2ts',
        size: outputSize(key),
      ),
      openRead: (key, {start, endExclusive}) async => ts
          ? blocks(key).transport(start ?? 0, endExclusive ?? outputSize(key))
          : blocks(key).range(start ?? 0, endExclusive ?? length(key)),
    );
    _proxy = proxy;
    final entries = <String>[];
    for (var i = 0; i < title.clips.length; i++) {
      final url = await proxy.urlFor(Uri(path: i.toString()));
      if (ts) return url.toString();
      final clip = title.clips[i];
      // 即使只有一个片段，播放列表的出点也可能早于 M2TS 文件末尾。
      entries.add('$url,${clip.startTicks / 45000},${clip.ticks / 45000}');
    }
    return 'edl://${entries.join(';')}';
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    for (final block in _blocks.values) {
      block.close();
    }
    try {
      await _remote?.dispose();
      await _proxy?.dispose();
    } finally {
      if (_descriptor != null) {
        await _documents.invokeMethod<void>('closePreviewFile', _descriptor);
      }
    }
  }
}
