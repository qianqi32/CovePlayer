import 'dart:typed_data';

import 'package:cove_player/player/bluray_block_cache.dart';
import 'package:cove_player/player/bluray_clpi_index.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('单段 CLPI EP_map 解析并拒绝越界表', () {
    final d = ByteData(128)
      ..setUint32(0, 0x48444d56)
      ..setUint32(8, 40)
      ..setUint32(16, 72)
      ..setUint8(45, 1)
      ..setUint8(50, 1)
      ..setUint32(62, 45000)
      ..setUint32(72, 52)
      ..setUint8(77, 1)
      ..setUint8(79, 1)
      ..setUint16(80, 0x1011)
      ..setUint32(84, (1 << 18) | 4)
      ..setUint32(88, 14)
      ..setUint32(92, 12);
    for (var i = 0; i < 4; i++) {
      d.setUint32(104 + i * 4, (i * 40 << 17) | i * 100);
    }
    final index = BlurayClpiIndex.parse(d, 192000, 0, 45000)!;
    expect(index.spns, [0, 100, 200, 300]);
    expect(index.durationUs, 1000000);
    d.setUint32(92, 500);
    expect(BlurayClpiIndex.parse(d, 192000, 0, 45000), isNull);
  });
  test('首段直推与 TS 跨包任意字节读取', () async {
    final reads = <int>[];
    final cache = BlurayBlockCache(192 * 4096, (start, end) async {
      reads.add(end - start);
      return Uint8List.fromList(
        List.generate(end - start, (i) => (i + start) % 192),
      );
    });
    final data = await cache.transport(0, 300000).expand((b) => b).toList();
    expect(reads.first, 16384);
    expect(reads[1], 262144);
    expect(data.length, 300000);
    expect(data[188], 4);
    expect(await cache.transport(187, 190).expand((b) => b).toList(), [
      191,
      4,
      5,
    ]);
    cache.close();
  });
}
