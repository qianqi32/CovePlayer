import 'mpv_core_capabilities.dart';

abstract final class VolumeGain {
  static const maxDb = 12;
  static int clamp(num db) => db.round().clamp(0, maxDb);

  static List<String>? mpvCommand(MpvCoreCapabilities core, int db) {
    if (!core.supports(MpvCoreCapability.volumeGain)) return null;
    return ['set', 'volume-gain', clamp(db).toString()];
  }
}
