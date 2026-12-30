/// 只限制后台请求，前台重试仍由正常的路由和服务器策略处理。
abstract final class PlaybackPreloadGate {
  static final _until = <String, DateTime>{};
  static Object? _owner;
  static String? _server;
  static void Function()? _cancel;

  static bool cooling(String server, [DateTime? time]) {
    final now = time ?? DateTime.now();
    _until.removeWhere((_, end) => !now.isBefore(end));
    return _until.containsKey(server);
  }

  static void status(String server, int? code, [DateTime? time]) {
    if (code != 403 && code != 429 && code != 503) return;
    _until[server] = (time ?? DateTime.now()).add(
      code == 503 ? const Duration(seconds: 15) : const Duration(seconds: 60),
    );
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
    _server = server;
    _cancel = cancel;
    return true;
  }

  static void release(Object owner) {
    if (!identical(owner, _owner)) return;
    _owner = null;
    _server = null;
    _cancel = null;
  }

  static void stopBackground() => _cancel?.call();
}
