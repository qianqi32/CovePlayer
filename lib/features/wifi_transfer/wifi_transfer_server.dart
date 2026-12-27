import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'wifi_transfer_html.dart';

enum UploadType {
  video('视频', {'mp4', 'mkv', 'mov', 'avi', 'ts', 'm2ts', 'webm', 'flv'}),
  subtitle('字幕', {'srt', 'ass', 'ssa', 'vtt', 'sup'}),
  danmaku('弹幕', {'xml', 'json'}),
  font('字体', {'ttf', 'otf', 'ttc'});

  const UploadType(this.label, this.extensions);
  final String label;
  final Set<String> extensions;
}

typedef ReceivedFile = ({String name, int size, UploadType type});

class WifiTransferServer extends ChangeNotifier {
  WifiTransferServer(this.root);
  final Directory root;
  final allowed = UploadType.values.toSet();
  final received = <ReceivedFile>[];
  final _pending = <Future<void>>{};
  HttpServer? _server;
  String _code = '';
  String get code => _code;
  Uri get url =>
      Uri(scheme: 'http', host: _server!.address.address, port: _server!.port);
  bool get active => _server != null;
  static Future<InternetAddress> _lan() async {
    final interfaces = (await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    )).toList();
    interfaces.sort((a, b) => _priority(a).compareTo(_priority(b)));
    for (final network in interfaces) {
      for (final address in network.addresses) {
        final b = address.rawAddress;
        if (!address.isLoopback &&
            !address.isLinkLocal &&
            (b[0] == 10 ||
                b[0] == 192 && b[1] == 168 ||
                b[0] == 172 && b[1] >= 16 && b[1] <= 31)) {
          return address;
        }
      }
    }
    throw StateError('请连接局域网后再开启传输');
  }

  static int _priority(NetworkInterface network) =>
      RegExp(
        r'wlan|wi-fi|无线|^en0$',
        caseSensitive: false,
      ).hasMatch(network.name)
      ? 0
      : 1;
  Future<void> start({InternetAddress? address}) async {
    if (active) throw StateError('传输已开启');
    await root.create(recursive: true);
    final server = await HttpServer.bind(address ?? await _lan(), 0);
    _server = server;
    _code = (100000 + Random.secure().nextInt(900000)).toString();
    server.listen((request) {
      final task = _handle(request, server);
      _pending.add(task);
      unawaited(task.whenComplete(() => _pending.remove(task)));
    });
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _code = '';
    await server?.close(force: true);
    await Future.wait(_pending.toList());
  }

  Future<void> _handle(HttpRequest request, HttpServer server) async {
    final response = request.response;
    var replied = false;
    void reply(int status, String text) {
      replied = true;
      response.statusCode = status;
      response.write(text);
    }

    try {
      response.headers.set('Cache-Control', 'no-store');
      response.headers.set('X-Content-Type-Options', 'nosniff');
      response.headers.contentType = ContentType.text;
      if (request.method == 'GET' && request.uri.path == '/') {
        response.headers.contentType = ContentType.html;
        reply(200, wifiTransferHtml);
        return;
      }
      if (server != _server ||
          request.method != 'POST' ||
          request.headers.value('x-pair-code') != code) {
        reply(403, '配对码错误或已过期');
        return;
      }
      if (request.uri.path == '/api/pair') {
        reply(200, '已连接');
        return;
      }
      if (request.uri.path != '/api/upload') {
        reply(404, '未知请求');
        return;
      }
      final name = request.uri.queryParameters['name']?.trim() ?? '';
      final dot = name.lastIndexOf('.');
      if (dot <= 0 ||
          name.contains('..') ||
          RegExp(
            r'[\\/:*?"<>|\x00-\x1f]|^(con|prn|aux|nul|com\d|lpt\d)\.',
            caseSensitive: false,
          ).hasMatch(name) ||
          utf8.encode(name).length > 240) {
        reply(400, '无效文件名');
        return;
      }
      final type = UploadType.values
          .where(
            (t) => t.extensions.contains(name.substring(dot + 1).toLowerCase()),
          )
          .firstOrNull;
      if (type == null || !allowed.contains(type)) {
        reply(415, '该类型未开启或不支持');
        return;
      }
      final directory = Directory('${root.path}/${type.label}');
      await directory.create();
      if (await FileSystemEntity.type(directory.path, followLinks: false) !=
              FileSystemEntityType.directory ||
          await directory.parent.resolveSymbolicLinks() !=
              await root.resolveSymbolicLinks()) {
        reply(400, '无效目录');
        return;
      }
      final temp = await root.createTemp('.incoming-');
      File? target;
      try {
        final partial = File('${temp.path}/upload.part');
        final sink = await partial.open(mode: FileMode.write);
        int size = 0;
        try {
          await for (final chunk in request) {
            if (_server != server) throw const HttpException('传输已停止');
            await sink.writeFrom(chunk);
            size += chunk.length;
          }
        } finally {
          await sink.close();
        }
        if (size == 0 ||
            request.contentLength >= 0 && size != request.contentLength) {
          reply(400, '上传内容为空或不完整');
          return;
        }
        if (_server != server || !allowed.contains(type)) {
          reply(403, '传输已停止');
          return;
        }
        var actual = name;
        for (int i = 1; ; i++) {
          final file = File('${directory.path}/$actual');
          try {
            await file.create(exclusive: true);
            target = file;
            break;
          } on PathExistsException {
            actual = '${name.substring(0, dot)} ($i)${name.substring(dot)}';
          }
        }
        await partial.rename(target.path);
        target = null;
        received.add((name: actual, size: size, type: type));
        if (active) notifyListeners();
        reply(201, actual);
      } finally {
        if (target != null) await target.delete();
        await temp.delete(recursive: true);
      }
    } catch (e) {
      if (active && !replied) {
        response.statusCode = 500;
        response.write('接收失败，请检查磁盘空间和写入权限');
      }
    } finally {
      try {
        await response.close();
      } on IOException {
        /* 客户端已断开。 */
      }
    }
  }
}
