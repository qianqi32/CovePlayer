import '../library/media_item.dart';
import 'offline_download.dart';

class AutoDownloadPlanner {
  static Iterable<MediaItem> upcoming(
    Iterable<MediaItem> episodes, {
    required String seriesId,
    required int count,
    required bool includeSpecials,
    required DateTime now,
    required bool Function(String) isPlaying,
  }) {
    final eligible = episodes.where((episode) {
      final date = DateTime.tryParse(episode.premiereDate ?? '');
      return episode.seriesId == seriesId &&
          episode.isPlayable &&
          !episode.isPlayed &&
          episode.canDownload != false &&
          (includeSpecials || (episode.parentIndexNumber ?? 0) > 0) &&
          (date == null || !date.isAfter(now)) &&
          !isPlaying(episode.id);
    }).toList();
    eligible.sort((a, b) {
      final season = (a.parentIndexNumber ?? 0).compareTo(
        b.parentIndexNumber ?? 0,
      );
      return season != 0
          ? season
          : (a.indexNumber ?? 0).compareTo(b.indexNumber ?? 0);
    });
    return eligible.take(count.clamp(1, 5));
  }

  // 原生快照已扣除缓存占用、空间保留及待下载任务。每次入队前重新读取。
  static void checkSpace(int? bytes, OfflineDownloadStorageStatus storage) {
    if (bytes == null || bytes <= 0) throw const FormatException('无法确定分集大小');
    if (bytes > storage.bytesAvailableForDownloads) {
      throw OfflineDownloadStorageException(
        availableBytes: storage.bytesAvailableForDownloads,
        requiredBytes: bytes,
      );
    }
  }
}
