import 'dart:convert';

class ExternalPlayLink {
  const ExternalPlayLink._(
    this.url,
    this.title,
    this.position,
    this.subtitle,
    this.headers,
  );
  final Uri url;
  final String? title;
  final Duration position;
  final Uri? subtitle;
  final Map<String, String> headers;
  static final _control = RegExp(r'[\x00-\x1f\x7f]');

  static Uri _http(String raw) {
    final uri = Uri.parse(raw);
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.port < 1 ||
        uri.port > 65535 ||
        RegExp(r'[\s\\%]').hasMatch(uri.host) ||
        raw.contains('\\') ||
        _control.hasMatch(raw) ||
        RegExp(
          r'%(?:0[0-9a-f]|1[0-9a-f]|7f)',
          caseSensitive: false,
        ).hasMatch(raw)) {
      throw const FormatException('播放或字幕地址无效');
    }
    return uri;
  }

  static ExternalPlayLink parse(String raw) {
    if (raw.length > 16384 || _control.hasMatch(raw)) {
      throw const FormatException();
    }
    final uri = Uri.parse(raw);
    if (uri.scheme != 'coveplayer' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        !(uri.host == 'play' && (uri.path.isEmpty || uri.path == '/') ||
            uri.host == 'x-callback-url' && uri.path == '/play') ||
        uri.queryParametersAll.values.any((v) => v.length != 1)) {
      throw const FormatException();
    }
    final params = uri.queryParameters;
    final title = params['title']?.replaceAll(_control, ' ').trim();
    final time = params['position'] ?? '0';
    final amount = double.tryParse(time.replaceFirst(RegExp(r'm?s$'), ''));
    if (amount == null || !amount.isFinite) throw const FormatException();
    final ms = amount * (time.endsWith('ms') ? 1 : 1000);
    final headers = <String, String>{};
    final data = jsonDecode(params['headers'] ?? '{}');
    if (data is! Map || data.length > 6) throw const FormatException();
    const allowed = {
      'user-agent',
      'referer',
      'origin',
      'accept',
      'accept-language',
      'cache-control',
    };
    final seen = <String>{};
    for (final entry in data.entries) {
      final name = entry.key as String;
      final value = entry.value;
      if (!allowed.contains(name.toLowerCase()) ||
          !seen.add(name.toLowerCase()) ||
          value is! String ||
          value.length > 1024 ||
          _control.hasMatch(value)) {
        throw const FormatException('请求头无效');
      }
      headers[name] = value;
    }
    return ExternalPlayLink._(
      _http(params['url'] ?? ''),
      title == null || title.isEmpty
          ? null
          : String.fromCharCodes(title.runes.take(160)),
      Duration(
        milliseconds: ms
            .clamp(0, const Duration(days: 7).inMilliseconds)
            .round(),
      ),
      params['sub'] == null ? null : _http(params['sub']!),
      headers,
    );
  }

  Map<String, Object?> toRequest() => {
    'items': [
      {'uri': url.toString(), 'title': title},
    ],
    'start': 0,
    'position': position.inMilliseconds,
    'headers': headers,
    'subtitles': [
      if (subtitle != null) {'uri': subtitle.toString(), 'selected': true},
    ],
  };
}
