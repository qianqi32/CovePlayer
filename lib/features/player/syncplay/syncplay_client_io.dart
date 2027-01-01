import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'syncplay_codec.dart';
import 'syncplay_models.dart';

class SyncplayClient {
  SyncplayClient(this.config, {required this.onEnvelope, required this.onError, this.onState}) : _state = SyncplayConnectionState.disconnected;
  final SyncplayConfig config;
  final void Function(SyncplayEnvelope envelope) onEnvelope;
  final void Function(Object error) onError;
  final void Function(SyncplayConnectionState state)? onState;
  Socket? _socket;
  StreamSubscription<String>? _subscription;
  Timer? _retryTimer;
  SyncplayConnectionState _state;
  int _attempt = 0;
  SyncplayConnectionState get state => _state;

  Future<void> connect() async {
    _retryTimer?.cancel();
    _setState(SyncplayConnectionState.connecting);
    try {
      var socket = await Socket.connect(config.host, config.port, timeout: const Duration(seconds: 10));
      if (config.useTls) {
        socket.write(SyncplayCodec.line(SyncplayCodec.startTls()));
        await socket.flush();
        final first = await _readFirstLine(socket);
        final response = jsonDecode(first) as Map<String, dynamic>;
        if (SyncplayCodec.decode(response).tls != true) { socket.destroy(); throw const FormatException('服务器未同意 StartTLS，已拒绝降级连接'); }
        socket = await SecureSocket.secure(socket, host: config.host, onBadCertificate: (_) => false);
      }
      _socket = socket;
      _attempt = 0;
      _setState(SyncplayConnectionState.connected);
      _write(SyncplayCodec.hello(config));
      _subscription = socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).listen(_onLine, onError: _lost, onDone: _lost);
    } catch (error) { _lost(error); rethrow; }
  }

  Future<String> _readFirstLine(Socket socket) {
    final completer = Completer<String>();
    late StreamSubscription<List<int>> subscription;
    var text = '';
    subscription = socket.listen((chunk) {
      text += utf8.decode(chunk, allowMalformed: false);
      final index = text.indexOf('\n');
      if (index >= 0 && !completer.isCompleted) {
        final line = text.substring(0, index).replaceFirst(RegExp(r'\r$'), '');
        completer.complete(line);
        subscription.cancel();
      }
    }, onError: completer.completeError);
    return completer.future.timeout(const Duration(seconds: 10));
  }

  Future<void> disconnect() async { _retryTimer?.cancel(); await _subscription?.cancel(); _subscription = null; _socket?.destroy(); _socket = null; _setState(SyncplayConnectionState.disconnected); }
  void sendFile(String name, double duration) => _write(SyncplayCodec.setFile(name, duration));
  void setReady(bool ready) => _write(SyncplayCodec.setReady(ready));
  void sendChat(String message) => _write(SyncplayCodec.chat(message));
  void sendState({required double position, required bool paused, bool? doSeek, int? clientIgnore, int? serverIgnore}) => _write(SyncplayCodec.state(position: position, paused: paused, doSeek: doSeek, clientIgnore: clientIgnore, serverIgnore: serverIgnore));
  void _write(Map<String, dynamic> value) { final socket = _socket; if (socket == null) return; socket.write(SyncplayCodec.line(value)); }
  void _onLine(String line) { if (utf8.encode(line).length > SyncplayCodec.maxLineBytes) return _lost(const FormatException('Syncplay 报文超过 32 KiB')); try { onEnvelope(SyncplayCodec.decode(jsonDecode(line) as Map<String, dynamic>)); } catch (error) { onError(error); } }
  void _lost([Object? error]) { if (error != null) onError(error); _socket?.destroy(); _socket = null; if (_state == SyncplayConnectionState.disconnected) return; _setState(SyncplayConnectionState.reconnecting); if (++_attempt > 4) { _setState(SyncplayConnectionState.disconnected); return; } final seconds = 1 << (_attempt - 1); _retryTimer = Timer(Duration(seconds: seconds), () { connect().catchError((_) {}); }); }
  void _setState(SyncplayConnectionState value) { _state = value; onState?.call(value); }
}
