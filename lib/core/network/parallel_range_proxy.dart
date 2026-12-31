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

class ParallelRangeProxy {
  ParallelRangeProxy({required this.concurrency, required int capacity})
    : _disk = RingDiskCache(capacity ~/ chunkSize, chunkSize) {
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
  final int concurrency;
  final RingDiskCache _disk;
  void Function()? _stop;
  Stream<List<int>> open(int start, int end, RangeFetch fetch) {
    late final StreamController<List<int>> output;
    final abort = Completer<void>();
    Completer<void>? paused;
    void stop() {
      if (abort.isCompleted) return;
      abort.complete();
      paused?.complete();
      paused = null;
    }

    Future<void> run() async {
      _stop?.call();
      _stop = stop;
      final queue = Queue<Stream<List<int>>>();
      var cursor = start;
      try {
        while (!abort.isCompleted && (cursor < end || queue.isNotEmpty)) {
          while (queue.length < concurrency && cursor < end) {
            final next = ((cursor ~/ chunkSize + 1) * chunkSize).clamp(0, end);
            final pipe = StreamController<List<int>>();
            queue.add(pipe.stream);
            unawaited(_pump(cursor, next, fetch, pipe, abort));
            cursor = next;
          }
          await for (final bytes in queue.removeFirst()) {
            if (abort.isCompleted) return;
            output.add(bytes);
            if (paused != null) await paused!.future;
          }
        }
      } catch (e, s) {
        if (!abort.isCompleted) output.addError(e, s);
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
      final stream = await fetch(start, end, abort.future).timeout(idle);
      var offset = start;
      await for (final data in stream.timeout(idle)) {
        if (abort.isCompleted) return;
        offset += data.length;
        if (offset > end) throw StateError('分段超长');
        pipe.add(data);
        bytes?.add(data);
      }
      if (offset != end) throw StateError('分段提前结束');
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
