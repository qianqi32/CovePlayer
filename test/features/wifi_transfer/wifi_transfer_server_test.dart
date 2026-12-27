import 'dart:io';
import 'dart:typed_data';

import 'package:cove_player/features/wifi_transfer/wifi_transfer_server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late WifiTransferServer server;
  late HttpClient client;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('wifi-test-');
    server = WifiTransferServer(root);
    await server.start(address: InternetAddress.loopbackIPv4);
    client = HttpClient();
  });
  tearDown(() async {
    client.close(force: true);
    await server.stop();
    server.dispose();
    // Windows 可能稍后才释放刚关闭的文件句柄。
    try {
      await root.delete(recursive: true);
    } on FileSystemException catch (e) {
      if (!Platform.isWindows || e.osError?.errorCode != 145) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await root.delete(recursive: true);
    }
  });
  Future<int> post(
    String name, {
    String? code,
    List<int> bytes = const [1, 2, 3],
    int chunks = 1,
    String path = '/api/upload',
  }) async {
    final request = await client.postUrl(
      server.url.replace(path: path, queryParameters: {'name': name}),
    );
    request.headers.set('x-pair-code', code ?? server.code);
    request.bufferOutput = false;
    for (int i = 0; i < chunks; i++) {
      request.add(bytes);
      await request.flush();
    }
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  }

  test('配对和每次上传均校验临时代码', () async {
    expect(await post('', path: '/api/pair', code: 'bad'), 403);
    expect(await post('', path: '/api/pair'), 200);
    expect(await post('a.mp4', code: 'bad'), 403);
    expect(server.received, isEmpty);
  });
  test('拦截路径穿越、非法后缀与已禁用分类', () async {
    for (final name in ['../a.mp4', r'..\a.mp4', '/a.mp4', 'C:/a.mp4']) {
      expect(await post(name), 400);
    }
    server.allowed.remove(UploadType.subtitle);
    expect(await post('a.ass'), 415);
    expect(await post('a.exe'), 415);
    expect(await root.list().isEmpty, isTrue);
  });
  test('实际分块上传、逐字节检查、同名并发保留文件', () async {
    final bytes = Uint8List.fromList(List.generate(65536, (i) => i % 251));
    expect(await post('电影.mkv', bytes: bytes, chunks: 32), 201);
    final file = File('${root.path}/视频/电影.mkv');
    expect(await file.length(), bytes.length * 32);
    int count = 0;
    await for (final chunk in file.openRead()) {
      for (final value in chunk) {
        if (value != bytes[count++ % bytes.length]) fail('数据不一致');
      }
    }
    expect(await Future.wait([post('电影.mkv'), post('电影.mkv')]), [201, 201]);
    expect(
      server.received.map((f) => f.name),
      unorderedEquals(['电影.mkv', '电影 (1).mkv', '电影 (2).mkv']),
    );
    expect(await file.length(), bytes.length * 32);
  });
  test('分类落盘并释放监听端口', () async {
    for (final (name, folder) in [
      ('a.srt', '字幕'),
      ('a.xml', '弹幕'),
      ('a.ttf', '字体'),
    ]) {
      expect(await post(name), 201);
      expect(await File('${root.path}/$folder/$name').exists(), isTrue);
    }
    final port = server.url.port;
    await server.stop();
    expect(server.active, isFalse);
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    await socket.close();
  });
}
