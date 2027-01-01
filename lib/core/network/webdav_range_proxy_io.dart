import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'adaptive_range_prefetch.dart';

class WebDavProxyFile {
  const WebDavProxyFile({
    required this.name,
    required this.size,
    this.isDirectory = false,
  });

  final String name;
  final int size;
  final bool isDirectory;
}

class _WebDavProxyResponse {
  _WebDavProxyResponse(this.response);

  final HttpResponse response;
  StreamIterator<List<int>>? _chunks;
  Future<void>? _sendFuture;
  Future<void>? _closeFuture;

  // HttpResponse.flush 在对端断开后仍可能成功。让套接字通过 addStream
  // 直接传递背压和取消，避免跳播后继续拉取旧 Range 的全部剩余数据。
  Future<void> send(Stream<List<int>> stream) {
    final chunks = StreamIterator(stream);
    _chunks = chunks;
    return _sendFuture = response.addStream(_body(chunks));
  }

  Stream<List<int>> _body(StreamIterator<List<int>> chunks) async* {
    try {
      while (await chunks.moveNext()) {
        yield chunks.current;
      }
    } finally {
      await chunks.cancel();
    }
  }

  Future<void> close() => _closeFuture ??= _close();

  Future<void> _close() async {
    try {
      await _chunks?.cancel();
      await _sendFuture;
    } on Object {
      // send 的调用方负责处理传输错误，解绑后仍须关闭响应。
    }
    try {
      await response.close();
    } on StateError {
      // A concurrent request cleanup may already have closed the response.
    } on HttpException {
      // A committed response may be shorter than its declared length.
    } on SocketException {
      // The player may have closed its connection during cleanup.
    }
  }
}

typedef WebDavProxyStat = Future<WebDavProxyFile> Function(Uri resource);
typedef WebDavProxyOpenRead = Future<Stream<List<int>>> Function(
  Uri resource, {
  int? start,
  int? endExclusive,
});

class WebDavRangeProxy {
  WebDavRangeProxy({required this.stat, required this.openRead});

  final WebDavProxyStat stat;
  final WebDavProxyOpenRead openRead;
  final AdaptiveRangePrefetch _prefetch = AdaptiveRangePrefetch();
  final Map<String, Uri> _resources = {};
  final Map<String, Map<HttpResponse, _WebDavProxyResponse>> _activeResponses =
      {};
  HttpServer? _server;
  var _listening = false;
  var _disposed = false;

  static final _origins = <String, Uri>{};
  static Uri original(Uri url) =>
      url.pathSegments.length == 2 &&
          url.pathSegments.first == 'webdav' &&
          url.host == '127.0.0.1'
      ? _origins[url.pathSegments.last] ?? url
      : url;

  bool get isSupported => true;

  Future<Uri> urlFor(Uri resource) async {
    if (_disposed) {
      throw StateError('The WebDAV range proxy has been disposed.');
    }
    final token = _newToken();
    _resources[token] = resource;
    try {
      final server = await _ensureServer();
      if (_disposed || !_resources.containsKey(token)) {
        throw StateError('The WebDAV range proxy has been disposed.');
      }
      if (!_listening) {
        _listening = true;
        unawaited(_listen(server));
      }
      _origins[token] = resource;
      return Uri(
        scheme: 'http',
        host: InternetAddress.loopbackIPv4.address,
        port: server.port,
        path: '/webdav/$token',
      );
    } catch (_) {
      _resources.remove(token);
      rethrow;
    }
  }

