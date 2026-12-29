import 'package:cove_player/features/player/playback_run_guard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('原生文件播放只允许一次自动解析，失败与重复回调均返回 false', () async {
    final guard = PlaybackRunGuard();
    var count = 0;
    Future<void> resolve() async {
      count++;
      guard.commit(guard.beginReplacement());
    }

    expect(await guard.recoverLocalSource(resolve), isTrue);
    expect(await guard.recoverLocalSource(resolve), isFalse);
    expect(count, 1);
    guard.resetLocalRecovery();
    expect(await guard.recoverLocalSource(() async {}), isFalse);
    expect(await guard.recoverLocalSource(resolve), isFalse);
    expect(count, 1);
  });
  test(
    'a newer transition prevents an old refresh from stopping its session',
    () {
      final guard = PlaybackRunGuard();
      final staleRefresh = guard.beginReplacement();
      final switchItem = guard.beginReplacement();

      expect(guard.isCurrent(staleRefresh), isFalse);
      expect(guard.isCurrent(switchItem), isTrue);
      expect(guard.commit(staleRefresh), isFalse);
      expect(guard.run, 0);

      expect(guard.commit(switchItem), isTrue);
      expect(guard.run, 1);
    },
  );

  test(
    'leaving invalidates a negotiated source that has not been installed',
    () {
      final guard = PlaybackRunGuard();
      final refresh = guard.beginReplacement();

      guard.invalidatePendingReplacements();

      expect(guard.isCurrent(refresh), isFalse);
      expect(guard.commit(refresh), isFalse);
      expect(guard.run, 0);
    },
  );
}
