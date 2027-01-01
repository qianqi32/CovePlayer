import 'package:cove_player/player/mpv_stream_recovery.dart';
import 'package:cove_player/player/mpv_buffer_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('远程文件提前结束需要传输错误及文件信息', () {
    final recovery = MpvStreamRecovery();
    bool recover([int seconds = 20, bool remote = true]) =>
        recovery.shouldRecover(
          position: Duration(seconds: seconds),
          duration: const Duration(seconds: 300),
          remoteStream: remote,
        );
    recovery.recordLog('ffmpeg', 'read interrupted');
    expect(recover(), isFalse);
    recovery.fileSize = 10000;
    recovery.format = 'matroska';
    expect(recover(), isTrue);
    expect(recover(291), isFalse);
    expect(recover(20, false), isFalse);
    recovery.format = 'hls';
    expect(recover(), isFalse);
  });

  test('连续两次重试后播放三十秒恢复额度', () {
    final budget = StreamRecoveryBudget();
    budget.record(Duration.zero);
    budget.record(const Duration(seconds: 4));
    expect(budget.available, isFalse);
    expect(budget.progress(const Duration(seconds: 33)), isFalse);
    expect(budget.progress(const Duration(seconds: 34)), isTrue);
    expect(budget.available, isTrue);
  });

  testWidgets('重复 503 不推迟超时，首帧取消计时', (tester) async {
    final recovery = MpvStreamRecovery();
    var count = 0;
    void error() => recovery.start503Watchdog(onTimeout: () => count++);
    error();
    await tester.pump(const Duration(seconds: 19));
    error();
    expect(count, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(count, 1);
    recovery.cancelWatchdog();
    error();
    recovery.cancelWatchdog();
    await tester.pump(const Duration(seconds: 21));
    expect(count, 1);
  });

  test('先收缩后向缓存，重压时保留 32 MiB，再恢复', () {
    const mib = 1024 * 1024;
    const plan = MpvBufferPlan(
      maxBytes: 64 * mib,
      maxBackBytes: 16 * mib,
      readAheadSeconds: 60,
    );
    Iterable<int> limits(int level) =>
        plan.memoryCommands(level).map((c) => int.parse(c.last));
    expect(limits(1), [4 * mib, 64 * mib]);
    expect(limits(2), [0, 32 * mib]);
    expect(limits(0), [16 * mib, 64 * mib]);
  });
}
