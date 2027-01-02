import 'dart:async';

import 'package:http/http.dart' as http;

import '../core/network/cove_http_client.dart';
import 'mpv_network_policy.dart';
import 'signed_url_policy.dart';

typedef MpvDirect = ({Uri url, Map<String, String> headers, int? remaining});

class MpvSignedUrlSession {
  MpvSignedUrlSession(
    this.source,
    this.headers,
    this.resume, {
    this.onExhausted,
  });
  final void Function()? onExhausted;
  final Uri source;
  final Map<String, String> headers;
  final Future<void> Function(MpvDirect) resume;
  Timer? _timer;
  bool _busy = false, _closed = false;
  bool get renewing => _busy;
  int _attempts = 0;
  DateTime? _lastSuccess;
  http.Client? _client;

  Future<MpvDirect?> resolve({http.Client? client}) async {
    final c = _client = client ?? CoveNetworkSecurity.createClient();
    try {
      return await _probe(c).timeout(const Duration(seconds: 3));
    } on Exception {
      // 探测失败不改变原始播放入口。
      return null;
    } finally {
      c.close();
      if (identical(_client, c)) _client = null;
    }
  }

  Future<MpvDirect?> _probe(http.Client client) async {
    var url = source;
    var safe = headers;
    var cacheable = true;
    for (var hop = 0; hop <= 5 && !_closed; hop++) {
      final req = http.Request('GET', url)..followRedirects = false;
      req.headers.addAll(safe);
      req.headers['Range'] = 'bytes=0-0';
      req.headers['Accept-Encoding'] = 'identity';
      final response = await client.send(req);
      await response.stream.listen(null).cancel();
      final cc = response.headers['cache-control'] ?? '';
      if (RegExp(
        r'\bno-(store|cache)\b|max-age\s*=\s*"?0\b',
        caseSensitive: false,
      ).hasMatch(cc)) {
        cacheable = false;
      }
      if (response.statusCode == 206 &&
          (response.headers['content-range'] ?? '').startsWith('bytes 0-0/')) {
        if (!cacheable || url.path.toLowerCase().endsWith('.m3u8')) return null;
        return (
          url: url,
          headers: safe,
          remaining: signedUrlRemainingSeconds(
            url,
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ),
        );
      }
      final location = response.headers['location'];
      if (location == null ||
          !const {301, 302, 303, 307, 308}.contains(response.statusCode)) {
        return null;
      }
      final next = url.resolve(location);
      if (next.userInfo.isNotEmpty ||
          !next.hasAuthority ||
          (next.scheme != 'https' &&
              !(url.scheme == 'http' && next.scheme == 'http'))) {
        return null;
      }
      if (next.origin != url.origin) {
        safe = MpvNetworkPolicy.requestHeadersFor(const {});
      }
      url = next;
    }
    return null;
  }

  void schedule(MpvDirect? direct) {
    _timer?.cancel();
    final seconds = direct?.remaining;
    if (!_closed && seconds != null && direct?.url != source) {
      _timer = Timer(
        Duration(seconds: (seconds - 45).clamp(1, 2147483)),
        () => recover('expired'),
      );
    }
  }

  bool recover(String message) {
    if (_closed ||
        !('expired' == message ||
            const {
              401,
              403,
              410,
            }.contains(MpvNetworkPolicy.httpFailureStatus(message)) ||
            RegExp(
              'reconnect.*fail|redirect.*fail|too many redirects',
              caseSensitive: false,
            ).hasMatch(message))) {
      return false;
    }
    if (_busy) return true;
    final last = _lastSuccess;
    if (last != null && DateTime.now().difference(last).inMinutes >= 1) {
      _attempts = 0;
      _lastSuccess = null;
    }
    if (_attempts >= 3) return false;
    _busy = true;
    _timer?.cancel();
    unawaited(_renew());
    return true;
  }

  Future<void> _renew() async {
    try {
      while (!_closed && _attempts < 3) {
        _attempts++;
        final next = await resolve();
        if (_closed) return;
        if (next != null && (next.remaining ?? 46) > 45) {
          await resume(next);
          _lastSuccess = DateTime.now();
          schedule(next);
          return;
        }
        await Future<void>.delayed(Duration(seconds: _attempts));
      }
      if (!_closed) onExhausted?.call();
    } finally {
      _busy = false;
    }
  }

  void close() {
    _closed = true;
    _timer?.cancel();
    _client?.close();
  }
}
