import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/library/external_play_link.dart';

void main() {
  String link({
    String url = 'https://example.org/v',
    String? sub,
    String? headers,
    String position = '12.5',
  }) => Uri(
    scheme: 'coveplayer',
    host: 'play',
    queryParameters: {
      'url': url,
      'position': position,
      'title': '电影',
      'sub': ?sub,
      'headers': ?headers,
    },
  ).toString();
  test('外部链接透传字幕标题和进度', () {
    final p = ExternalPlayLink.parse(
      link(
        sub: 'https://example.org/a.ass',
        headers: '{"Referer":"https://example.org"}',
      ),
    );
    expect(p.position.inMilliseconds, 12500);
    expect(p.title, '电影');
    expect(p.subtitle!.path, '/a.ass');
    expect(p.headers.length, 1);
    expect(
      ExternalPlayLink.parse(
        link(position: '120ms').replaceFirst('//play', '//x-callback-url/play'),
      ).position.inMilliseconds,
      120,
    );
    expect(
      ExternalPlayLink.parse(link(position: '-1')).position,
      Duration.zero,
    );
  });
  test('拒绝本地文件、脚本和注入', () {
    for (final raw in [
      link(url: 'file:///a'),
      link(sub: 'javascript:1'),
      link(url: 'http:///empty'),
      link(headers: '{"Authorization":"a"}'),
      link(headers: r'{"User-Agent":"x\r\ny"}'),
      link().replaceFirst('//play', '//oauth'),
    ]) {
      expect(() => ExternalPlayLink.parse(raw), throwsFormatException);
    }
  });
}
