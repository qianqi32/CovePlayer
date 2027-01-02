import 'server.dart';

class BatchServerDraft {
  const BatchServerDraft({
    required this.line,
    required this.url,
    required this.username,
    required this.password,
    required this.kind,
    this.routes = const [],
    this.danmuUrl = '',
    this.displayName = '',
    this.remark = '',
    this.namedRoutes = const [],
    this.accessToken = '',
    this.userId = '',
    this.iconUrl,
    this.isPrivate = false,
    this.hiddenLibraryIds = const [],
    this.libraryOrder = const [],
  });

  final int line;
  final String url;
  final String username;
  final String password;
  final ServerKind kind;
  final List<String> routes;
  final String danmuUrl;
  final String displayName, remark, accessToken, userId;
  final String? iconUrl;
  final bool isPrivate;
  final List<ServerRoutePreference> namedRoutes;
  final List<String> hiddenLibraryIds, libraryOrder;
  List<ServerRoutePreference> get allRoutes => {
    for (final url in routes) url: ServerRoutePreference(name: '', url: url),
    for (final route in namedRoutes) route.url: route,
  }.values.toList();
}

class BatchServerParseResult {
  const BatchServerParseResult({this.draft, this.error});

  final BatchServerDraft? draft;
  final String? error;
  bool get isValid => draft != null;
}

List<BatchServerParseResult> parseBatchServers(String value) {
  if (RegExp(
    r'(?:地址|线路|服务器URL|账号|用户密码|用户名|密码)\s*[:：]',
    caseSensitive: false,
  ).hasMatch(value)) {
    return _parseSharedText(value);
  }
  final results = <BatchServerParseResult>[];
  final lines = value.split(RegExp(r'\r?\n'));
  for (var index = 0; index < lines.length; index++) {
    final line = lines[index].trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parts = line
        .split(line.contains('|') ? '|' : ',')
        .map((part) => part.trim())
        .toList();
    if (parts.length < 3 ||
        parts.length > 4 ||
        parts.take(3).any((part) => part.isEmpty)) {
      results.add(
        const BatchServerParseResult(error: '格式应为 地址 | 用户名 | 密码 | 类型'),
      );
      continue;
    }
    final kind = switch (parts.length == 4 ? parts[3].toLowerCase() : 'emby') {
      'emby' => ServerKind.emby,
      'jellyfin' => ServerKind.jellyfin,
      _ => null,
    };
    if (kind == null) {
      results.add(const BatchServerParseResult(error: '类型仅支持 emby 或 jellyfin'));
      continue;
    }
    results.add(
      BatchServerParseResult(
        draft: BatchServerDraft(
          line: index + 1,
          url: parts[0],
          username: parts[1],
          password: parts[2],
          kind: kind,
        ),
      ),
    );
  }
  return results;
}

List<BatchServerParseResult> _parseSharedText(String value) {
  final fields = <String, String>{};
  final links = <String>{};
  final address = RegExp(
    r'^(?:服务器(?:地址|url)?|地址|(?:备用|主|直连|国内|海外)?线路[一二三四五六七八九\d]*)(?:地址)?$',
    caseSensitive: false,
  );
  for (final raw in value.split(RegExp(r'\r?\n'))) {
    final line = raw.trim().replaceFirst(
      RegExp(r'^[^a-zA-Z0-9\u4e00-\u9fff]+'),
      '',
    );
    final field = RegExp(r'^([^：:]+)[:：]\s*(.*)$').firstMatch(line);
    if (field == null) continue;
    final key = field[1]!.trim().replaceAll(' ', '');
    final content = field[2]!.trim();
    if (address.hasMatch(key) || line.startsWith(RegExp(r'https?://'))) {
      for (final match in RegExp(
        r'https?://[^\s,，;；]+',
        caseSensitive: false,
      ).allMatches(line)) {
        links.add(match[0]!);
      }
      if (address.hasMatch(key) &&
          !content.contains('://') &&
          content.isNotEmpty &&
          content.contains('.')) {
        links.add('https://$content');
      }
    } else {
      fields[key] = content;
    }
  }
  final password = fields['用户密码'] ?? fields['密码'] ?? '';
  final user = fields['用户名'] ?? fields['账号'] ?? fields['用户'] ?? '';
  final type = fields['服务器类型'] ?? fields['类型'] ?? '';
  final urls = links
      .map(
        (url) => serverImportUrl(url, port: fields['端口'], path: fields['路径']),
      )
      .nonNulls
      .toList();
  if (urls.isEmpty || user.isEmpty) {
    return [const BatchServerParseResult(error: '未找到服务器地址或用户名')];
  }
  return [
    BatchServerParseResult(
      draft: BatchServerDraft(
        line: 1,
        url: urls.first,
        routes: urls.skip(1).toList(),
        username: user,
        password: password,
        kind: type.toLowerCase().contains('jelly')
            ? ServerKind.jellyfin
            : ServerKind.emby,
        danmuUrl: fields['弹幕接口'] ?? fields['弹幕API'] ?? '',
      ),
    ),
  ];
}

String? serverImportUrl(String value, {String? port, String? path}) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.authority.contains('@') ||
      RegExp(r'[\s\\%]').hasMatch(uri.host) ||
      RegExp(r'[\x00-\x1f\\\x7f]').hasMatch(value) ||
      (port != null && !uri.hasPort && int.tryParse(port) == null) ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final number = uri.hasPort ? uri.port : int.tryParse(port ?? '');
  if (number != null && (number <= 0 || number > 65535)) return null;
  return uri
      .replace(
        port: number,
        path: uri.path.isEmpty || uri.path == '/' ? path : null,
      )
      .toString();
}

class BatchServerImportResult {
  const BatchServerImportResult({required this.draft, this.error});

  final BatchServerDraft draft;
  final String? error;
  bool get isSuccess => error == null;
}
