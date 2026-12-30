import 'dart:async';
import 'dart:io';

import 'package:cove_player/core/network/adaptive_range_prefetch.dart';
import 'package:cove_player/core/network/cove_http_client_io.dart' as network;
import 'package:cove_player/core/network/cove_proxy_route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('仅 IPv6 地址按本地前缀绕过代理', () {
    for (final name in ['fc.example', 'fd.example', 'fe80.example']) {
      expect(isLanProxyDestination(name), isFalse);
    }
    expect(isLanProxyDestination('fd00::1'), isTrue);
    expect(isLanProxyDestination('[fe80::1]'), isTrue);
  });

  test('跳转后按目标域重新选择 SOCKS5 路由', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var hits = 0;
    server.listen((request) async {
      hits++;
      await request.response.redirect(
        Uri.parse('http://localhost:${server.port}/next'),
      );
    });
    final client = network.createClient(
      () => false,
      () => const CoveProxyRoute(
        mode: CoveProxyMode.socks5,
        proxyDomains: ['localhost'],
      ),
    );
    addTearDown(client.close);
    await expectLater(
      client.get(Uri.parse('http://127.0.0.1:${server.port}/')),
      throwsStateError,
    );
    expect(hits, 1);
  });

  for (final tail in [false, true]) {
    test('取消 Range 立即打断等待中的上游，已进入预读：$tail', () async {
      final prefetch = AdaptiveRangePrefetch();
      addTearDown(prefetch.dispose);
      final ready = Completer<void>();
      final cancelled = Completer<void>();
      final upstream = StreamController<List<int>>(
        onListen: ready.complete,
        onCancel: cancelled.complete,
      );
      final stream = await prefetch.openRead(
        resourceToken: 'clip',
        start: 0,
        endExclusive: 1,
        resourceLength: 10,
        openRead: (_, _) async => upstream.stream,
      );
      final delivered = Completer<void>();
      final subscription = stream.listen((_) => delivered.complete());
      await ready.future;
      if (tail) {
        upstream.add([1]);
        await delivered.future;
        await Future<void>.delayed(Duration.zero);
      }
      await subscription.cancel().timeout(const Duration(seconds: 2));
      expect(cancelled.isCompleted, isTrue);
      await upstream.close();
    });
  }
}
