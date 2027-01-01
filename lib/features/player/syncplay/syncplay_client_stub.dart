import 'syncplay_models.dart';
import 'syncplay_codec.dart';

class SyncplayClient {
  SyncplayClient(SyncplayConfig config, {required void Function(Object error) onError, void Function(SyncplayEnvelope envelope)? onEnvelope, void Function(SyncplayConnectionState state)? onState});
  SyncplayConnectionState get state => SyncplayConnectionState.disconnected;
  Future<void> connect() => Future.error(UnsupportedError('浏览器暂不支持 Syncplay TCP 房间'));
  Future<void> disconnect() async {}
  void sendState({required double position, required bool paused, bool? doSeek, int? clientIgnore, int? serverIgnore}) {}
  void sendFile(String name, double duration) {}
  void setReady(bool ready) {}
  void sendChat(String message) {}
}
