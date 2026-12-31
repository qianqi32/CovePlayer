import 'playback_target.dart';

/// 切换播放内核时的阶梯式协商回退：
/// 1. 保留原媒体源 ID 与音轨/字幕索引；
/// 2. 仅因轨道不兼容失败时，保留原媒体源 ID，解除音轨/字幕索引限制；
/// 3. 仍失败且未手动锁定版本时，才允许放弃原媒体源 ID 且不带旧版本轨道索引重选。
Future<T> resolveEngineSwitchTarget<T>({
  required String? mediaSourceId,
  required bool mediaSourceLocked,
  required int? audioStreamIndex,
  required int? subtitleStreamIndex,
  required Future<T> Function({
    required String? mediaSourceId,
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
  })
  negotiate,
}) async {
  final pinnedId = mediaSourceId?.trim();
  final hasPinnedId = pinnedId != null && pinnedId.isNotEmpty;
  try {
    return await negotiate(
      mediaSourceId: hasPinnedId ? pinnedId : null,
      audioStreamIndex: audioStreamIndex,
      subtitleStreamIndex: subtitleStreamIndex,
    );
  } on PlaybackException {
    if (audioStreamIndex != null || subtitleStreamIndex != null) {
      try {
        return await negotiate(
          mediaSourceId: hasPinnedId ? pinnedId : null,
          audioStreamIndex: null,
          subtitleStreamIndex: null,
        );
      } on PlaybackException {
        if (mediaSourceLocked || !hasPinnedId) rethrow;
        return negotiate(
          mediaSourceId: null,
          audioStreamIndex: null,
          subtitleStreamIndex: null,
        );
      }
    }
    if (mediaSourceLocked || !hasPinnedId) rethrow;
    return negotiate(
      mediaSourceId: null,
      audioStreamIndex: null,
      subtitleStreamIndex: null,
    );
  }
}
