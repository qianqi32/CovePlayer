import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cove_player/core/network/parallel_range_proxy.dart';
import 'package:cove_player/player/mpv_tls_relay.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  const block = ParallelRangeProxy.chunkSize;
  test('限速 HTTP 并发拉取、非对齐跳播和淘汰回读字节一致', () async {
    final data = Uint8List(block * 4 + 111);
    for (var i = 0; i < data.length; i++) {
      data[i] = i % 251;
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var active = 0, peak = 0;
    final starts = <int>[];
    server.listen((request) async {
      final range = request.headers.value('range')!.substring(6);
      final pair = range.split('-').map(int.parse);
      starts.add(pair.first);
      final response = request.response
        ..statusCode = 206
        ..headers.set('content-range', 'bytes $range/${data.length}');
      active++;
      if (active > peak) peak = active;
      await Future<void>.delayed(const Duration(milliseconds: 15));
      response.add(Uint8List.sublistView(data, pair.first, pair.last + 1));
      await response.close();
      active--;
    });
    final proxy = ParallelRangeProxy(concurrency: 3, capacity: block * 2);
    final relay = MpvTlsRelay(
      Uri.http('127.0.0.1:${server.port}', '/film'),
      {},
      parallelProxy: proxy,
      client: http.Client(),
    );
    addTearDown(relay.dispose);
    await relay.probeSize();
    for (final (start, end) in [
      (0, block * 3),
      (block * 3 + 77, data.length),
      (0, block),
      (block + 43, block * 2 + 55),
    ]) {
      final digest = await md5.bind(await relay.readBytes(start, end)).single;
      expect(digest, md5.convert(Uint8List.sublistView(data, start, end)));
    }
    expect(peak, greaterThan(1));
    expect(starts, contains(block * 3 + 77));
  });
  test('首片立即交付，断开立即中止预取', () async {
    final proxy = ParallelRangeProxy(concurrency: 2, capacity: 0);
    addTearDown(proxy.dispose);
    final cancelled = Completer<void>();
    final first = await proxy.open(0, block * 2, (start, end, abort) async {
      if (start > 0) {
        unawaited(
          abort.then((_) {
            cancelled.complete();
          }),
        );
      }
      return (() async* {
        yield [7];
        await abort;
      })();
    }).first;
    expect(first, [7]);
    await cancelled.future.timeout(const Duration(seconds: 1));
  });
}
