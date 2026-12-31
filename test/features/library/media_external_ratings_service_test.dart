import 'dart:convert';

import 'package:cove_player/core/mdblist/mdblist_models.dart';
import 'package:cove_player/core/mdblist/mdblist_batch_queue.dart';
import 'package:cove_player/core/mdblist/mdblist_cache.dart';
import 'package:cove_player/core/mdblist/mdblist_credentials.dart';
import 'package:cove_player/core/mdblist/mdblist_client.dart';
import 'package:cove_player/features/library/media_external_ratings.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('只读设备码授权等待、降速与确认', () async {
    final intervals = <int>[];
    var count = 0;
    final client = MockClient((request) async {
      if (count++ == 0) {
        expect(request.bodyFields['scope'], 'read');
        return http.Response(
          jsonEncode({
            'verification_uri': 'https://mdblist.com/oauth/device/',
            'device_code': 'sample',
            'user_code': 'sample',
            'expires_in': 120,
            'interval': 3,
          }),
          200,
        );
      }
      if (count < 4) {
        return http.Response(
          jsonEncode({
            'error': count == 2 ? 'authorization_pending' : 'slow_down',
          }),
          400,
        );
      }
      return http.Response('{}', 200);
    });
    await MdblistOAuth(client).authorize(
      (code, _) => expect(code, 'sample'),
      () => true,
      wait: (duration) async {
        intervals.add(duration.inSeconds);
      },
    );
    expect(intervals, [3, 3, 8]);
  });
  test('7 天正负缓存与 200 条去重分批', () {
    final now = DateTime.now();
    final cache = MdblistCache({});
    cache.put('movie:1', [], now: now);
    cache.put('movie:2', [const MdblistRating('imdb', 85, null)]);
    final restored = MdblistCache(jsonDecode(jsonEncode(cache.rows)));
    expect(restored.get('movie:2')!.single.value, '8.5');
    final batches = MdblistBatchQueue().take(
      mediaType: 'movie',
      ids: [3, ...List.generate(203, (n) => n + 1)],
      cache: restored,
    );
    expect(batches.map((b) => b.ids.length), [200, 1]);
    expect(
      restored.get('movie:1', now: now.add(const Duration(days: 7))),
      isNull,
    );
  });
  test('429 冷却，授权与密钥互斥', () async {
    var calls = 0;
    final client = MdblistClient(
      MockClient((request) async {
        calls++;
        expect(request.url.query, isEmpty);
        return http.Response('', 429, headers: {'retry-after': '30'});
      }),
      accessToken: 'fixture',
      apiKey: 'fixture',
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(
        client.fetch('movie', [1], detail: true),
        throwsStateError,
      );
    }
    expect(calls, 1);
  });
  test('仅展示有效来源并保留 TMDB 基线', () {
    const item = MediaItem(
      id: 'a',
      type: 'Movie',
      name: 'test',
      isFolder: false,
      providerIds: {'Imdb': 'sample'},
    );
    expect(ratingBadges(item, []), isEmpty);
    final scores = parseMdblistRatings([
      {'source': 'letterboxd', 'value': 4},
      {'source': 'imdb', 'value': null},
    ]);
    expect(ratingBadges(item, scores, 8.3).map((b) => b.value), ['8.3', '4.0']);
  });
}
