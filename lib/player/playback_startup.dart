/// 只保留单次播放的单调时钟与标量，不接收媒体地址或鉴权信息。
class PlaybackStartup {
  PlaybackStartup([Stopwatch? clock]) : clock = clock ?? (Stopwatch()..start());

  final Stopwatch clock;
  int? redirectMs;
  int? negotiationMs;
  int? _engineStart;
  int? _opened;
  int? _response;
  bool detailPrewarm = false;
  bool redirectCache = false;
  bool headCache = false;

  void beginEngine() => _engineStart ??= clock.elapsedMilliseconds;
  void opening() => _opened ??= clock.elapsedMilliseconds;
  void response() => _response ??= clock.elapsedMilliseconds;

  Future<T> negotiate<T>(Future<T> Function() request) async {
    final start = clock.elapsedMilliseconds;
    try {
      return await request();
    } finally {
      negotiationMs = (negotiationMs ?? 0) + clock.elapsedMilliseconds - start;
    }
  }

  Map<String, Object> finish() {
    clock.stop();
    final total = clock.elapsedMilliseconds;
    final engine = _engineStart;
    final open = _opened;
    final http = _response;
    return Map.unmodifiable({
      't_negotiate': negotiationMs ?? 'n/a',
      't_engine_init': engine == null || open == null ? 'n/a' : open - engine,
      't_http_response': http == null
          ? 'n/a'
          : http - (open != null && open <= http ? open : engine ?? 0),
      't_redirect': ?redirectMs,
      't_first_frame': open == null ? 'n/a' : total - open,
      't_total': total,
      'detail_prewarm': detailPrewarm,
      'redirect_cache': redirectCache,
      'head_cache': headCache,
    });
  }
}