  Future<HttpServer> _ensureServer() async {
    final current = _server;
    if (current != null) return current;
    final bound = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: false,
    );
    if (_disposed) {
      await bound.close(force: true);
      throw StateError('The WebDAV range proxy has been disposed.');
    }
    final installed = _server;
    if (installed != null) {
      await bound.close(force: true);
      return installed;
    }
    _server = bound;
    return bound;
  }

  void release(Uri proxyUrl) {
    final segments = proxyUrl.pathSegments;
    if (segments.length != 2 || segments.first != 'webdav') return;
    final token = segments.last;
    _resources.remove(token);
    _origins.remove(token);
    _prefetch.release(token);
    final responses = _activeResponses.remove(token);
    for (final response
        in responses?.values ?? const <_WebDavProxyResponse>{}) {
      unawaited(response.close());
    }
  }

  Future<void> _listen(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handle(request));
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    String? token;
    _WebDavProxyResponse? activeResponse;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final segments = request.uri.pathSegments;
      token = segments.length == 2 && segments.first == 'webdav'
          ? segments.last
          : null;
      final resource = token == null ? null : _resources[token];
      if (token == null || resource == null || request.uri.hasQuery) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      activeResponse = _WebDavProxyResponse(response);
      (_activeResponses[token] ??= {})[response] = activeResponse;
      if (_resources[token] != resource) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final file = await stat(resource);
      if (_resources[token] != resource) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      if (file.isDirectory || file.size < 0) {
        response.statusCode = HttpStatus.badRequest;
        return;
      }
      final requestedRange = request.method == 'GET'
          ? request.headers.value(HttpHeaders.rangeHeader)
          : null;
      final multipleRanges =
          requestedRange != null &&
          RegExp(
            r'^bytes\s*=\s*\d*-\d*(?:\s*,\s*\d*-\d*)+$',
            caseSensitive: false,
          ).hasMatch(requestedRange.trim());
      final rangeHeader = multipleRanges ? null : requestedRange;
      final range = _parseRange(rangeHeader, file.size);
      if (range == null && rangeHeader != null) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes */${file.size}',
        );
        return;
      }
      final start = range?.$1 ?? 0;
      final endExclusive = range?.$2 ?? file.size;
      response.statusCode = range == null
          ? HttpStatus.ok
          : HttpStatus.partialContent;
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        _contentType(file.name),
      );
      response.contentLength = endExclusive - start;
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      if (range != null) {
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${endExclusive - 1}/${file.size}',
        );
      }
      if (request.method == 'GET' && endExclusive > start) {
        final stream = await _prefetch.openRead(
          resourceToken: token,
          start: start,
          endExclusive: endExclusive,
          resourceLength: file.size,
          openRead: (readStart, readEndExclusive) => openRead(
            resource,
            start: readStart,
            endExclusive: readEndExclusive,
          ),
        );
        if (_resources[token] != resource) {
          await stream.listen((_) {}, onError: (_) {}).cancel();
          response.statusCode = HttpStatus.notFound;
          return;
        }
        await activeResponse.send(stream);
      }
    } on Object {
      try {
        response.statusCode = HttpStatus.badGateway;
        response.headers.removeAll(HttpHeaders.contentRangeHeader);
        response.contentLength = 0;
      } on StateError {
        // A partial response has already been committed and must be closed.
      }
    } finally {
      final active = token == null ? null : _activeResponses[token];
      // release 可能已摘除整组响应，仍需复用本次请求的关闭任务。
      active?.remove(response);
      if (token != null && active?.isEmpty == true) {
        _activeResponses.remove(token);
      }
      await activeResponse?.close();
      if (activeResponse == null) {
        try {
          await response.close();
        } on StateError {
          // A concurrent release may already have closed the response.
        } on SocketException {
          // The player may have closed its connection during cleanup.
        }
      }
    }
  }

  (int, int)? _parseRange(String? value, int length) {
    if (value == null) return null;
    final match = RegExp(
      r'^bytes=(\d*)-(\d*)$',
      caseSensitive: false,
    ).firstMatch(value.trim());
    if (match == null || length <= 0) return null;
    final startText = match.group(1)!;
    final endText = match.group(2)!;
    if (startText.isEmpty) {
      final suffix = int.tryParse(endText);
      if (suffix == null || suffix <= 0) return null;
      return ((length - suffix).clamp(0, length), length);
    }
    final start = int.tryParse(startText);
    final endInclusive = endText.isEmpty ? length - 1 : int.tryParse(endText);
    if (start == null ||
        endInclusive == null ||
        start < 0 ||
        start >= length ||
        endInclusive < start) {
      return null;
    }
    final endExclusive = endInclusive >= length - 1 ? length : endInclusive + 1;
    return (start, endExclusive);
  }

  String _contentType(String name) => switch (_extension(name)) {
    'mp4' || 'm4v' => 'video/mp4',
    'mkv' || 'mka' => 'video/x-matroska',
    'webm' => 'video/webm',
    'mp3' => 'audio/mpeg',
    'aac' => 'audio/aac',
    'flac' => 'audio/flac',
    'ogg' || 'oga' || 'opus' => 'audio/ogg',
    'wav' => 'audio/wav',
    'srt' => 'application/x-subrip',
    'vtt' => 'text/vtt',
    _ => 'application/octet-stream',
  };

  String _extension(String name) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  String _newToken() {
    final random = Random.secure();
    String token;
    do {
      token = base64UrlEncode(
        List<int>.generate(24, (_) => random.nextInt(256)),
      ).replaceAll('=', '');
    } while (_resources.containsKey(token));
    return token;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final token in _resources.keys) {
      _origins.remove(token);
    }
    _resources.clear();
    _prefetch.dispose();
    final responses = [
      for (final active in _activeResponses.values) ...active.values,
    ];
    _activeResponses.clear();
    for (final response in responses) {
      unawaited(response.close());
    }
    _listening = false;
    final server = _server;
    _server = null;
    await server?.close(force: true);
  }
}
