import 'dart:typed_data';

import 'package:crypto/crypto.dart';

// CPI 位域参考 PrismPlayer ClpiParser (GPL-3.0-or-later)。
class BlurayClpiIndex {
  BlurayClpiIndex(this.basePts90k, this.durationUs, this.timesUs, this.spns);
  final int basePts90k, durationUs;
  final Int64List timesUs, spns;
  Map<String, Object> get parameters => {
    'basePts90k': basePts90k,
    'durationUs': durationUs,
    'timesUs': timesUs,
    'spns': spns,
  };

  static final _recent = <String, BlurayClpiIndex>{};
  static BlurayClpiIndex? cached(
    ByteData d,
    int length,
    int start,
    int ticks,
    int isoSize,
  ) {
    final key =
        '$isoSize:$length:$start:$ticks:${md5.convert(Uint8List.sublistView(d))}';
    final result = _recent.remove(key) ?? parse(d, length, start, ticks);
    if (result != null) {
      if (_recent.length >= 4) _recent.remove(_recent.keys.first);
      _recent[key] = result;
    }
    return result;
  }

  static BlurayClpiIndex? parse(ByteData d, int length, int start, int ticks) {
    try {
      if (d.getUint32(0) != 0x48444d56 || ticks <= 0 || ticks > 45000 * 86400) {
        return null;
      }
      final seq = d.getUint32(8), cpi = d.getUint32(16);
      if (seq < 40 ||
          cpi < 40 ||
          d.getUint8(seq + 5) != 1 ||
          d.getUint8(seq + 10) != 1 ||
          d.getUint32(seq + 18) != start ||
          d.getUint32(seq + 22) != start + ticks ||
          d.getUint8(cpi + 5) & 15 != 1) {
        return null;
      }
      final end = cpi + 4 + d.getUint32(cpi), map = cpi + 6;
      if (end > d.lengthInBytes) return null;
      int? entry;
      for (var i = 0; i < d.getUint8(map + 1); i++) {
        final e = map + 2 + i * 12;
        if (e + 12 > end) return null;
        if (d.getUint16(e) == 0x1011) {
          entry = e;
          break;
        }
        if ((d.getUint16(e + 2) >> 2) & 15 == 1) entry ??= e;
      }
      if (entry == null) return null;
      final packed = d.getUint32(entry + 4);
      final coarse = (d.getUint32(entry + 2) >> 2) & 65535,
          fine = packed & 0x3ffff;
      final table = map + d.getUint32(entry + 8),
          base = table + d.getUint32(table);
      if (coarse == 0 ||
          fine < 4 ||
          table + 4 + coarse * 8 > base ||
          base + fine * 4 > end) {
        return null;
      }
      final times = <int>[], packets = <int>[];
      for (var i = 0; i < coarse; i++) {
        final offset = table + 4 + i * 8;
        final hi = d.getUint32(offset);
        final last = i + 1 == coarse ? fine : d.getUint32(offset + 8) >> 14;
        if (last > fine || last < hi >> 14) return null;
        for (var j = hi >> 14; j < last; j++) {
          final word = d.getUint32(base + j * 4);
          final pts =
              (((hi & 0x3ffe) << 18) + (((word >> 17) & 2047) << 8)) &
              0xffffffff;
          final spn = (d.getUint32(offset + 4) & 0xfffe0000) | (word & 0x1ffff);
          final t = (pts - start).clamp(0, ticks) * 1000000 ~/ 45000;
          if (spn * 192 >= length || pts > start + ticks || pts < start - 256) {
            continue;
          }
          if (times.isNotEmpty && (times.last >= t || packets.last >= spn)) {
            continue;
          }
          times.add(t);
          packets.add(spn);
        }
      }
      if (times.length < 4) return null;
      return BlurayClpiIndex(
        start * 2,
        ticks * 1000000 ~/ 45000,
        Int64List.fromList(times),
        Int64List.fromList(packets),
      );
    } on RangeError {
      return null;
    }
  }
}
