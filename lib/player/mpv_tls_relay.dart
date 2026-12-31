import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/network/cove_http_client.dart';
import '../core/network/webdav_range_proxy.dart';
import '../core/network/parallel_range_proxy.dart';
import 'mpv_network_policy.dart';
import 'relay_socket_stub.dart' if (dart.library.io) 'relay_socket_io.dart';
import 'mpv_online_cache.dart';
import 'playback_startup.dart';

/// MPV 的 TLS 握手被对端拒绝时，用应用的 HTTPS 客户端读取同一媒体。
class MpvTlsRelay {
  MpvTlsRelay(
    this._source,
    this._headers, {
    this.cache,
    this.startup,
    this.onStatus,
    this.parallelProxy,
    this.onRangeStartupFailure,
    http.Client? client,
    DateTime Function()? now,
  }) : _client = client ?? CoveNetworkSecurity.createClient(),
       _now = now ?? DateTime.now;

  final void Function(int)? onStatus;
  final DateTime Function() _now;
  final ParallelRangeProxy? parallelProxy;
  final bool Function()? onRangeStartupFailure;
  Future<void>? _refreshing;
  String? _etag;
  Uri? _resolvedUrl;
  DateTime? _expires;
  Future<void>? _probing;

  final PlaybackStartup? startup;

  final MpvOnlineCache? cache;
  bool _caching = false;
  int _size = 0;

  final Uri _source;
  final Map<String, String> _headers;
  final http.Client _client;
  WebDavRangeProxy? _proxy;
  bool _disposed = false;

  /// 首块兼作 Range 探测，不另发 HEAD，拒绝服务器忽略 Range 的整文件响应。
  Future<void> preloadHead(
    int budget, {
    Future<void> Function(int, Uint8List)? write,
  }) async {
    const block = MpvOnlineCache.blockSize;
    if (budget < block || _disposed) return;
    final first = await _readRange(0, block);
    final size = int.parse(first.headers['content-range']!.split('/').last);
    var consumed = false;
    Future<http.StreamedResponse> fetch(int start, int end, int total) async {
      if (!consumed) {
        consumed = true;
        if (start == 0) return first;
        await first.stream.listen(null).cancel();
      }
      if (_disposed) throw StateError('播放预读已取消');
      return _readRange(start, end, total);
    }

    try {
      if (write == null) {
        if (await cache!.prepare(
          _source,
          _headers,
          first.headers,
          size,
          fetch,
        )) {
          await cache!.preload(budget, Duration.zero, null);
        }
        return;
      }
      for (
        var start = 0;
        start < size && start < budget && !_disposed;
        start += block
      ) {
        final end = (start + block).clamp(0, size < budget ? size : budget);
        final response = await fetch(start, end, size);
        final data = BytesBuilder(copy: false);
        await for (final chunk in response.stream.timeout(
          MpvNetworkPolicy.initialReadTimeout,
        )) {
          if (_disposed || data.length + chunk.length > end - start) {
            throw StateError('预读超过分段上限');
          }
          data.add(chunk);
        }
        if (data.length != end - start) throw StateError('预读分段不完整');
        await write(start, data.takeBytes());
      }
    } finally {
      if (!consumed) await first.stream.listen(null).cancel();
    }
  }

  Future<int> preload(int budget, Duration position, Duration? duration) async {
    await _probe();
    if (!_caching) throw StateError('该媒体无法持久化预读');
    return cache!.preload(budget, position, duration);
  }

  Future<void> _probe() =>
      _probing ??= _prepareRange().onError((Object e, StackTrace stack) {
        _probing = null;
        Error.throwWithStackTrace(e, stack);
      });

  Future<void> _prepareRange() async {
    // 部分上游把从零开始的请求当作整文件下载，用非零偏移确认可定位性。
    final probe = await _readRange(1, 2);
    await probe.stream.listen(null).cancel();
    final size = int.parse(probe.headers['content-range']!.split('/').last);
    if (_disposed) throw StateError('MPV 播放已结束');
    _size = size;
    _etag = probe.headers['etag'];
    _caching =
        await cache?.prepare(
          _source,
          _headers,
          probe.headers,
          size,
          _readRange,
        ) ??
        false;
  }

  Future<int> probeSize() async {
    await _probe();
    return _size;
  }

  Future<Stream<List<int>>> readBytes(int start, int endExclusive) async {
    if (_disposed) return const Stream.empty();
    try {
      final stream = _caching
          ? cache!.read(start, endExclusive)
          : parallelProxy?.open(
                  start,
                  endExclusive,
                  _fetchSegment,
                  retrySingle: (error, offset) =>
                      _retrySingle(error, offset > start),
                ) ??
                (await _readRange(
                  start,
                  endExclusive,
                  _size,
                )).stream.timeout(MpvNetworkPolicy.initialReadTimeout);
      return stream.handleError((Object error) {}, test: _isShutdownError);
    } on Object catch (error) {
      if (_isShutdownError(error)) return const Stream.empty();
      rethrow;
    }
  }

