import 'dart:io';
import 'dart:typed_data';

class RingDiskCache {
  RingDiskCache(this.slots, this.blockSize);
  final int slots;
  final int blockSize;
  final _owners = <int, int>{};
  Future<void> _tail = Future.value();
  Directory? _directory;
  RandomAccessFile? _file;
  bool _closed = false;

  // 文件指针、槽位归属与读写必须在同一临界区内更新。
  Future<T> _locked<T>(Future<T> Function() work) {
    final result = _tail.then((_) => work());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Uint8List?> read(int index) => _locked(() async {
    if (_closed || slots == 0 || _owners[index % slots] != index) return null;
    final file = _file!;
    await file.setPosition(index % slots * blockSize);
    final data = await file.read(blockSize);
    return data.length == blockSize ? data : null;
  });
  Future<void> write(int index, Uint8List data) => _locked(() async {
    if (_closed || slots == 0 || data.length != blockSize) return;
    final slot = index % slots;
    _owners.remove(slot);
    _directory ??= await Directory.systemTemp.createTemp('cove-ring-');
    final file = _file ??= await File('${_directory!.path}/media')
        .open(mode: FileMode.write);
    await file.setPosition(slot * blockSize);
    await file.writeFrom(data);
    _owners[slot] = index;
  });
  Future<void> close() {
    _closed = true;
    return _locked(() async {
      try {
        await _file?.close();
      } finally {
        await _directory?.delete(recursive: true);
      }
    });
  }
}
