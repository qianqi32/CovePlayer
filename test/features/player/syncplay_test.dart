import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/player/syncplay/syncplay_codec.dart';
import 'package:cove_player/features/player/syncplay/syncplay_engine.dart';
import 'package:cove_player/features/player/syncplay/syncplay_models.dart';

void main() {
  test('Syncplay Hello uses lowercase MD5 and sanitized file name', () {
    final config = const SyncplayConfig(host: 'localhost', username: '小明', room: 'r', password: 'secret');
    final hello = SyncplayCodec.hello(config)['Hello'] as Map;
    expect(hello['password'], '5ebe2294ecd0e0f08eab7690d2a6ee69');
    final file = SyncplayCodec.setFile(r'C:\private\episode.mkv?token=x', 120)['Set'] as Map;
    expect((file['file'] as Map)['name'], 'episode.mkv');
    final link = SyncplayCodec.setFile('https://example.invalid/play/123?token=x', 120);
    expect((link['Set'] as Map)['file']['name'], '视频');
    final local = SyncplayCodec.setFile('/private/第 1 集.mkv#part', 120);
    expect((local['Set'] as Map)['file']['name'], '第 1 集.mkv');
  });

  test('Syncplay codec parses state, peers and chat', () {
    final state = SyncplayCodec.decode({'State': {'playstate': {'position': 3.5, 'paused': false, 'doSeek': true}, 'ping': {'serverRtt': 0.2}, 'ignoringOnTheFly': {'server': 2}}});
    expect(state.remote!.position, 3.5);
    expect(state.remote!.serverIgnore, 2);
    final chat = SyncplayCodec.decode({'Chat': {'username': 'a', 'message': 'hi'}});
    expect(chat.message, 'hi');
  });

  test('Syncplay engine slows down, restores speed and hard seeks', () {
    final engine = SyncplayEngine()..userBaseSpeed = 1.25;
    final slow = engine.reconcile(localPosition: 10, localPaused: false, remotePosition: 8, remotePaused: false, remoteDoSeek: false, remoteRtt: 0);
    expect(slow.type, 'speed');
    expect(slow.speed, closeTo(1.1875, .0001));
    final restore = engine.reconcile(localPosition: 8.05, localPaused: false, remotePosition: 8, remotePaused: false, remoteDoSeek: false, remoteRtt: 0);
    expect(restore.type, 'speed');
    expect(restore.speed, 1.25);
    final seek = engine.reconcile(localPosition: 20, localPaused: false, remotePosition: 1, remotePaused: false, remoteDoSeek: false, remoteRtt: 0);
    expect(seek.type, 'seek');
  });
}
