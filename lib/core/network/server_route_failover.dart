import 'dart:async';

/// 只为幂等读取请求提供线路探测与临时切换，写请求不会被自动重放。
class ServerRouteFailover {
  ServerRouteFailover({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final _cooldowns = <String, DateTime>{};
  int _generation = 0;

  Future<T> run<T>({
    required String origin,
    required List<String> routes,
    required bool idempotent,
    required Future<T> Function(String route) request,
    required Future<bool> Function(String route) probe,
    Duration cooldown = const Duration(seconds: 15),
  }) async {
    if (!idempotent) return request(origin);
    final generation = ++_generation;
    Object? lastError;
    for (final route in <String>{origin, ...routes}) {
      final until = _cooldowns[route];
      if (until != null && until.isAfter(_now())) continue;
      try {
        if (route != origin && !await probe(route)) continue;
        final value = await request(route);
        if (generation == _generation) _cooldowns.remove(route);
        return value;
      } on Object catch (error) {
        lastError = error;
        _cooldowns[route] = _now().add(cooldown);
      }
    }
    Error.throwWithStackTrace(lastError ?? StateError('没有可用线路'), StackTrace.current);
  }
}
