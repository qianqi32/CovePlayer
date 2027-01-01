import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/network/cove_http_client.dart';
import '../../core/network/cove_user_agent.dart';
import '../../core/trakt/trakt_service.dart';

class BangumiScheduleItem {
  const BangumiScheduleItem(this.id, this.title);

  final int id;
  final String title;
}

class BangumiCalendarClient {
  final http.Client _client = CoveNetworkSecurity.createClient(
    service: CoveNetworkService.metadata,
  );
  Future<void> _requestSlot = Future<void>.value();

  void close() => _client.close();

  Future<Map<int, List<BangumiScheduleItem>>> schedule() async {
    final response = await _client
        .get(
          Uri.parse('https://api.bgm.tv/calendar'),
          headers: withCovePlayerUserAgent(),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('Bangumi 返回 HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) throw const FormatException('Bangumi 日历响应无效');
    final schedule = <int, List<BangumiScheduleItem>>{};
    for (final day in decoded) {
      if (day is! Map || day['weekday'] is! Map || day['items'] is! List) {
        throw const FormatException('Bangumi 日历响应无效');
      }
      final weekday = (day['weekday'] as Map)['id'];
      if (weekday is! int || weekday < 1 || weekday > 7) {
        throw const FormatException('Bangumi 日历星期无效');
      }
      final items = <BangumiScheduleItem>[];
      for (final raw in day['items'] as List) {
        if (raw is! Map || raw['id'] is! int) continue;
        final title = (raw['name_cn'] as String?)?.trim();
        final fallback = (raw['name'] as String?)?.trim();
        final name = title?.isNotEmpty == true ? title! : fallback ?? '';
        if (name.isNotEmpty) {
          items.add(BangumiScheduleItem(raw['id'] as int, name));
        }
      }
      schedule[weekday] = List.unmodifiable(items);
    }
    return Map.unmodifiable(schedule);
  }

  Future<List<TraktEpisode>> episodesFor(BangumiScheduleItem subject) async {
    final episodes = <TraktEpisode>[];
    var offset = 0;
    while (true) {
      final slot = _requestSlot;
      _requestSlot = slot.then(
        (_) => Future<void>.delayed(const Duration(milliseconds: 550)),
      );
      await slot;
      final response = await _client
          .get(
            Uri.https('api.bgm.tv', '/v0/episodes', {
              'subject_id': '${subject.id}',
              'limit': '100',
              'offset': '$offset',
            }),
            headers: withCovePlayerUserAgent(),
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw StateError('Bangumi 分集返回 HTTP ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map ||
          decoded['data'] is! List ||
          decoded['total'] is! int) {
        throw const FormatException('Bangumi 分集响应无效');
      }
      final page = decoded['data'] as List;
      for (final raw in page) {
        if (raw is! Map || raw['type'] != 0) continue;
        final date = DateTime.tryParse(raw['airdate'] as String? ?? '');
        final number =
            (raw['ep'] as num?)?.toInt() ?? (raw['sort'] as num?)?.toInt();
        if (date == null || number == null || number <= 0) continue;
        final chinese = (raw['name_cn'] as String?)?.trim() ?? '';
        final original = (raw['name'] as String?)?.trim() ?? '';
        episodes.add(
          TraktEpisode(
            showId: null,
            showTraktId: null,
            showTitle: subject.title,
            showYear: date.year,
            overview: '',
            rating: null,
            title: chinese.isNotEmpty ? chinese : original,
            season: 1,
            number: number,
            firstAired: date,
            episodeType: '',
            source: 'Bangumi',
            sourceItemId: subject.id,
            hasExactAirTime: false,
          ),
        );
      }
      offset += page.length;
      if (page.isEmpty || offset >= (decoded['total'] as int)) break;
    }
    return List.unmodifiable(episodes);
  }
}
