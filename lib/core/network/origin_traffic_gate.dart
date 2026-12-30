import 'dart:async';

class OriginTrafficGate {
  OriginTrafficGate._();
  static final instance = OriginTrafficGate._();
  final _active = <String, int>{};
  final _cooldowns = <String, DateTime>{};
  final _waiters = <String, List<Completer<void>>>{};

  Future<T> run<T>(String origin, Future<T> Function() action, {bool image = false}) async {
    final key = _key(origin, image);
    final until = _cooldowns[origin];
    if (until != null && until.isAfter(DateTime.now())) await Future<void>.delayed(until.difference(DateTime.now()));
    final limit = image ? 6 : 3;
    while ((_active[key] ?? 0) >= limit) {
      final waiter = Completer<void>();
      (_waiters[key] ??= <Completer<void>>[]).add(waiter);
      await waiter.future;
    }
    _active[key] = (_active[key] ?? 0) + 1;
    try {
      return await action();
    } finally {
      _active[key] = ((_active[key] ?? 1) - 1).clamp(0, limit);
      final waiter = _waiters[key]?.isNotEmpty == true ? _waiters[key]!.removeAt(0) : null;
      if (waiter != null && !waiter.isCompleted) waiter.complete();
    }
  }

  void coolDown(String origin, Duration duration) {
    final bounded = duration < const Duration(seconds: 5)
        ? const Duration(seconds: 5)
        : duration > const Duration(seconds: 120)
        ? const Duration(seconds: 120)
        : duration;
    final until = DateTime.now().add(bounded);
    final current = _cooldowns[origin];
    if (current == null || until.isAfter(current)) _cooldowns[origin] = until;
  }

  String _key(String origin, bool image) => '$origin|image';
}
