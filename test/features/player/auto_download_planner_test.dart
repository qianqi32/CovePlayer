import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/player/auto_download_planner.dart';
import 'package:cove_player/features/player/offline_download.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('按集号取未看正片，排除正在播放与未来分集', () {
    final episodes = [
      for (final n in [5, 4, 3, 2, 1, 0])
        MediaItem(
          id: '$n',
          name: '$n',
          type: 'Episode',
          isFolder: false,
          seriesId: 'series',
          parentIndexNumber: n == 0 ? 0 : 1,
          indexNumber: n,
          isPlayed: n == 1,
          premiereDate: n == 4 ? '2030-01-01' : null,
        ),
    ];
    final plan = AutoDownloadPlanner.upcoming(
      episodes,
      seriesId: 'series',
      count: 2,
      includeSpecials: false,
      now: DateTime(2026),
      isPlaying: (id) => id == '2',
    );
    expect(plan.map((item) => item.id), ['3', '5']);
  });
  test('空间扣除待下载和保留量，拒绝未知长度及超额分集', () {
    const storage = OfflineDownloadStorageStatus(
      availableBytes: 100,
      storageReserveBytes: 20,
      pendingReservedBytes: 30,
    );
    AutoDownloadPlanner.checkSpace(50, storage);
    expect(
      () => AutoDownloadPlanner.checkSpace(null, storage),
      throwsFormatException,
    );
    expect(
      () => AutoDownloadPlanner.checkSpace(51, storage),
      throwsA(isA<OfflineDownloadStorageException>()),
    );
  });
}
