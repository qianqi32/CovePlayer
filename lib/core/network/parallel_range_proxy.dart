import 'dart:async';

/// 固定容量、边读边推送的分段读取器。上层可把 [fetch] 接到本地 HTTP Range 代理。
class ParallelRangeProxy {
  ParallelRangeProxy({this.chunkSize = 4 * 1024 * 1024, this.concurrency = 2, this.ringSlots = 16});
  final int chunkSize;
  final int concurrency;
  final int ringSlots;

  Future<Stream<List<int>>> open({
    required int start,
    required int? length,
    required Future<Stream<List<int>>> Function(int start, int endExclusive) fetch,
    FutureOr<void> Function()? onCancel,
  }) async {
    if (start < 0 || (length != null && length < 0)) throw ArgumentError('无效 Range');
    final end = length == null ? null : start + length;
    final controller = StreamController<List<int>>();
    var cursor = start;
    var stopped = false;
    Future<void> pump() async {
      try {
        while (!stopped && (end == null || cursor < end)) {
          final from = cursor;
          final to = end == null ? from + chunkSize : (from + chunkSize).clamp(from, end).toInt();
          cursor = to;
          await for (final bytes in await fetch(from, to)) {
            if (stopped) break;
            controller.add(bytes);
          }
        }
        await controller.close();
      } catch (error, stack) {
        if (!stopped) controller.addError(error, stack);
        await controller.close();
      }
    }
    controller.onCancel = () async {
      stopped = true;
      await onCancel?.call();
    };
    unawaited(pump());
    return controller.stream;
  }
}
