import 'origin_traffic_gate.dart';

/// 只限制后台请求，前台重试仍由正常的路由和服务器策略处理。
abstract final class PlaybackPreloadGate {
  static final _until = <String, DateTime>{};
  static Object? _owner;
  static String? _server;
  static void Function()? _cancel;

  static bool cooling(String server, [DateTime? time]) {
    final now = time ?? DateTime.now();
    _until.removeWhere((_, end) => !now.isBefore(end));
    final gate = OriginTrafficGate.instance;
    final origin = gate.originFor(server);
    return _until.containsKey(server) ||
        (origin != null && gate.remaining(origin) > Duration.zero);
  }

  static void status(String server, int? code, [DateTime? time]) {
    if (code != 403 && code != 429) return;
    final gate = OriginTrafficGate.instance;
    final origin = gate.originFor(server);
    if (code == 429 && origin != null) {
      if (gate.remaining(origin) == Duration.zero) {
        gate.response(Uri.parse(origin), 429, null);
      }
      return;
    }
    _until[server] = (time ?? DateTime.now()).add(const Duration(seconds: 60));
    if (_server == server) _cancel?.call();
  }

  static bool acquire(
    String server,
    Object owner,
    void Function() cancel, [
    DateTime? time,
  ]) {
    if (_owner != null || cooling(server, time)) return false;
    _owner = owner;
    final gate = OriginTrafficGate.instance;
    gate.onCooldown = (origin) {
      if (gate.originFor(server) == origin) _cancel?.call();
    };
    _server = server;
    _cancel = cancel;
    return true;
  }

  static void release(Object owner) {
    if (!identical(owner, _owner)) return;
    _owner = null;
    OriginTrafficGate.instance.onCooldown = null;
    _server = null;
    _cancel = null;
  }

  static void stopBackground() => _cancel?.call();
}
