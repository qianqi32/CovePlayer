import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/network/cove_http_client.dart';
import 'player_engine.dart';
import 'subtitle_playback_policy.dart';

/// 每次打开媒体独享一份缓存，切集后旧任务只可访问原目录。
class MdkSubtitleCache {
  MdkSubtitleCache({
    this._client,
    this.temporaryDirectory = getTemporaryDirectory,
  });

  final Future<Directory> Function() temporaryDirectory;
  http.Client? _client;
  final _files = <String, Future<String>>{};
  Future<Directory>? _subtitleDirectoryFuture;
  var _subtitleFileSequence = 0;
  var _disposed = false;

  Future<String> pathFor(PlayerSubtitle subtitle) async {
    if (_disposed) throw StateError('Playback was replaced');
    final uri = subtitle.url;
    if (uri.scheme == 'file') return File.fromUri(uri).path;
    if (uri.scheme != 'http' && uri.scheme != 'https') return uri.toString();
    final key = uri.toString();
    final pending = _files.putIfAbsent(key, () => _download(subtitle));
    try {
      return await pending;
    } catch (_) {
      if (identical(_files[key], pending)) _files.remove(key);
      rethrow;
    }
  }

  Future<Directory> _createDirectory() async {
    try {
      return await (await temporaryDirectory()).createTemp(
        'cove_mdk_subtitles_',
      );
    } catch (_) {
      _subtitleDirectoryFuture = null;
      rethrow;
    }
  }

  Future<String> _download(PlayerSubtitle subtitle) async {
    final client = _client ??= CoveNetworkSecurity.createClient();
    final response = await client
        .get(subtitle.url)
        .timeout(const Duration(seconds: 30));
    if (_disposed) throw StateError('Playback was replaced');
    if (response.statusCode != 200) {
      throw StateError(
        'MDK subtitle download failed (HTTP ${response.statusCode})',
      );
    }
    final bytes = response.bodyBytes;
    if (bytes.isEmpty ||
        bytes.length > SubtitlePlaybackPolicy.maximumSubtitleBytes) {
      throw const FormatException('MDK subtitle size is invalid');
    }
    final directory = await (_subtitleDirectoryFuture ??= _createDirectory());
    if (_disposed) throw StateError('Playback was replaced');
    final codec = subtitle.codec?.toLowerCase();
    final extension = switch (codec) {
      'subrip' => 'srt',
      'webvtt' => 'vtt',
      'ssa' => 'ass',
      'srt' || 'vtt' || 'ass' || 'sup' => codec!,
      _ => 'subtitle',
    };
    final file = File.fromUri(
      directory.uri.resolve('external-${++_subtitleFileSequence}.$extension'),
    );
    await file.writeAsBytes(bytes, flush: true);
    if (_disposed) throw StateError('Playback was replaced');
    return file.path;
  }

  Future<void> dispose() async {
    _disposed = true;
    _client?.close();
    // 等待已开始的写入退出，下载错误已由选轨调用方处理。
    await Future.wait(
      _files.values.map(
        (future) => future.then<void>((_) {}, onError: (_, _) {}),
      ),
    );
    _files.clear();
    final directory = await _subtitleDirectoryFuture;
    _subtitleDirectoryFuture = null;
    if (directory != null) await directory.delete(recursive: true);
  }
}
