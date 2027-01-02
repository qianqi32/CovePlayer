import 'dart:async';
import 'dart:typed_data';

class BlurayBlockCache {
  BlurayBlockCache(this.length, this.read);
  final int length;
  final Future<Uint8List> Function(int, int) read;
  static const block = 256 * 1024, prefix = 16 * 1024;
  final _blocks = <int, Future<Uint8List>>{};
  bool _closed = false;

  Future<Uint8List> _block(int offset) {
    final existing = _blocks.remove(offset);
    if (_blocks.length >= 32) _blocks.remove(_blocks.keys.first);
    final result = existing ?? read(offset, (offset + block).clamp(0, length));
    _blocks[offset] = result;
    return result;
  }

  Stream<List<int>> range(int start, int end) async* {
    if (start < 0 || end > length || end < start) throw RangeError('无效蓝光区间');
    if (start == 0 && !_blocks.containsKey(0)) {
      start = end.clamp(0, prefix);
      yield await read(0, start);
    }
    while (!_closed && start < end) {
      final offset = start ~/ block * block;
      final bytes = await _block(offset);
      final stop = end.clamp(0, offset + block);
      if (offset + block < end) {
        final next = offset + block;
        final pending = _block(next);
        unawaited(
          pending.then<void>(
            (_) {},
            onError: (Object error) {
              if (identical(_blocks[next], pending)) _blocks.remove(next);
            },
          ),
        );
      }
      yield Uint8List.sublistView(bytes, start - offset, stop - offset);
      start = stop;
    }
  }

  Stream<List<int>> transport(int start, int end) async* {
    if (start >= end) return;
    final first = start ~/ 188;
    var skip = start % 188;
    var left = end - start;
    var carry = Uint8List(0);
    await for (final bytes in range(first * 192, ((end + 187) ~/ 188) * 192)) {
      final data = Uint8List.fromList([...carry, ...bytes]);
      final packets = data.length ~/ 192;
      final out = Uint8List(packets * 188);
      for (var i = 0; i < packets; i++) {
        out.setRange(i * 188, (i + 1) * 188, data, i * 192 + 4);
      }
      carry = Uint8List.sublistView(data, packets * 192);
      if (out.isEmpty) continue;
      final n = (out.length - skip).clamp(0, left);
      yield Uint8List.sublistView(out, skip, skip + n);
      left -= n;
      skip = 0;
    }
    if (left != 0 && !_closed) throw const FormatException('蓝光数据不完整');
  }

  void close() {
    _closed = true;
    _blocks.clear();
  }
}
