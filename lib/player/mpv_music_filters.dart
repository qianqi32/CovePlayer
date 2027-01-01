import '../core/storage/app_preferences.dart';

List<String> musicSoundFilters(MusicSoundPreferences preferences) {
  const frequencies = [60, 230, 910, 3600, 14000];
  final leftGain = preferences.channelMode == MusicChannelMode.right
      ? 0.0
      : preferences.balance > 0
      ? 1 - preferences.balance / 100
      : 1.0;
  final rightGain = preferences.channelMode == MusicChannelMode.left
      ? 0.0
      : preferences.balance < 0
      ? 1 + preferences.balance / 100
      : 1.0;
  final filters = <String>[
    if (preferences.preampDb != 0) 'volume=${preferences.preampDb}dB',
    if (preferences.skipSilence) 'silenceremove=start_periods=1:start_duration=0.3:start_threshold=-50dB:stop_periods=-1:stop_duration=0.3:stop_threshold=-50dB',
    if (preferences.equalizerEnabled) ...[
      for (var index = 0; index < frequencies.length; index++)
        if (preferences.bandGains[index] != 0)
          'equalizer=f=${frequencies[index]}:t=q:w=1:g=${preferences.bandGains[index]}',
      if (preferences.bassBoost > 0)
        'bass=g=${(preferences.bassBoost * 12 / 1000).toStringAsFixed(1)}:f=110',
    ],
    if (preferences.deesser) 'deesser=i=0.25:m=0.5:f=0.5',
    if (preferences.crossfeed) 'crossfeed=strength=0.3',
    if (preferences.compression)
      'acompressor=threshold=0.125:ratio=3:attack=20:release=250',
    if (preferences.loudness) 'loudnorm=I=-16:LRA=11:TP=-1.5',
    if (preferences.channelMode != MusicChannelMode.stereo ||
        preferences.balance != 0)
      'pan=stereo|c0=${leftGain.toStringAsFixed(2)}*c0|c1=${rightGain.toStringAsFixed(2)}*c1',
  ];
  return filters;
}
