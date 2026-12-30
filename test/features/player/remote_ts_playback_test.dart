import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/player/mpv_network_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const server = Server(
    id: 'test',
    kind: ServerKind.emby,
    url: 'https://server.invalid',
    token: '',
    userId: 'test',
    userName: '',
    deviceId: 'test',
  );
  PlaybackTarget resolve({
    bool transcode = false,
    bool supportsDirectPlay = true,
    String container = 'mpegts',
  }) => const PlaybackResolver().fromPlaybackInfo(server, 'episode', {
    'MediaSources': [
      {
        'Id': 'source',
        'Container': container,
        'RunTimeTicks': 15430000000,
        'DirectStreamUrl': '/Videos/episode/original.strm',
        'SupportsDirectStream': true,
        'SupportsDirectPlay': supportsDirectPlay,
        'SupportsTranscoding': transcode,
        'MediaStreams': [
          {'Type': 'Video', 'Codec': 'hevc', 'Index': 0},
          {'Type': 'Audio', 'Codec': 'aac', 'Index': 1},
        ],
      },
    ],
  });

  test('远程 TS 唯一直连路径在切换内核和恢复进度时保留', () {
    final target = resolve().copyWith(
      resumePosition: const Duration(seconds: 5),
    );
    expect(target.playMethod, 'DirectStream');
    expect(target.isRemoteDirectSource, isTrue);
    expect(target.serverFallbackAvailable, isFalse);
    expect(resolve(supportsDirectPlay: false).serverFallbackAvailable, isFalse);
    expect(target.isRemoteTransportStream, isTrue);
    expect(resolve(transcode: true).serverFallbackAvailable, isTrue);
    expect(resolve(container: 'mkv').isRemoteTransportStream, isFalse);
    expect(target.copyWith(isLive: true).isRemoteTransportStream, isFalse);
    expect(
      target
          .copyWith(sourceMimeType: 'application/x-mpegURL')
          .isRemoteTransportStream,
      isFalse,
    );
  });

  test('只有远程 Path 的直放仍允许切回服务器静态端点', () {
    final info = {
      'MediaSources': [
        {
          'Id': 'source',
          'IsRemote': true,
          'Path': 'https://media.invalid/episode.ts',
          'SupportsDirectPlay': true,
          'SupportsTranscoding': false,
        },
      ],
    };
    const resolver = PlaybackResolver();
    final direct = resolver.fromPlaybackInfo(server, 'episode', info);
    expect(direct.serverFallbackAvailable, isTrue);
    final fallback = resolver.fromPlaybackInfo(
      server,
      'episode',
      info,
      preferRemoteDirectSource: false,
    );
    expect(fallback.isRemoteDirectSource, isFalse);
    expect(fallback.source.host, 'server.invalid');
  });

  test('远程 TS 已开流但缓冲标识提前消失时，允许第 54 秒到来的首帧', () {
    bool wait(int seconds, {bool opened = true, bool remote = true}) =>
        MpvNetworkPolicy.waitForFirstFrame(
          elapsed: Duration(seconds: seconds),
          opened: opened,
          remote: remote,
        );
    expect(wait(35), isTrue);
    expect(wait(54), isTrue);
    expect(wait(60), isFalse);
    expect(wait(65), isFalse);
    expect(wait(35, opened: false), isFalse);
    expect(wait(35, remote: false), isFalse);
  });

  test('TS 已知时长时跳过尾部读取，尊重用户自定义及关闭重连', () {
    final source = resolve().source;
    expect(
      MpvNetworkPolicy.reconnectOptions(
        source,
        '',
        enabled: false,
        skipDurationProbe: true,
      ),
      'multiple_requests=1,skip_estimate_duration_from_pts=1',
    );
    expect(
      MpvNetworkPolicy.reconnectOptions(
        source,
        'multiple_requests=1,skip_estimate_duration_from_pts=0',
        enabled: false,
        skipDurationProbe: true,
      ),
      isNull,
    );
    expect(
      MpvNetworkPolicy.reconnectOptions(source, '', enabled: true),
      isNot(contains('skip_estimate_duration_from_pts')),
    );
  });
}
