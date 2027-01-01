import 'dart:io';

import 'package:cove_player/features/player/engine_switch_negotiation.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Call = ({String? id, int? audio, int? subtitle});

void main() {
  test('首试保留媒体源 ID 和音字幕索引成功时不再重试', () async {
    final calls = <_Call>[];
    final result = await resolveEngineSwitchTarget<String>(
      mediaSourceId: 'source-4k',
      mediaSourceLocked: true,
      audioStreamIndex: 1,
      subtitleStreamIndex: 2,
      negotiate:
          ({
            required String? mediaSourceId,
            required int? audioStreamIndex,
            required int? subtitleStreamIndex,
          }) async {
            calls.add((
              id: mediaSourceId,
              audio: audioStreamIndex,
              subtitle: subtitleStreamIndex,
            ));
            return 'ok';
          },
    );

    expect(result, 'ok');
    expect(calls, [(id: 'source-4k', audio: 1, subtitle: 2)]);
  });

  test('轨道不兼容时先保留原媒体源 ID 并清空音字幕索引重试', () async {
    final calls = <_Call>[];
    final result = await resolveEngineSwitchTarget<String>(
      mediaSourceId: 'source-4k',
      mediaSourceLocked: true,
      audioStreamIndex: 1,
      subtitleStreamIndex: 2,
      negotiate:
          ({
            required String? mediaSourceId,
            required int? audioStreamIndex,
            required int? subtitleStreamIndex,
          }) async {
            calls.add((
              id: mediaSourceId,
              audio: audioStreamIndex,
              subtitle: subtitleStreamIndex,
            ));
            if (calls.length == 1) {
              throw const PlaybackSourceException(
                '所选版本当前不可播放，请重新选择',
                retryWithoutTracks: true,
              );
            }
            return 'kept-source';
          },
    );

    expect(result, 'kept-source');
    expect(calls, [
      (id: 'source-4k', audio: 1, subtitle: 2),
      (id: 'source-4k', audio: null, subtitle: null),
    ]);
  });

  test('手动锁定版本在解除轨道后仍失败时直接抛错，绝不偷偷换源', () async {
    final calls = <_Call>[];
    await expectLater(
      () => resolveEngineSwitchTarget<String>(
        mediaSourceId: 'source-4k',
        mediaSourceLocked: true,
        audioStreamIndex: 1,
        subtitleStreamIndex: 2,
        negotiate:
            ({
              required String? mediaSourceId,
              required int? audioStreamIndex,
              required int? subtitleStreamIndex,
            }) async {
              calls.add((
                id: mediaSourceId,
                audio: audioStreamIndex,
                subtitle: subtitleStreamIndex,
              ));
              throw const PlaybackSourceException(
                '所选版本当前不可播放，请重新选择',
                retryWithoutTracks: true,
              );
            },
      ),
      throwsA(isA<PlaybackException>()),
    );

    expect(calls, [
      (id: 'source-4k', audio: 1, subtitle: 2),
      (id: 'source-4k', audio: null, subtitle: null),
    ]);
  });

  test('未锁定版本在第 2 步失败后才放弃原 ID 且不携带旧音轨索引', () async {
    final calls = <_Call>[];
    final result = await resolveEngineSwitchTarget<String>(
      mediaSourceId: 'source-4k',
      mediaSourceLocked: false,
      audioStreamIndex: 1,
      subtitleStreamIndex: 2,
      negotiate:
          ({
            required String? mediaSourceId,
            required int? audioStreamIndex,
            required int? subtitleStreamIndex,
          }) async {
            calls.add((
              id: mediaSourceId,
              audio: audioStreamIndex,
              subtitle: subtitleStreamIndex,
            ));
            if (calls.length < 3) {
              throw const PlaybackSourceException(
                '所选版本当前不可播放，请重新选择',
                retryWithoutTracks: true,
              );
            }
            return 'fallback-source';
          },
    );

    expect(result, 'fallback-source');
    expect(calls, [
      (id: 'source-4k', audio: 1, subtitle: 2),
      (id: 'source-4k', audio: null, subtitle: null),
      (id: null, audio: null, subtitle: null),
    ]);
  });

  test('Media3 假就绪 8 秒无首帧检测在重入 buffering 时重新挂载主启动超时', () {
    final source = File('lib/features/player/player_page_startup.dart')
        .readAsStringSync();
    final start = source.indexOf('void _armMedia3ReadyNoFrameTimeout()');
    expect(start, greaterThanOrEqualTo(0));
    final block = source.substring(
      start,
      source.indexOf('void _handlePrimaryFirstFrameTimeout()'),
    );
    expect(block, contains('if (_buffering)'));
    expect(
      block,
      contains('_armPrimaryMediaStartupTimeout(retryDelay: Duration.zero)'),
    );
  });
}
