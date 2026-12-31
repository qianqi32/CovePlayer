import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'ring_disk_cache.dart';
import 'webdav_range_proxy.dart';
import 'cove_proxy_route.dart';

typedef RangeFetch = Future<Stream<List<int>>> Function(
  int start,
  int end,
  Future<void> abort,
);

class RangeTruncated implements Exception {
  const RangeTruncated();

  @override
  String toString() => '分段提前结束';
}

class ParallelRangeProxy {
  ParallelRangeProxy({
    required this.concurrency,
    required int capacity,
    this.firstFrameReady,
  }) : _disk = RingDiskCache(capacity ~/ chunkSize, chunkSize) {
    if (concurrency < 2 || concurrency > 4) {
      throw ArgumentError.value(concurrency);
    }
  }
  static bool supports(Uri url) {
    final source = WebDavRangeProxy.original(url);
    return const {'http', 'https'}.contains(source.scheme) &&
        !isLanProxyDestination(source.host) &&
        !RegExp(r'\.(m3u8|mpd)$', caseSensitive: false).hasMatch(source.path);
  }

  static const chunkSize = 4 * 1024 * 1024;
  static const idle = Duration(seconds: 20);
  static const startupIdle = Duration(seconds: 6);
  final bool Function()? firstFrameReady;
  bool get starting => firstFrameReady?.call() == false;
  final int concurrency;
  final RingDiskCache _disk;
  void Function()? _stop;
  bool _singleOnly = false;
  bool get singleOnly => _singleOnly;
  Stream<List<int>> open(
    int start,
    int end,
    RangeFetch fetch, {
    bool Function(Object error, int offset)? retrySingle,
  }) {
    late final StreamController<List<int>> output;
    var abort = Completer<void>();
    Completer<void>? paused;
    void stop() {
      if (abort.isCompleted) return;
      abort.complete();
      paused?.complete();
      paused = null;
    }

    var delivered = start;
    Future<void> readBlocks() async {
      final queue = Queue<Stream<List<int>>>();
      var cursor = start;
      while (!abort.isCompleted && (cursor < end || queue.isNotEmpty)) {
        // 首帧前解封装器可能反复跳到片尾查索引，只读当前块。
        final limit = starting ? 1 : concurrency;
        while (queue.length < limit && cursor < end) {
          final next = ((cursor ~/ chunkSize + 1) * chunkSize).clamp(0, end);
          final pipe = StreamController<List<int>>();
          queue.add(pipe.stream);
          unawaited(_pump(cursor, next, fetch, pipe, abort));
          cursor = next;
        }
        await for (final bytes in queue.removeFirst()) {
          if (abort.isCompleted) return;
          delivered += bytes.length;
          output.add(bytes);
          if (paused != null) await paused!.future;
        }
      }
    }

    Future<void> readSingle() async {
      final timeout = starting ? startupIdle : idle;
      final stream = await fetch(delivered, end, abort.future).timeout(timeout);
      await for (final bytes in stream.timeout(timeout)) {
        if (abort.isCompleted) return;
        delivered += bytes.length;
        if (delivered > end) throw StateError('回源超过请求范围');
        output.add(bytes);
        if (paused != null) await paused!.future;
      }
      if (delivered != end) throw StateError('回源分段提前结束');
    }

    Future<void> run() async {
      _stop?.call();
      _stop = stop;
      try {
        if (!_singleOnly) {
          try {
            await readBlocks();
            return;
          } catch (error) {
            if (abort.isCompleted) return;
            _singleOnly = true;
            if (delivered >= end ||
                retrySingle?.call(error, delivered) != true) {
              rethrow;
            }
            // 停掉所有预取，再从已交付的精确偏移发起一条连续请求。
            abort.complete();
            abort = Completer<void>();
          }
        }
        await readSingle();
      } catch (error, stack) {
        if (!abort.isCompleted) output.addError(error, stack);
      } finally {
        stop();
        unawaited(output.close());
      }
    }

    output = StreamController(
      onListen: run,
      onCancel: stop,
      onPause: () {
        paused = Completer<void>();
      },
      onResume: () {
        paused?.complete();
        paused = null;
      },
    );
    return output.stream;
  }

  Future<void> _pump(
    int start,
    int end,
    RangeFetch fetch,
    StreamController<List<int>> pipe,
    Completer<void> abort,
  ) async {
    final index = start ~/ chunkSize;
    final full = end - start == chunkSize;
    try {
      final hit = full ? await _disk.read(index) : null;
      if (abort.isCompleted) return;
      if (hit != null) {
        pipe.add(hit);
        return;
      }
      final bytes = full && _disk.slots > 0 ? BytesBuilder(copy: false) : null;
      final timeout = starting ? startupIdle : idle;
      final stream = await fetch(start, end, abort.future).timeout(timeout);
      var offset = start;
      await for (final data in stream.timeout(timeout)) {
        if (abort.isCompleted) return;
        offset += data.length;
        if (offset > end) throw StateError('分段超长');
        pipe.add(data);
        bytes?.add(data);
      }
      if (offset != end) throw const RangeTruncated();
      if (bytes != null && !abort.isCompleted) {
        await _disk.write(index, bytes.takeBytes());
      }
    } catch (e, s) {
      if (!abort.isCompleted) pipe.addError(e, s);
    } finally {
      unawaited(pipe.close());
    }
  }

  Future<void> dispose() {
    _stop?.call();
    return _disk.close();
  }
}
