import 'dart:ui';

import '../../core/storage/app_preferences.dart';

bool seekCancelCorner(Offset point, Size size) =>
    point.dy <= size.height * .22 &&
    (point.dx <= size.width * .22 || point.dx >= size.width * .78);

TrackLanguagePreference? foreignSubtitleLanguage({
  required TrackLanguagePreference preferred,
  required String locale,
  required String? audio,
  required String label,
}) {
  final native = preferred != TrackLanguagePreference.system
      ? preferred
      : switch (locale) {
          'en' => TrackLanguagePreference.english,
          'ja' => TrackLanguagePreference.japanese,
          'ko' => TrackLanguagePreference.korean,
          'zh' => TrackLanguagePreference.chinese,
          _ => null,
        };
  if (native == null) return null;
  final unknown = const {null, '', 'und'}.contains(audio?.toLowerCase());
  if (unknown &&
      !TrackLanguagePreference.values.any(
        (p) => matchesTrackLanguage(p, label: label),
      )) {
    return null;
  }
  return matchesTrackLanguage(
        native,
        language: audio,
        label: unknown ? label : '',
      )
      ? TrackLanguagePreference.system
      : native;
}