  bool _retrySingle(Object error, bool partial) {
    if (_disposed || error is http.RequestAbortedException) return false;
    final tag = _etag;
    final verified = tag != null && tag.startsWith('"') && tag.endsWith('"');
    final recoverable =
        error is TimeoutException ||
        error is http.ClientException ||
        error is RangeTruncated ||
        isRelaySocketError(error) ||
        error is _RangeFailure &&
            const {200, 416, 502, 504}.contains(error.status);
    final direct =
        recoverable &&
        parallelProxy!.starting &&
        onRangeStartupFailure?.call() == true;
    final retry = recoverable && !direct && (!partial || verified);
    if (retry) _resolvedUrl = null;
    RuntimeDiagnosticLog.instance.record(
      category: RuntimeDiagnosticCategory.playback,
      level: RuntimeDiagnosticLevel.warning,
      event: 'mpv_range_single_fallback',
      fields: {
        'reason': error.runtimeType,
        'retry': retry,
        'direct': direct,
        'partial': partial,
        if (error is _RangeFailure) 'status': error.status,
      },
    );
    return retry;
  }

  Future<Stream<List<int>>> _fetchSegment(
    int from,
    int to,
    Future<void> abort,
  ) async {
    final watch = Stopwatch()..start();
    final proxy = parallelProxy!;
    final startupRead = proxy.starting;
    int? status;
    String? failure;
    try {
      final response = await _readRange(from, to, _size, abort);
      status = response.statusCode;
      if (_etag != null && response.headers['etag'] != _etag) {
        await response.stream.listen(null).cancel();
        throw StateError('分段文件版本已变更');
      }
      return response.stream;
    } catch (error) {
      if (error is _RangeFailure) status = error.status;
      failure = error.runtimeType.toString();
      rethrow;
    } finally {
      RuntimeDiagnosticLog.instance.record(
        category: RuntimeDiagnosticCategory.playback,
        level: RuntimeDiagnosticLevel.info,
        event: 'mpv_range_response',
        verbose: !startupRead && failure == null,
        fields: {
          'elapsed_ms': watch.elapsedMilliseconds,
          'workers': startupRead || proxy.singleOnly ? 1 : proxy.concurrency,
          'region': from == 0
              ? 'head'
              : _size - from <= ParallelRangeProxy.chunkSize
              ? 'tail'
              : 'body',
          'status': ?status,
          'error_type': ?failure,
        },
      );
    }
  }

  bool _isShutdownError(Object? error) {
    return _disposed &&
        error != null &&
        (error is http.ClientException ||
            error is StateError ||
            isRelaySocketError(error));
  }

  Future<Uri> open() async {
    await _probe();
    if (_disposed) throw StateError('MPV 播放已结束');
    final size = _size;
    final file = WebDavProxyFile(name: _source.path, size: size);
    final proxy = WebDavRangeProxy(
      stat: (_) async => file,
      openRead: (_, {start, endExclusive}) =>
          readBytes(start ?? 0, endExclusive ?? size),
    );
    _proxy = proxy;
    return proxy.urlFor(_source);
  }

  Future<http.StreamedResponse> _readRange(
    int start,
    int endExclusive, [
    int? expectedSize,
    Future<void>? abort,
  ]) async {
    if (_disposed) throw StateError('MPV 播放已结束');
    while (_refreshing != null) {
      await _refreshing;
    }
    final cached = _resolvedUrl;
    if (cached != null && _now().isBefore(_expires!)) {
      try {
        final response = await _follow(
          cached,
          start,
          endExclusive,
          expectedSize,
          abort,
        );
        startup?.redirectCache = true;
        if (abort != null) return response;
        return http.StreamedResponse(
          _readCachedBody(response, cached, start, endExclusive, expectedSize),
          response.statusCode,
          headers: response.headers,
          contentLength: response.contentLength,
        );
      } on Object catch (error) {
        if (error is http.RequestAbortedException) rethrow;
        if (identical(cached, _resolvedUrl)) _resolvedUrl = null;
        if (_disposed || error is StateError || error is FormatException) {
          rethrow;
        }
        if (error is _RangeFailure &&
            !const {401, 403, 404, 410}.contains(error.status)) {
          rethrow;
        }
      }
    }
    if (cached == null && _expires == null) {
      return _follow(_source, start, endExclusive, expectedSize, abort);
    }
    if (_refreshing != null ||
        (_resolvedUrl != null && !identical(_resolvedUrl, cached))) {
      return _readRange(start, endExclusive, expectedSize, abort);
    }
    final done = Completer<void>();
    _refreshing = done.future;
    try {
      return await _follow(_source, start, endExclusive, expectedSize, abort);
    } finally {
      _refreshing = null;
      done.complete();
    }
  }

