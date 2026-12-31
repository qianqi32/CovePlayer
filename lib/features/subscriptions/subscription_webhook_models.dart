enum WebhookPreset {
  custom(
    '自定义',
    '{"title":"{{title}}","originalTitle":"{{originalTitle}}","tmdbId":{{tmdbId}},"mediaType":"{{mediaType}}","seasons":{{seasons}}}',
  ),
  overseerr(
    'Overseerr / Jellyseerr',
    '{"mediaType":"{{mediaType}}","mediaId":{{tmdbId}},"seasons":{{seasons}}}',
    path: '/api/v1/request',
  ),
  sonarr(
    'Sonarr',
    '{"title":"{{title}}","tvdbId":{{tvdbId}},"qualityProfileId":1,"rootFolderPath":"/tv","monitored":true,"seasons":{{seasonObjects}},"addOptions":{"searchForMissingEpisodes":true}}',
    path: '/api/v3/series',
  ),
  radarr(
    'Radarr',
    '{"title":"{{title}}","tmdbId":{{tmdbId}},"qualityProfileId":1,"rootFolderPath":"/movies","monitored":true,"addOptions":{"searchForMovie":true}}',
    path: '/api/v3/movie',
  ),
  telegram(
    'Telegram Bot',
    '{"chat_id":"替换为会话 ID","text":"{{title}} ({{year}}) {{seasons}}"}',
    path: '/bot{{apiKey}}/sendMessage',
  );

  const WebhookPreset(this.label, this.body, {this.path = ''});
  final String label, body, path;
  String get headers => switch (this) {
    WebhookPreset.custom || WebhookPreset.telegram => '{}',
    _ => '{"X-Api-Key":"{{apiKey}}"}',
  };
}

class SubscriptionWebhook {
  const SubscriptionWebhook({
    required this.id,
    required this.name,
    required this.url,
    this.preset = WebhookPreset.custom,
    this.method = 'POST',
    this.headersTemplate = '{}',
    this.bodyTemplate = '{}',
    this.enabled = true,
  });
  final String id, name, method, url, headersTemplate, bodyTemplate;
  final WebhookPreset preset;
  final bool enabled;
  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'method': method,
    'preset': preset.name,
    'enabled': enabled,
  };
  factory SubscriptionWebhook.fromJson(Map data) => SubscriptionWebhook(
    id: data['id'],
    name: data['name'],
    url: data['url'],
    method: data['method'],
    preset: WebhookPreset.values.byName(data['preset']),
    headersTemplate: data['headersTemplate'],
    bodyTemplate: data['bodyTemplate'],
    enabled: data['enabled'],
  );
}

class SubscriptionMedia {
  const SubscriptionMedia({
    required this.title,
    required this.tmdbId,
    required this.movie,
    this.originalTitle,
    this.year,
    this.imdbId,
    this.tvdbId,
    this.seasons = const [],
  });
  final String title;
  final String? originalTitle, imdbId;
  final int tmdbId;
  final int? year, tvdbId;
  final bool movie;
  final List<int> seasons;
  Map<String, Object> get fields => {
    'title': title,
    'originalTitle': originalTitle ?? title,
    'year': year ?? '',
    'tmdbId': tmdbId,
    'imdbId': imdbId ?? '',
    'tvdbId': tvdbId ?? '',
    'mediaType': movie ? 'movie' : 'tv',
    'seasons': seasons,
    'seasonObjects': [
      for (final n in seasons) {'seasonNumber': n, 'monitored': true},
    ],
  };
}
