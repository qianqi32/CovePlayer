import 'dart:typed_data';
import 'bluray_clpi_index.dart';

// UDF 的逻辑块和 MPLS 的时间戳使用不同的字节序。
extension on ByteData {
  int word(int offset) => getUint16(offset, Endian.little);
  int dword(int offset) => getUint32(offset, Endian.little);
  int quad(int offset) => getUint64(offset, Endian.little);
  String ascii(int start, int length) =>
      String.fromCharCodes(Uint8List.sublistView(this, start, start + length));
}

typedef _Address = ({int partition, int block});
typedef DiscExtent = ({int offset, int length});
typedef DiscClip = ({List<DiscExtent> extents, int startTicks, int ticks});
typedef _PlayItem = ({String name, int start, int ticks, int stc});
typedef DiscTitle = ({List<DiscClip> clips, List<Duration> chapters});

/// 只读取光盘目录、分配表和播放列表。媒体数据由本地 Range 代理按需读取。
class BlurayIso {
  BlurayIso(this.size, this.read);

  BlurayClpiIndex? index;
  final int size;
  final Future<Uint8List> Function(int offset, int length) read;
  static const _block = 2048;
  final _partitions = <int, List<DiscExtent>>{};
  int _metadataBudget = 16 * 1024 * 1024;

  Future<ByteData> _bytes(int offset, int length) async {
    _metadataBudget -= length;
    if (_metadataBudget < 0 ||
        length <= 0 ||
        offset < 0 ||
        offset + length > size) {
      throw const FormatException('蓝光目录超出读取范围');
    }
    final bytes = await read(offset, length);
    if (bytes.length != length) throw const FormatException('光盘数据不完整');
    return ByteData.sublistView(bytes);
  }

  List<DiscExtent> _resolve(_Address address, int length) {
    var skip = address.block * _block;
    final result = <DiscExtent>[];
    for (final extent
        in _partitions[address.partition] ?? const <DiscExtent>[]) {
      if (skip >= extent.length) {
        skip -= extent.length;
        continue;
      }
      final count = length.clamp(0, extent.length - skip);
      result.add((offset: extent.offset + skip, length: count));
      length -= count;
      if (length == 0) return result;
      skip = 0;
    }
    throw const FormatException('蓝光分区地址无效');
  }

  Future<ByteData> _sector(_Address address) {
    final range = _resolve(address, _block).single;
    return _bytes(range.offset, range.length);
  }

  _Address _address(ByteData data, int offset) =>
      (partition: data.word(offset + 4), block: data.dword(offset));

  Future<List<DiscExtent>> _file(_Address address) async {
    final entry = await _sector(address);
    final extended = entry.word(0) == 266;
    if (!extended && entry.word(0) != 261) {
      throw const FormatException('无效的 UDF 文件记录');
    }
    final kind = entry.word(34) & 7;
    var remaining = entry.quad(56);
    final base = extended ? 216 : 176;
    final start = base + entry.dword(base - 8);
    var end = start + entry.dword(base - 4);
    if (end > _block || remaining <= 0) {
      throw const FormatException('无效的 UDF 文件长度');
    }
    if (kind == 3 && remaining <= end - start) {
      return [
        (
          offset: _resolve(address, _block).single.offset + start,
          length: remaining,
        ),
      ];
    }
    if (kind > 1) throw const FormatException('不支持此 UDF 分配方式');
    final result = <DiscExtent>[];
    final stride = kind == 0 ? 8 : 16;
    var table = entry;
    final visited = <_Address>{address};
    var at = start;
    while (at + stride <= end && remaining > 0) {
      final descriptor = table.dword(at);
      final length = descriptor & 0x3fffffff;
      final target = kind == 0
          ? (partition: address.partition, block: table.dword(at + 4))
          : _address(table, at + 4);
      at += stride;
      if (length == 0) continue;
      if (descriptor >> 30 == 3) {
        if (!visited.add(target)) throw const FormatException('UDF 分配表循环');
        table = await _sector(target);
        end = 24 + table.dword(20);
        if (table.word(0) != 258 || end > _block || end > length) {
          throw const FormatException('UDF 续接分配表无效');
        }
        at = 24;
        continue;
      }
      if (descriptor >> 30 != 0) throw const FormatException('不支持 UDF 稀疏文件');
      final count = length.clamp(0, remaining);
      result.addAll(_resolve(target, count));
      remaining -= count;
    }
    if (remaining != 0) throw const FormatException('UDF 文件分配不完整');
    return result;
  }

