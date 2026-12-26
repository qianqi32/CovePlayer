import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// 局域网房间只交换媒体标识和播放状态。每台设备独立打开自己的片源。
class WatchRoom extends ChangeNotifier {
  WatchRoom(this.snapshot, this.apply, this.onFailure);
  final Map<String, dynamic> Function() snapshot;
  final Future<void> Function(Map<String, dynamic>, int) apply;
  final ValueChanged<String> onFailure;
  HttpServer? _listener;
  WebSocket? _socket;
  final _peers = <WebSocket>{};
  WebSocket? _leader;
  final _clock = Stopwatch()..start();
  Timer? _timer;
  int _epoch = 0;
  int _latency = 0;
  bool _applying = false;
  bool _busy = false;
  String? _address;
  Uri? _invite;
  bool get reconnecting => _invite != null && _socket == null;
  bool get busy => _busy;
  String? get address => _address;
  bool get hosting => _listener != null;
  bool get connected => hosting || _socket != null;
  bool get controlling => hosting ? _leader == null : _control;
  bool _control = false;
  int get guests => _peers.length;

  Future<void> connect(String? invite) async {
    if (connected || busy) return;
    _busy = true;
    final epoch = ++_epoch;
    notifyListeners();
    try {
      if (invite == null) {
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
        );
        final local = interfaces
            .expand((i) => i.addresses)
            .where(
              (a) =>
                  a.address.startsWith('192.168.') ||
                  a.address.startsWith('10.') ||
                  RegExp(r'^172\.(1[6-9]|2[0-9]|3[01])\.').hasMatch(a.address),
            )
            .firstOrNull;
        if (local == null) throw const FormatException('请先连接局域网');
        final listener = await HttpServer.bind(local, 0);
        if (epoch != _epoch) {
          await listener.close(force: true);
          return;
        }
        _listener = listener;
        final random = Random.secure();
        final path =
            '/watch/${base64Url.encode(List.generate(18, (_) => random.nextInt(256)))}';
        _address = 'ws://${local.address}:${listener.port}$path';
        listener.listen((req) async {
          if (epoch != _epoch ||
              req.uri.path != path ||
              !WebSocketTransformer.isUpgradeRequest(req) ||
              _peers.length >= 12) {
            req.response.statusCode = 403;
            await req.response.close();
            return;
          }
          try {
            final peer = await WebSocketTransformer.upgrade(req);
            if (epoch != _epoch) {
              await peer.close();
              return;
            }
            _peers.add(peer);
            _listen(peer, epoch);
            notifyListeners();
          } on Object {
            if (epoch == _epoch) onFailure('加入房间失败');
          }
        }, onError: (Object error) => _failed(epoch));
      } else {
        final uri = Uri.tryParse(invite.trim());
        if (uri == null ||
            !['ws', 'wss'].contains(uri.scheme) ||
            uri.host.isEmpty ||
            !uri.path.startsWith('/watch/') ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment) {
          throw const FormatException('请粘贴完整的一起看邀请地址');
        }
        await _join(uri, epoch);
        if (epoch != _epoch) return;
        _invite = uri;
      }
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _tick();
    } finally {
      if (epoch == _epoch) {
        _busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> _join(Uri uri, int epoch) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final peer = await WebSocket.connect(
        uri.toString(),
        customClient: client,
      ).timeout(const Duration(seconds: 12));
      if (epoch != _epoch) {
        await peer.close();
        return;
      }
      _socket = peer;
      _listen(peer, epoch);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _reconnect(int epoch) async {
    _socket = null;
    _control = false;
    _busy = true;
    notifyListeners();
    for (final seconds in [1, 2, 4]) {
      await Future<void>.delayed(Duration(seconds: seconds));
      if (epoch != _epoch) return;
      try {
        await _join(_invite!, epoch);
        if (epoch != _epoch) return;
        _busy = false;
        notifyListeners();
        return;
      } on Exception {
        if (epoch != _epoch) return;
      }
    }
    _failed(epoch);
  }

  void _listen(WebSocket peer, int epoch) {
    peer.pingInterval = const Duration(seconds: 12);
    void lost() {
      if (epoch != _epoch) return;
      if (peer == _socket) {
        unawaited(_reconnect(epoch));
        return;
      }
      if (!_peers.remove(peer)) return;
      if (_leader == peer) _leader = null;
      notifyListeners();
    }

    peer.listen(
      (raw) {
        if (epoch != _epoch || raw is! String || raw.length > 8192) return;
        try {
          final data = jsonDecode(raw);
          if (data is! Map<String, dynamic>) return;
          if (data['ping'] is int) {
            peer.add(jsonEncode({'pong': data['ping']}));
            return;
          }
          if (data['pong'] is int) {
            _latency =
                ((_clock.elapsedMilliseconds - (data['pong'] as int)) ~/ 2)
                    .clamp(0, 1500);
            return;
          }
          if (peer == _socket && data['control'] is bool) {
            _control = data['control'];
            notifyListeners();
            return;
          }
          if (controlling ||
              (hosting && peer != _leader) ||
              data['position'] is! int) {
            return;
          }
          if (hosting) {
            for (final p in _peers) {
              if (p != peer) p.add(raw);
            }
          }
          unawaited(_receive(data, epoch));
        } on FormatException {
          unawaited(peer.close(WebSocketStatus.invalidFramePayloadData));
        }
      },
      onDone: lost,
      onError: (Object error) => lost(),
      cancelOnError: true,
    );
  }

  Future<void> _receive(Map<String, dynamic> data, int epoch) async {
    if (_applying) return;
    _applying = true;
    try {
      await apply(data, _latency);
    } on Object catch (error) {
      if (epoch == _epoch) {
        leave();
        onFailure(error is FormatException ? error.message : '播放同步失败，已退出房间');
      }
    } finally {
      _applying = false;
    }
  }

  void _tick() {
    if (!connected) return;
    final payload = controlling ? jsonEncode(snapshot()) : null;
    for (final peer in [..._peers, ?_socket]) {
      if (peer.readyState != WebSocket.open) continue;
      if (payload != null) {
        peer.add(payload);
      } else if (peer == _socket || peer == _leader) {
        peer.add(jsonEncode({'ping': _clock.elapsedMilliseconds}));
      }
    }
  }

  void handOver() {
    if (!hosting || _peers.isEmpty) return;
    _leader = _leader == null ? _peers.first : null;
    for (final peer in _peers) {
      peer.add(jsonEncode({'control': peer == _leader}));
    }
    notifyListeners();
  }

  void _failed(int epoch) {
    if (epoch != _epoch) return;
    leave();
    onFailure('一起看连接已断开');
  }

  void leave() {
    _epoch++;
    _timer?.cancel();
    _timer = null;
    for (final peer in [..._peers, ?_socket]) {
      unawaited(peer.close());
    }
    _peers.clear();
    _leader = null;
    _socket = null;
    _control = false;
    _busy = false;
    _address = null;
    _invite = null;
    _latency = 0;
    unawaited(_listener?.close(force: true));
    _listener = null;
    notifyListeners();
  }

  @override
  void dispose() {
    leave();
    super.dispose();
  }
}
