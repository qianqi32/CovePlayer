import 'dart:convert';

import 'package:cove_player/features/servers/server_import_link.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/batch_server_import.dart';
import 'package:cove_player/features/servers/server_import_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final parse = ExternalServerImportLink.parse;
  const base = 'coveplayer://import?url=https://main.invalid&username=demo';
  test('入口、大小写、别名和拆分主线路', () {
    for (final entry in ['import', 'IMPORT-SERVER', 'x-callback-url/IMPORT']) {
      final d = parse(
        'COVEPLAYER://$entry?host=media.invalid&port=8443&path=%2Femby&serverType=jellyfin&user=test&pwd=a%2Bb&title=A&note=B',
      );
      expect(d.url, 'https://media.invalid:8443/emby');
      expect(d.kind, ServerKind.jellyfin);
      expect(
        [d.username, d.password, d.displayName, d.remark],
        ['test', 'a+b', 'A', 'B'],
      );
    }
    final d = parse(
      'coveplayer://import?href=https://main.invalid&protocol=plex&accessToken=sample&userId=test',
    );
    expect(d.accessToken, 'sample');
    expect(d.kind, ServerKind.plex);
  });
  test('64 条命名线路的文本、JSON、编号、重复参数与主线路去重', () {
    final urls = List.generate(64, (i) => 'https://r$i.invalid');
    final json = jsonEncode([
      for (final u in urls) {'url': u, 'name': '移动'},
    ]);
    for (final query in [
      'routes=${Uri.encodeComponent(urls.map((u) => "移动;$u").join(","))}',
      'lines=${Uri.encodeComponent(json)}',
      [
        for (var i = 1; i <= 64; i++)
          'address$i=${urls[i - 1]}&address${i}name=移动',
      ].join('&'),
      [for (var i = 1; i <= 64; i++) 'line$i=${urls[i - 1]}&line${i}title=移动']
          .join('&'),
      urls.map((u) => 'route=$u;移动').join('&'),
    ]) {
      final draft = parse(
        '$base&$query&backup=https://main.invalid/&backup=${urls.last}',
      );
      expect(draft.routes, urls);
      expect(draft.namedRoutes.map((r) => r.name), everyElement('移动'));
      expect(
        () => parse('$base&$query&backup=https://other.invalid'),
        throwsFormatException,
      );
    }
  });
  test('拒绝异常地址、非法类型、长度与凭据错误', () {
    for (final v in [
      'ftp://example.org',
      'https://a:b@example.org',
      'https://a.invalid?q=b',
      'https://a.invalid#x',
    ]) {
      expect(
        () => parse('coveplayer://import?user=x&url=${Uri.encodeComponent(v)}'),
        throwsFormatException,
      );
    }
    for (final q in [
      'type=other',
      'icon=file:///tmp/a',
      'danmu=ftp://bad',
      'remark=${'a' * 241}',
      'name=${'x' * 121}',
      'route=ftp://x',
      'unused=${'x' * 32769}',
    ]) {
      expect(() => parse('$base&$q'), throwsFormatException);
    }
    expect(
      () => parse('coveplayer://import?url=https://x.invalid'),
      throwsFormatException,
    );
  });
  testWidgets('预览展示 48 条线路和令牌提示，可勾选与保留名称', (tester) async {
    final draft = parse(
      '$base&token=sample&routes=${List.generate(48, (i) => "https://r$i.invalid;线路$i").join(",")}',
    );
    List<BatchServerDraft>? accepted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                accepted = await showDialog<List<BatchServerDraft>>(
                  context: context,
                  builder: (_) => ServerImportPreview(
                    entries: [BatchServerParseResult(draft: draft)],
                  ),
                );
              },
              child: const Text('预览'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('预览'));
    await tester.pumpAndSettle();
    expect(find.textContaining('备用线路 48 条'), findsOneWidget);
    expect(find.textContaining('令牌校验'), findsOneWidget);
    expect(find.textContaining('sample'), findsNothing);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, false);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('开始验证并导入'));
    await tester.pumpAndSettle();
    expect(accepted!.single.namedRoutes.last.name, '线路47');
    expect(accepted!.single.accessToken, 'sample');
  });
}