  Future<ByteData> _contents(_Address address) async {
    final bytes = BytesBuilder(copy: false);
    for (final range in await _file(address)) {
      bytes.add(
        Uint8List.sublistView(await _bytes(range.offset, range.length)),
      );
    }
    return ByteData.sublistView(bytes.takeBytes());
  }

  Future<Map<String, _Address>> _directory(_Address? address) async {
    if (address == null) throw const FormatException('未找到蓝光 BDMV 目录');
    final data = await _contents(address);
    final files = <String, _Address>{};
    var at = 0;
    while (at + 38 <= data.lengthInBytes) {
      if (data.word(at) == 0) {
        at = (at ~/ _block + 1) * _block;
        continue;
      }
      if (data.word(at) != 257) throw const FormatException('UDF 目录记录无效');
      final length = data.getUint8(at + 19);
      final name = at + 38 + data.word(at + 36);
      if (length > 1 && data.getUint8(at + 18) & 12 == 0) {
        final wide = data.getUint8(name) == 16;
        final key = String.fromCharCodes([
          for (var i = name + 1; i < name + length; i += wide ? 2 : 1)
            wide ? data.getUint16(i) : data.getUint8(i),
        ]).toUpperCase();
        files[key] = _address(data, at + 24);
      }
      at = (name + length + 3) & ~3;
    }
    return files;
  }

  Future<_Address> _root() async {
    final anchor = await _bytes(256 * _block, _block);
    if (anchor.word(0) != 2) throw const FormatException('此文件不是 UDF 光盘');
    final length = anchor.dword(16);
    if (length > 1024 * 1024) throw const FormatException('UDF 卷描述过大');
    final volume = await _bytes(anchor.dword(20) * _block, length);
    final physical = <int, DiscExtent>{};
    ByteData? logical;
    for (var pos = 0; pos + _block <= length; pos += _block) {
      final descriptor = ByteData.sublistView(volume, pos, pos + _block);
      if (descriptor.word(0) == 8) break;
      if (descriptor.word(0) == 5) {
        final offset = descriptor.dword(188) * _block;
        final bytes = descriptor.dword(192) * _block;
        if (offset + bytes > size) throw const FormatException('光盘分区不完整');
        physical[descriptor.word(22)] = (offset: offset, length: bytes);
      }
      if (descriptor.word(0) == 6) logical = descriptor;
    }
    if (logical == null || logical.dword(212) != _block) {
      throw const FormatException('缺少有效的 UDF 逻辑卷');
    }
    var at = 440;
    for (var i = 0; i < logical.dword(268); i++) {
      final kind = logical.getUint8(at);
      final span = logical.getUint8(at + 1);
      if (span < 6 || at + span > _block) {
        throw const FormatException('UDF 分区表无效');
      }
      if (kind == 1) {
        final extent = physical[logical.word(at + 4)];
        if (extent != null) _partitions[i] = [extent];
      } else if (kind == 2 &&
          logical.ascii(at + 5, 23).startsWith('*UDF Metadata Partition')) {
        final extent = physical[logical.word(at + 38)];
        if (extent == null) throw const FormatException('缺少 UDF 元数据分区');
        _partitions[-1] = [extent];
        _partitions[i] = await _file((
          partition: -1,
          block: logical.dword(at + 40),
        ));
      }
      at += span;
    }
    final set = await _sector(_address(logical, 252));
    if (set.word(0) != 256) throw const FormatException('缺少 UDF 文件集');
    return _address(set, 404);
  }