  Stream<List<int>> _readCachedBody(
    http.StreamedResponse response,
    Uri cached,
    int start,
    int end,
    int? size,
  ) async* {
    var offset = start;
    final tag = response.headers['etag'];
    try {
      await for (final chunk in response.stream.timeout(
        MpvNetworkPolicy.initialReadTimeout,
      )) {
        offset += chunk.length;
        if (offset > end) throw StateError('播放分段超过请求长度');
        yield chunk;
      }
      if (offset == end) return;
      throw http.ClientException('播放分段不完整');
    } on Exception {
      if (identical(cached, _resolvedUrl)) _resolvedUrl = null;
      // 已交付的字节不能撤回。只有长度和强 ETag 都可验证时才拼接剩余部分。
      if (_disposed ||
          offset >= end ||
          (offset > start &&
              (size == null ||
                  tag == null ||
                  !tag.startsWith('"') ||
                  !tag.endsWith('"')))) {
        rethrow;
      }
    }
    final resumed = await _follow(_source, offset, end, size);
    if (offset > start && resumed.headers['etag'] != tag) {
      _resolvedUrl = null;
      await resumed.stream.listen(null).cancel();
      throw StateError('播放分段版本已变化');
    }
    await for (final chunk in resumed.stream.timeout(
      MpvNetworkPolicy.initialReadTimeout,
    )) {
      offset += chunk.length;
      if (offset > end) throw StateError('播放分段超过请求长度');
      yield chunk;
    }
    if (offset != end) throw http.ClientException('回源分段不完整');
  }

  Future<http.StreamedResponse> _follow(
    Uri url,
    int start,
    int endExclusive,
    int? expectedSize, [
    Future<void>? abort,
  ]) async {
    DateTime? deadline;
    final range = '$start-${endExclusive - 1}';
    for (var redirects = 0; redirects <= 5; redirects++) {
      if (_disposed) throw StateError('MPV 播放已结束');
      final request = http.AbortableRequest('GET', url, abortTrigger: abort)
        ..followRedirects = false;
      // 跨域只发送播放所需的通用头，避免把服务器会话凭据传给 CDN。
      request.headers.addAll(
        url.origin == _source.origin
            ? _headers
            : MpvNetworkPolicy.requestHeadersFor(const {}),
      );
      request.headers['Accept-Encoding'] = 'identity';
      request.headers['Range'] = 'bytes=$range';
      final response = await _client
          .send(request)
          .timeout(MpvNetworkPolicy.initialReadTimeout);
      startup?.response();
      onStatus?.call(response.statusCode);
      final policy = (response.headers['cache-control'] ?? '').toLowerCase();
      final shortSession = RegExp(r'\bno-(store|cache)\b').hasMatch(policy);
      final match = RegExp(r'(?:^|,)\s*max-age\s*=\s*"?(\d+)')
          .firstMatch(policy);
      final seconds = shortSession
          ? 0
          : (match == null ? 120 : int.tryParse(match[1]!) ?? 0);
      final ttl =
          seconds.clamp(0, 3600) -
          30 -
          (int.tryParse(response.headers['age'] ?? '') ?? 0).clamp(0, 3600);
      final expires = _now().add(Duration(seconds: ttl));
      if (deadline == null || expires.isBefore(deadline)) deadline = expires;
      final epoch = int.tryParse(
        url.queryParameters['expires'] ?? url.queryParameters['exp'] ?? '',
      );
      if (epoch != null && epoch > 0 && epoch < 100000000000) {
        final signed = DateTime.fromMillisecondsSinceEpoch((epoch - 15) * 1000);
        if (signed.isBefore(deadline)) deadline = signed;
      }
      final contentRange = response.headers['content-range'] ?? '';
      final size = int.tryParse(contentRange.split('/').last);
      // 只有已确认长度的完整读取才能直接使用 200，避免拖动后读到文件开头。
      if (response.statusCode == 200 &&
              start == 0 &&
              endExclusive == expectedSize &&
              response.contentLength == expectedSize &&
              contentRange.isEmpty ||
          response.statusCode == 206 &&
              size != null &&
              size >= endExclusive &&
              (expectedSize == null || size == expectedSize) &&
              contentRange.toLowerCase() == 'bytes $range/$size') {
        if (redirects > 0 && url != _source && deadline.isAfter(_now())) {
          _resolvedUrl = url;
          _expires = deadline;
        }

        return response;
      }
      await response.stream.listen(null).cancel();
      final location = response.headers['location'];
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
          location == null) {
        throw _RangeFailure(response.statusCode);
      }
      url = url.resolve(location);
      if (url.scheme != 'https' || url.userInfo.isNotEmpty) {
        throw StateError('MPV 播放地址重定向不安全');
      }
    }
    throw StateError('MPV 播放地址重定向次数过多');
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _resolvedUrl = null;
    try {
      await _proxy?.dispose();
    } finally {
      cache?.close();
      await parallelProxy?.dispose();
      _client.close();
    }
  }
}

class _RangeFailure implements Exception {
  const _RangeFailure(this.status);
  final int status;
  @override
  String toString() => 'MPV 分段读取失败（HTTP $status）';
}
