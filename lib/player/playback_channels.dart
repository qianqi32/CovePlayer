import 'package:flutter/services.dart';

import 'platform_channel_contract.dart';

abstract final class PlaybackChannels {
  static const actions = MethodChannel('cove/playback_actions');
  static const subtitles = MethodChannel(
    CovePlatformChannels.secondarySubtitleData,
  );
}
