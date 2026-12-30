import 'package:http/http.dart' as http;

import '../core/network/cove_http_client.dart';
import '../core/network/webdav_range_proxy.dart';
import 'mpv_network_policy.dart';
import 'mpv_online_cache.dart';
import 'playback_startup.dart';

/// MPV 的 TLS 握手被对端拒绝时，用应用的 HTTPS 客户端读取同一媒体。
class MpvTlsRelay {
  MpvTlsRelay(this._source, this._headers, {this.cache, this.startup});
  final PlaybackStartup? startup;

  final MpvOnlineCache? cache;
  bool _caching = false;
  int _size = 0;

  final Uri _source;
  final Map<String, String> _headers;
  final _client = CoveNetworkSecurity.createClient();
  WebDavRangeProxy? _proxy;
  bool _disposed = false;

  Future<int> preload(int budget, Duration position, Duration? duration) async {
    await _probe();
    if (!_caching) throw StateError('该媒体无法持久化预读');
    return cache!.preload(budget, position, duration);
  }

  Future<void> _probe() async {
    // 部分上游把从零开始的请求当作整文件下载，用非零偏移确认可定位性。
    final probe = await _readRange(1, 2);
    await probe.stream.listen(null).cancel();
    final size = int.parse(probe.headers['content-range']!.split('/').last);
    if (_disposed) throw StateError('MPV 播放已结束');
    _size = size;
    _caching = await cache?.prepare(_source, _headers, probe.headers, size, _readRange) ?? false;
  }

  Future<int> probeSize() async {
    await _probe();
    return _size;
  }

  Future<Stream<List<int>>> readBytes(int start, int endExclusive) async {
    if (_disposed) throw StateError('MPV 播放已结束');
    if (_caching) return cache!.read(start, endExclusive);
    final response = await _readRange(start, endExclusive, _size);
    return response.stream.timeout(MpvNetworkPolicy.initialReadTimeout);
  }

  Future<Uri> open() async {
    await _probe();
    if (_disposed) throw StateError('MPV 播放已结束');
    final size = _size;
    final file = WebDavProxyFile(name: _source.path, size: size);
    final proxy = WebDavRangeProxy(
      stat: (_) async => file,
      openRead: (_, {start, endExclusive}) => readBytes(start ?? 0, endExclusive ?? size),
    );
    _proxy = proxy;
    return proxy.urlFor(_source);
  }

  Future<http.StreamedResponse> _readRange(
    int start,
    int endExclusive, [
    int? expectedSize,
  ]) async {
    var url = _source;
    final range = '$start-${endExclusive - 1}';
    for (var redirects = 0; redirects <= 5; redirects++) {
      final request = http.Request('GET', url)..followRedirects = false;
      // 跨域只发送播放所需的通用头，避免把服务器会话凭据传给 CDN。
      request.headers.addAll(
        url.origin == _source.origin
            ? _headers
            : MpvNetworkPolicy.requestHeadersFor(const {}),
      );
      request.headers['Range'] = 'bytes=$range';
      final response = await _client
          .send(request)
          .timeout(MpvNetworkPolicy.initialReadTimeout);
      startup?.response();
      final contentRange = response.headers['content-range'] ?? '';
      final size = int.tryParse(contentRange.split('/').last);
      // 只有已确认长度的完整读取才能直接使用 200，避免拖动后读到文件开头。
      if (response.statusCode == 200 &&
          start == 0 &&
          endExclusive == expectedSize &&
          response.contentLength == expectedSize &&
          contentRange.isEmpty) {
        return response;
      }
      if (response.statusCode == 206 &&
          size != null &&
          size >= endExclusive &&
          (expectedSize == null || size == expectedSize) &&
          contentRange.toLowerCase() == 'bytes $range/$size') {
        return response;
      }
      await response.stream.listen(null).cancel();
      final location = response.headers['location'];
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
          location == null) {
        throw StateError('MPV 分段读取失败（HTTP ${response.statusCode}）');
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
    cache?.close();
    _client.close();
    await _proxy?.dispose();
  }
}
