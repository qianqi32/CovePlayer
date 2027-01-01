import 'dart:io';

import 'package:cove_player/core/domain/server.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/media_database.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/player/danmaku/danmu_api.dart';
import 'package:cove_player/features/player/danmaku_episode_matcher.dart';
import 'package:cove_player/features/player/crowd_segments.dart';
import 'package:cove_player/features/player/watch_stats.dart';
import 'package:cove_player/player/mpv_buffer_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const item = MediaItem(
    id: 'm',
    name: '沙丘',
    type: 'Movie',
    isFolder: false,
    year: 2021,
  );
  test('周期按观看时间计算，未观看回退访问时间，备份可还原', () {
    final now = DateTime.now();
    final server = Server(
      id: '1',
      kind: ServerKind.emby,
      url: 'https://example.org',
      token: 'example',
      userId: 'u',
      userName: 'user',
      deviceId: 'd',
      lastOpenedAt: now.subtract(const Duration(days: 9)),
    );
    expect(server.remainingDays(now), isNull);
    expect(server.retentionLabel, '无需保号');
    expect(server.copyWith(keepAliveDays: 7).retentionLabel, '已超保号期');
    final recent = server.copyWith(
      keepAliveDays: 7,
      lastWatchedAt: now.subtract(const Duration(days: 5)),
    );
    expect(recent.retentionLabel, '即将到期 · 剩2天');
    expect(
      Server.decodeList(Server.encodeList([recent])).single.remainingDays(now),
      2,
    );
    expect(recent.copyWith(keepAliveDays: 14).retentionLabel, '5天前 · 剩9天');
  });
  test('跨午夜分桶，拖动、暂停、重复回调不计时，倍速按实际时间计', () {
    final buckets = watchBuckets(DateTime(2026, 1, 1, 0, 0, 2), 5000).toList();
    expect(buckets, [
      (day: '2025-12-31', hour: 23, ms: 3000),
      (day: '2026-01-01', hour: 0, ms: 2000),
    ]);
    final clock = WatchClock();
    expect(clock.sample(0, 0, 2, true), 0);
    expect(clock.sample(1000, 2000, 2, true), 1000);
    expect(clock.sample(1000, 2000, 2, true), 0);
    expect(clock.sample(2000, 40000, 2, true), 0);
    expect(clock.sample(3000, 42000, 2, false), 0);
    expect(clock.sample(4000, 43000, 1, true), 0);
    expect(clock.sample(5000, 43000, 1, true), 0);
  });
  test('同一媒体多次播放按天合计，重复刷盘不多计，锁定来源不可见', () async {
    final dir = await Directory.systemTemp.createTemp('cove_day');
    final db = await MediaDatabase.open(dir);
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
    final change = WatchRecorder.changes.first;
    for (final hour in [10, 11]) {
      final recorder = WatchRecorder(database: db);
      for (var second = 0; second <= 7; second++) {
        recorder.tick(
          'private',
          item,
          second * 1000,
          9000,
          1,
          true,
          DateTime(2026, 1, 2, hour, 0, second),
        );
      }
      recorder.flush();
      recorder.flush();
      await recorder.pendingWrites;
    }
    expect(await change, 'private');
    final broken = WatchRecorder(database: db);
    for (var second = 0; second < 2; second++) {
      broken.tick(
        'broken',
        item,
        second * 1000,
        9000,
        1,
        true,
        DateTime(2026, 1, 2, 12, 0, second),
      );
    }
    broken.flush();
    await broken.pendingWrites;
    await db.customStatement(
      "UPDATE watch_stats_media SET snapshot = '{' WHERE resource_id = 'broken'",
    );
    final data = await WatchDayEntry.load({'private', 'broken'}, database: db);
    expect(data.single.ms, 14000);
    expect(data.single.position, 7000);
    expect(await WatchDayEntry.load({'public'}, database: db), isEmpty);
  });
  test('片头片尾支持秒、毫秒、列表、无效段与第二来源回退及本地缓存', () async {
    final dir = await Directory.systemTemp.createTemp('cove_stats');
    final db = await MediaDatabase.open(dir);
    addTearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
    final entries = CrowdSegments.parse({
      'intro': [
        {'start': 1.25, 'end': 12.5},
      ],
      'credits': {'start': 10, 'end': 5},
    });
    expect(entries.single.start.inMilliseconds, 1250);
    final calls = <Uri>[];
    final client = MockClient((r) async {
      calls.add(r.url);
      if (r.url.host == 'api.theintrodb.org') return http.Response('{}', 404);
      return http.Response(
        '{"recap":{"start_ms":500,"end_ms":12000},"outro":{"start_sec":50,"end_sec":60}}',
        200,
      );
    });
    for (var i = 0; i < 2; i++) {
      final result = await CrowdSegments.lookup(
        imdb: 'tt00001',
        season: 2,
        episode: 3,
        client: client,
        database: db,
      );
      expect(result.map((e) => e.type), ['Intro', 'Outro']);
      expect(result.first.start.inMilliseconds, 500);
      expect(result.last.end.inSeconds, 60);
    }
    expect(calls.length, 2);
    expect(calls.last.queryParameters['season'], '2');
    expect(calls.last.queryParameters['episode'], '3');
    await db.customStatement('UPDATE snapshots SET saved=0');
    await CrowdSegments.lookup(
      imdb: 'tt00001',
      season: 2,
      episode: 3,
      client: client,
      database: db,
    );
    expect(calls.length, 4);
  });
  test('蜂窝网络限制不提升原配置，返回 Wi-Fi 恢复', () {
    const max = BufferByteLimit.mib128;
    final mobile = MpvBufferPolicy.networkLimit(max, 16);
    expect(mobile, BufferByteLimit.mib16);
    expect(MpvBufferPolicy.networkLimit(mobile, 64), mobile);
    expect(
      MpvBufferPolicy.resolve(
        BufferPreset.lessStalls,
        byteLimit: mobile,
        timeLimit: BufferTimeLimit.seconds10,
      ).readAheadSeconds,
      10,
    );
    expect(MpvBufferPolicy.networkLimit(max, null), max);
  });
  test('同名电影按年份加权，关闭后不强制年份', () {
    final request = DanmuApiRequest.fromMediaItem(item);
    final plain = DanmuApiRequest.fromMediaItem(item, withYear: false);
    expect(plain.year, isNull);
    expect(plain.fileName, '沙丘');
    final options = [
      for (final year in [1984, 2021])
        DanmuApiMatchCandidate(
          episodeId: year,
          label: '沙丘 ($year)',
          animeTitle: '沙丘 ($year)',
          automaticMatch: true,
        ),
    ];
    const matcher = DanmakuEpisodeMatcher();
    expect(
      matcher
          .selectBestAutomaticCandidate(request: request, candidates: options)
          ?.episodeId,
      2021,
    );
    expect(
      matcher
          .selectBestAutomaticCandidate(
            request: plain,
            candidates: [options.first],
          )
          ?.episodeId,
      1984,
    );
  });
}
