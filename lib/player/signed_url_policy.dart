int? signedUrlRemainingSeconds(Uri uri, int nowSeconds) {
  final p = {
    for (final e in uri.queryParameters.entries)
      e.key.toLowerCase(): e.value.trim(),
  };
  int? remaining;
  void add(int? epoch) {
    if (epoch == null || epoch < 1000000000 || epoch > 9999999999) return;
    final delta = epoch - nowSeconds;
    if (remaining == null || delta < remaining!) remaining = delta;
  }

  int? stamp(String? raw) {
    final n = int.tryParse(raw ?? '');
    return n != null && n >= 1000000000000 ? n ~/ 1000 : n;
  }

  for (final key in const [
    'expires',
    'exp',
    'expire',
    'e',
    'expire_time',
    'expiretime',
    'x-oss-expires',
    'etime',
  ]) {
    add(stamp(p[key]));
  }
  add(stamp(p['auth_key']?.split('-').first));
  final ws = p['wsabstime']?.replaceFirst(RegExp('^0x'), '') ?? '';
  add(int.tryParse(ws, radix: ws.length == 8 ? 16 : 10));
  final ttl = const ['ttl', 'valid', 'duration', 'expire_in', 'timeout']
      .map((k) => int.tryParse(p[k] ?? ''))
      .whereType<int>()
      .where((v) => v >= 0 && v <= 2147483647)
      .firstOrNull;
  for (final key in const ['t', 'ts', 'timestamp']) {
    final t = stamp(p[key]);
    if (t != null && (ttl != null || t > nowSeconds + 60)) add(t + (ttl ?? 0));
  }
  final aws = DateTime.tryParse(p['x-amz-date'] ?? '');
  final duration = int.tryParse(p['x-amz-expires'] ?? '');
  if (aws != null && duration != null) {
    add(aws.millisecondsSinceEpoch ~/ 1000 + duration);
  }
  return remaining;
}
