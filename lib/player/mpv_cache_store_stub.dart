import 'dart:typed_data';

class MpvCacheStore {
  static Future<int> usage() => throw UnsupportedError('MPV');
  static Future<void> trim(int limit) => throw UnsupportedError('MPV');
  static Future<Uint8List?> read(String key, int expected) =>
      throw UnsupportedError('MPV');
  static Future<void> write(String key, Uint8List bytes, int limit) =>
      throw UnsupportedError('MPV');
}
