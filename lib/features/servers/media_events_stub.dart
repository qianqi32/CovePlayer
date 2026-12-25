import 'session_controller.dart';

// 浏览器的 WebSocket API 无法设置媒体服务器要求的鉴权请求头。
MediaEventConnections? connectMediaEvents(SessionController session) => null;

abstract interface class MediaEventConnections {
  void update();
  void pause(bool value);
  void dispose();
}
