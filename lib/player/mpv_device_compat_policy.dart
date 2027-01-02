import 'dart:convert';

import '../core/storage/cove_secure_storage.dart';

class MpvDeviceCompatPolicy {
  MpvDeviceCompatPolicy(this.device);
  final String device;
  static const _key = 'mpv_local_decoder_failures';
  static final _records = <String>{};
  static String codec(String value) => switch (value.toLowerCase()) {
    'h265' || 'h.265' || 'hvc1' || 'hev1' => 'hevc',
    'avc1' || 'avc' || 'h.264' => 'h264',
    'av01' => 'av1',
    'vp09' => 'vp9',
    final other => other,
  };

  static Future<void> load() async {
    final data = await coveSecureStorage.read(key: _key);
    _records
      ..clear()
      ..addAll((jsonDecode(data ?? '[]') as List).whereType<String>().take(32));
  }

  static Future<void> reset() async {
    await coveSecureStorage.delete(key: _key);
    _records.clear();
  }

  bool get audioTrack => device.toLowerCase().startsWith('samsung|');
  bool get gpuNextBroken => _records.contains('$device|gpu-next');
  String hwdec(String requested, String format) {
    final prefix = '$device|${codec(format)}';
    if (requested == 'mediacodec' &&
        (device.toLowerCase().startsWith('google|pixel 11') ||
            _records.contains('$prefix|mediacodec'))) {
      requested = 'mediacodec-copy';
    }
    if (requested == 'mediacodec-copy' &&
        _records.contains('$prefix|mediacodec-copy')) {
      return 'no';
    }
    return requested;
  }

  Future<void> record(String mode, String format) async {
    if (device.isEmpty ||
        (mode != 'gpu-next' &&
            (format.isEmpty ||
                !const {'mediacodec', 'mediacodec-copy'}.contains(mode)))) {
      return;
    }
    final entry = mode == 'gpu-next'
        ? '$device|gpu-next'
        : '$device|${codec(format)}|$mode';
    _records
      ..remove(entry)
      ..add(entry);
    if (_records.length > 32) _records.remove(_records.first);
    await coveSecureStorage.write(
      key: _key,
      value: jsonEncode(_records.toList()),
    );
  }
}
