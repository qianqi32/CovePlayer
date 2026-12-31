import 'package:flutter_test/flutter_test.dart';
import 'package:cove_player/features/subscriptions/subscription_webhook_service.dart';

import 'dart:convert';

import 'package:cove_player/features/subscriptions/subscription_webhook_models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const service = SubscriptionWebhookService();
  const media = SubscriptionMedia(
    title: 'a"b\n\\x',
    movie: false,
    tmdbId: 12,
    seasons: [1, 3],
  );
  SubscriptionWebhook hook(String url) => SubscriptionWebhook(
    id: 'sample',
    name: 'demo',
    url: url,
    headersTemplate: '{"X-Api-Key":"{{apiKey}}"}',
    bodyTemplate: '{"title":"{{title}}","id":{{tmdbId}},"seasons":{{seasons}},"text":"{{seasons}}"}',
  );
  final config = hook('https://example.org/{{mediaType}}?title={{title}}');
  test('模板转义和凭据分离', () {
    final request = service.render(config, media, apiKey: 'private-fixture');
    expect(request.url.queryParameters['title'], media.title);
    expect(request.url.path, '/tv');
    expect(jsonDecode(request.body), {
      'title': media.title,
      'id': 12,
      'seasons': [1, 3],
      'text': '1,3',
    });
    expect(request.headers['X-Api-Key'], 'private-fixture');
    expect(jsonEncode(config.toJson()), isNot(contains('private-fixture')));
  });
  test('拒绝非法地址和鉴权头注入', () {
    for (final url in [
      'file:///x',
      'https:///x',
      'http://{{title}}/',
      'https://user@example.org',
    ]) {
      expect(
        () => service.render(hook(url), media, apiKey: 'key'),
        throwsFormatException,
      );
    }
    expect(
      () => service.render(config, media, apiKey: 'bad\r\nvalue'),
      throwsFormatException,
    );
  });
  test('只接受 2xx 且不回显响应和密钥', () async {
    for (final status in [204, 302, 401, 500]) {
      final result = service.send(
        config,
        media,
        apiKey: 'private-fixture',
        client: MockClient((r) async {
          expect(r.followRedirects, isFalse);
          return http.Response(status == 204 ? '' : 'private-fixture', status);
        }),
      );
      if (status == 204) {
        await result;
      } else {
        await expectLater(
          result,
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              '订阅服务返回 HTTP $status',
            ),
          ),
        );
      }
    }
  });
}
