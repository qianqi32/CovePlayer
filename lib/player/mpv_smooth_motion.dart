import 'package:media_kit/media_kit.dart';

Future<void> applySmoothMotion(
  NativePlayer player,
  bool enabled,
  List<String> issues,
) async {
  for (final entry in {
    'video-sync': enabled ? 'display-resample' : 'audio',
    'interpolation': enabled ? 'yes' : 'no',
    if (enabled) 'tscale': 'oversample',
  }.entries) {
    try {
      await player.setProperty(entry.key, entry.value, throwOnError: true);
    } on Object {
      issues.add('${entry.key} 被当前 mpv 构建拒绝');
    }
  }
}