  // 用 CLPI 校验选中的 STC。MPV 的 EDL 显式入点与 MPLS 共用源时间轴。
  void _validateClipStart(ByteData info, _PlayItem item) {
    if (info.ascii(0, 4) != 'HDMV') throw const FormatException('无效的蓝光片段信息');
    final sequence = info.getUint32(8);
    var at = sequence + 6;
    for (var i = 0; i < info.getUint8(sequence + 5); i++) {
      final count = info.getUint8(at + 4);
      final index = item.stc - info.getUint8(at + 5);
      at += 6;
      if (index >= 0 && index < count) {
        final origin = info.getUint32(at + index * 14 + 6);
        if (item.start < origin) throw const FormatException('蓝光片段入点超出范围');
        return;
      }
      at += count * 14;
    }
    throw const FormatException('未找到蓝光片段时间基准');
  }

  Future<DiscTitle> mainTitle() async {
    final root = await _directory(await _root());
    if (root.containsKey('AACS')) throw const FormatException('仅支持未加密蓝光原盘');
    final movie = await _directory(root['BDMV']);
    final streams = await _directory(movie['STREAM']);
    final playlists = await _directory(movie['PLAYLIST']);
    var longest = 0;
    var selected = <_PlayItem>[];
    var chapters = <Duration>[];
    for (final entry in playlists.entries.where(
      (e) => e.key.endsWith('.MPLS'),
    )) {
      final list = await _contents(entry.value);
      if (list.ascii(0, 4) != 'MPLS') continue;
      final start = list.getUint32(8);
      final count = list.getUint16(start + 6);
      var at = start + 10;
      var duration = 0;
      final items = <_PlayItem>[];
      for (var i = 0; i < count; i++) {
        final name = '${list.ascii(at + 2, 5)}.M2TS';
        final begin = list.getUint32(at + 14);
        final ticks = list.getUint32(at + 18) - begin;
        if (!streams.containsKey(name) ||
            ticks <= 0 ||
            list.ascii(at + 7, 4) != 'M2TS') {
          break;
        }
        items.add((
          name: name,
          start: begin,
          ticks: ticks,
          stc: list.getUint8(at + 13),
        ));
        duration += ticks;
        at += 2 + list.getUint16(at);
      }
      if (items.length != count || duration <= longest) continue;
      longest = duration;
      selected = items;
      chapters = [];
      final mark = list.getUint32(12);
      if (mark == 0) continue;
      for (var i = 0; i < list.getUint16(mark + 4); i++) {
        final offset = mark + 6 + i * 14;
        final id = list.getUint16(offset + 2);
        if (list.getUint8(offset + 1) != 1 || id >= items.length) continue;
        final local = list.getUint32(offset + 4) - items[id].start;
        if (local < 0 || local >= items[id].ticks) continue;
        final ticks = items
            .take(id)
            .fold<int>(local, (sum, clip) => sum + clip.ticks);
        chapters.add(Duration(microseconds: ticks * 1000000 ~/ 45000));
      }
    }
    if (selected.isEmpty) throw const FormatException('未找到可播放的蓝光主影片');
    final clips = <DiscClip>[];
    final info = movie.containsKey('CLIPINF')
        ? await _directory(movie['CLIPINF'])
        : const <String, _Address>{};
    for (final item in selected) {
      final address = info[item.name.replaceFirst('.M2TS', '.CLPI')];
      if (address == null && selected.length > 1) {
        throw const FormatException('多片段蓝光缺少 CLPI 时间信息');
      }
      final extents = await _file(streams[item.name]!);
      if (address != null) {
        final data = await _contents(address);
        _validateClipStart(data, item);
        if (selected.length == 1) {
          index = BlurayClpiIndex.cached(data, extents.fold<int>(0,(n,e)=>n+e.length),item.start,item.ticks,size);
        }
      }
      clips.add((
        extents: extents,
        startTicks: item.start,
        ticks: item.ticks,
      ));
    }
    return (clips: clips, chapters: chapters);
  }
}
