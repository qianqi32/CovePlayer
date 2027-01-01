/// 同一会话的连接故障共享探测，只有最新一轮成功读取可以提交线路。
class ServerRouteFailover {
  final _pending = <String, Future<String?>>{};
  final _generation = <String, int>{};

  void invalidate(String session) {
    _pending.remove(session);
    _generation[session] = (_generation[session] ?? 0) + 1;
  }

  Future<T> read<T>({
    required String session,
    required String? instanceId,
    required List<String> routes,
    required Future<T> Function(String) request,
    required bool Function(Object) transportFailure,
    required Future<String?> Function(String) probe,
    required Future<void> Function(String) commit,
  }) async {
    final generation = _generation[session] ?? 0;
    final origin = routes.first;
    try {
      return await request(origin);
    } catch (error) {
      if (!transportFailure(error) ||
          generation != (_generation[session] ?? 0)) {
        rethrow;
      }
      final next = await _pending.putIfAbsent(session, () async {
        final live = await probe(origin);
        if (live != null) {
          return instanceId == null || instanceId == live ? origin : null;
        }
        if (instanceId == null || instanceId.isEmpty) return null;
        for (final route in routes.skip(1)) {
          if (await probe(route) == instanceId) return route;
        }
        return null;
      });
      if (generation != (_generation[session] ?? 0)) rethrow;
      if (next == null) {
        _pending.remove(session);
        rethrow;
      }
      try {
        final result = await request(next);
        if (next != origin && generation == (_generation[session] ?? 0)) {
          invalidate(session);
          await commit(next);
        }
        return result;
      } finally {
        if (generation == (_generation[session] ?? 0)) _pending.remove(session);
      }
    }
  }
}
