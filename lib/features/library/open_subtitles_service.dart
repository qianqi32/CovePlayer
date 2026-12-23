import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/storage/cove_secure_storage.dart';
import 'assrt_subtitle_service.dart';

class OpenSubtitlesService {
  OpenSubtitlesService(this.credentials);

  static const _storageKey = 'open_subtitles_credentials';
  static const _timeout = Duration(seconds: 20);
  final Map<String, String> credentials;
  final _client = http.Client();
  final _files = <int, List<AssrtSubtitleFile>>{};
  String? _session;
  String _host = 'api.opensubtitles.com';

  static Future<Map<String, String>> read() async {
    final stored = await coveSecureStorage.read(key: _storageKey);
    if (stored == null) return {};
    return Map<String, String>.from(jsonDecode(stored) as Map);
  }

  static Future<void> save(Map<String, String> values) async {
    if (values.isEmpty) {
      await coveSecureStorage.delete(key: _storageKey);
      return;
    }
    await coveSecureStorage.write(key: _storageKey, value: jsonEncode(values));
  }

  Future<Map> _request(
    String path, {
    Map<String, String>? query,
    Map? body,
  }) async {
    final request =
        http.Request(
            body == null ? 'GET' : 'POST',
            Uri.https(_host, '/api/v1/$path', query),
          )
          ..followRedirects = false
          ..headers.addAll({
            'Api-Key': credentials['key']!,
            'User-Agent': 'CovePlayer v0.1.3',
            'Accept': 'application/json',
            if (_session != null) 'Authorization': 'Bearer $_session',
          });
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final response = await _client.send(request).timeout(_timeout);
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      await response.stream.listen(null).cancel();
      throw AssrtSubtitleException(switch (code) {
        401 || 403 => 'OpenSubtitles 认证失败，请检查 API Key 或账号',
        406 => 'OpenSubtitles 下载额度已用完',
        429 => 'OpenSubtitles 请求过于频繁，请稍后重试',
        _ => 'OpenSubtitles 请求失败（HTTP $code）',
      });
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(_timeout)) {
      if (bytes.length + chunk.length > 2 * 1024 * 1024) {
        throw const AssrtSubtitleException('OpenSubtitles 响应过大');
      }
      bytes.add(chunk);
    }
    final data = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (data is! Map) {
      throw const AssrtSubtitleException('OpenSubtitles 响应格式异常');
    }
    return data;
  }

  Future<List<AssrtSubtitleResult>> search(
    String keyword,
    String language, {
    String? imdb,
    String? tmdb,
    int? season,
    int? episode,
  }) async {
    final id = imdb?.replaceFirst(RegExp(r'^tt'), '');
    final response = await _request(
      'subtitles',
      query: {
        'languages': language,
        if (int.tryParse(id ?? '') != null)
          'imdb_id': id!
        else if (int.tryParse(tmdb ?? '') != null)
          'tmdb_id': tmdb!
        else
          'query': keyword,
        if (season != null) 'season_number': '$season',
        if (episode != null) 'episode_number': '$episode',
      },
    );
    final data = response['data'];
    if (data is! List) throw const AssrtSubtitleException('缺少字幕搜索结果');
    _files.clear();
    final results = <AssrtSubtitleResult>[];
    for (final row in data.whereType<Map>()) {
      final attributes = row['attributes'];
      if (attributes is! Map || attributes['files'] is! List) continue;
      final files = <AssrtSubtitleFile>[];
      for (final entry in (attributes['files'] as List).whereType<Map>()) {
        final fileId = int.tryParse('${entry['file_id']}');
        if (fileId == null || fileId <= 0) continue;
        final name = (entry['file_name'] as String?)?.trim() ?? '';
        files.add(
          AssrtSubtitleFile(
            name: name.isEmpty ? '字幕 $fileId' : name,
            codec: 'srt',
            url: Uri(scheme: 'opensubtitles', path: '$fileId'),
          ),
        );
      }
      if (files.isEmpty) continue;
      final index = results.length;
      _files[index] = files;
      final release = (attributes['release'] as String?)?.trim() ?? '';
      results.add(
        AssrtSubtitleResult(
          id: index,
          name: release.isEmpty ? files.first.name : release,
          detail:
              '${attributes['language'] ?? language} · SRT · ${files.length} 个文件',
        ),
      );
    }
    return results;
  }

  List<AssrtSubtitleFile> files(int id) => _files[id]!;

  Future<AssrtSubtitleFile> resolve(AssrtSubtitleFile file) async {
    if (credentials.containsKey('username') && _session == null) {
      final login = await _request(
        'login',
        body: {
          'username': credentials['username'],
          'password': credentials['password'],
        },
      );
      final token = login['token'];
      if (token is! String || token.isEmpty) {
        throw const AssrtSubtitleException('OpenSubtitles 登录失败');
      }
      _session = token;
      final host = login['base_url'];
      if (host is String &&
          RegExp(r'^[a-z0-9-]+[.]opensubtitles[.]com$').hasMatch(host)) {
        _host = host;
      }
    }
    final response = await _request(
      'download',
      body: {
        'file_id': int.parse(file.url.pathSegments.last),
        'sub_format': 'srt',
      },
    );
    final link = Uri.tryParse(response['link'] as String? ?? '');
    if (link == null ||
        link.scheme != 'https' ||
        link.host.isEmpty ||
        link.userInfo.isNotEmpty) {
      throw const AssrtSubtitleException('OpenSubtitles 下载地址无效');
    }
    return AssrtSubtitleFile(name: file.name, codec: file.codec, url: link);
  }

  void dispose() => _client.close();
}
