import 'server.dart';

class BatchServerDraft {
  const BatchServerDraft({
    required this.line,
    required this.url,
    required this.username,
    required this.password,
    required this.kind,
  });

  final int line;
  final String url;
  final String username;
  final String password;
  final ServerKind kind;
}

class BatchServerParseResult {
  const BatchServerParseResult({this.draft, this.error});

  final BatchServerDraft? draft;
  final String? error;
  bool get isValid => draft != null;
}

List<BatchServerParseResult> parseBatchServers(String value) {
  if (value.contains('服务器地址') || value.contains('服务器URL')) {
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
  final lines = value.split(RegExp(r'\r?\n'));
  String find(List<String> labels) {
    for (final line in lines) {
      for (final label in labels) {
        final index = line.indexOf(label);
        if (index >= 0) {
          final separator = line.indexOf(':', index) >= 0 ? ':' : '：';
          return line.substring(line.indexOf(separator, index) + 1).trim();
        }
      }
    }
    return '';
  }
  final url = find(['服务器地址', '服务器URL', '地址']);
  final username = find(['用户名', '账号', '用户']);
  final password = find(['用户密码', '密码']);
  final kindValue = find(['类型', '服务器类型']).toLowerCase();
  final kind = kindValue.contains('jelly') ? ServerKind.jellyfin : ServerKind.emby;
  if (url.isEmpty || username.isEmpty || password.isEmpty) {
    return [const BatchServerParseResult(error: '未找到完整的服务器地址、用户名和密码')];
  }
  return [BatchServerParseResult(draft: BatchServerDraft(line: 1, url: url, username: username, password: password, kind: kind))];
}

class BatchServerImportResult {
  const BatchServerImportResult({required this.draft, this.error});

  final BatchServerDraft draft;
  final String? error;
  bool get isSuccess => error == null;
}
