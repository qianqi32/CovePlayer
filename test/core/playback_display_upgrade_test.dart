import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cove_player/core/mdblist/mdblist_models.dart';
import 'package:cove_player/core/storage/playback_records.dart';
import 'package:cove_player/features/badges/builtin_vector_badges.dart';
import 'package:cove_player/features/badges/local_badge_pack.dart';
import 'package:cove_player/features/library/media_rating_snapshot_store.dart';
import 'package:cove_player/player/playback_startup_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Disk extends PlaybackRecords {
  _Disk() : super('demo');
  Map<String, dynamic> rows = {};
  @override
  Future<Map<String, dynamic>> read() async => rows;
  @override
  Future<void> save(Map<String, dynamic> data, {String? changed}) async {
    rows = jsonDecode(jsonEncode(data));
  }
}

void main() {
  test('起播历史只导出三次白名单数值', () {
    final history = PlaybackStartupHistory();
    for (int i = 0; i < 12; i++) {
      history.record('demo-title', {
        't_total': i,
        'url': 'demo-url',
        't_first_frame': 'demo-token',
      });
    }
    expect(history.items.length, 10);
    expect(history.report, isNot(contains('demo')));
    expect(
      (jsonDecode(history.report.split('\n').last) as List).map(
        (e) => e['t_total'],
      ),
      [11, 10, 9],
    );
    history.clear();
    expect(history.report, isEmpty);
  });

  test('评分预载后按别名同步命中，跨来源合并独立过期', () async {
    final disk = _Disk();
    final first = MediaRatingSnapshotStore(records: disk);
    first.merge(
      ['server:item', 'imdb:demo'],
      [const MdblistRating('imdb', 81, null)],
    );
    first.merge(['imdb:demo'], [const MdblistRating('tmdb', 74, null)]);
    await first.flush();
    disk.rows.values.first['ratings'][0]['at'] = DateTime.now()
        .subtract(const Duration(days: 2))
        .millisecondsSinceEpoch;
    final second = MediaRatingSnapshotStore(records: disk);
    await second.load();
    expect(second.read(['server:item']).length, 2);
    expect(
      second
          .read(['imdb:demo'], age: MediaRatingSnapshotStore.fresh)
          .single
          .source,
      'tmdb',
    );
  });

  testWidgets('三种内置徽章风格共用规格匹配', (tester) async {
    expect(vectorBadgeNames('4K HDR10+ HEVC 10bit Atmos 7.1 WEB-DL'), [
      '4K',
      'HDR10+',
      '10bit',
      'HEVC',
      'Atmos',
      '7.1',
      'WEB-DL',
    ]);
    for (final style in VectorBadgeStyle.values.skip(1)) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: VectorSpecBadge('HEVC', style, 20, true),
        ),
      );
      expect(find.text('HEVC'), findsOneWidget);
    }
  });

  test('本地 ZIP 图标、路径穿越及超额内容', () async {
    final json = utf8.encode(
      '{"filters":[{"name":"高清","pattern":"HD","imageUrl":"icon.svg"}]}',
    );
    Uint8List zip(String path, List<int> data) {
      final archive = Archive()
        ..addFile(ArchiveFile('pack.json', json.length, json))
        ..addFile(ArchiveFile(path, data.length, data));
      return Uint8List.fromList(ZipEncoder().encode(archive));
    }

    final icon = utf8.encode('<svg/>');
    final pack = await parseLocalBadgePack(('demo.zip', zip('icon.svg', icon)));
    expect(pack.groups.values.single.rules.single.localImage, icon);
    expect((await parseLocalBadgePack(('demo.json', json))).count, 1);
    await expectLater(
      parseLocalBadgePack(('demo.zip', zip('../icon.svg', icon))),
      throwsFormatException,
    );
    await expectLater(
      parseLocalBadgePack((
        'demo.zip',
        zip('icon.svg', Uint8List(badgeBudget)),
      )),
      throwsFormatException,
    );
  });
}
