import 'dart:async';

import 'package:cove_player/core/network/origin_traffic_gate.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/viewing_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final uri = Uri.parse('https://media.invalid/items');
  test('同源 API 和图片分别限制 3 和 6，另一个端口独立', () async {
    final gate = OriginTrafficGate();
    final release = Completer<void>();
    var api = 0;
    var images = 0;
    final pending = [
      for (var i = 0; i < 5; i++)
        gate.run(uri, () {
          api++;
          return release.future;
        }),
      for (var i = 0; i < 8; i++)
        gate.run(uri, () {
          images++;
          return release.future;
        }, image: true),
    ];
    await Future<void>.delayed(const Duration(milliseconds: 240));
    expect(api, 3);
    expect(images, 6);
    expect(await gate.run(uri.replace(port: 88), () async => true), isTrue);
    release.complete();
    await Future.wait(pending);
  });
  test('共享冷却上下限和 HTTP 日期', () {
    final gate = OriginTrafficGate();
    gate.response(uri, 503, null);
    expect(gate.remaining(uri.origin), Duration.zero);
    gate.response(uri, 429, '1');
    expect(
      gate.remaining(uri.resolve('/img').origin).inMilliseconds,
      inInclusiveRange(4500, 5000),
    );
    gate.response(uri, 503, '500');
    expect(gate.remaining(uri.origin).inSeconds, inInclusiveRange(119, 120));
    expect(
      parseRetryAfter(
        'Wed, 21 Oct 2015 07:28:00 GMT',
        DateTime.utc(2015, 10, 21, 7, 27),
      ),
      const Duration(minutes: 1),
    );
  });
  testWidgets('进退只在上方两角取消', (tester) async {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(seekCancelCorner(Offset.zero, size), isTrue);
    expect(seekCancelCorner(Offset(size.width, 1), size), isTrue);
    expect(seekCancelCorner(Offset(size.width / 2, 1), size), isFalse);
  });
  test('母语关闭，外语优先母语，手动语言可持久化', () {
    TrackLanguagePreference? choice(String audio) => foreignSubtitleLanguage(
      preferred: TrackLanguagePreference.system,
      locale: 'zh',
      audio: audio,
      label: '',
    );
    expect(choice('zho'), TrackLanguagePreference.system);
    expect(choice('eng'), TrackLanguagePreference.chinese);
    expect(choice('und'), isNull);
    final json = const PlayerUiPreferences(foreignSubtitlesOnly: true).toJson();
    expect(PlayerUiPreferences.fromJson(json)?.foreignSubtitlesOnly, isTrue);
  });
}
