import 'dart:convert';

import '../../core/domain/danmaku_api_endpoint.dart';
import 'batch_server_import.dart';
import 'server.dart';

String? importIcon(String? value) {
  if (value == null || value.isEmpty) return null;
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !{'https', 'http'}.contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.authority.contains('@') ||
      uri.port < 1 ||
      uri.port > 65535 ||
      RegExp(r'[\s\\%]').hasMatch(uri.host) ||
      RegExp(r'[\x00-\x1f\\\x7f]').hasMatch(value)) {
    return null;
  }
  return uri.toString();
}

class ImportRoutes {
  ImportRoutes(String primary) : _primary = normalize(primary);
  static String normalize(String url) => url.replaceFirst(RegExp(r'/+$'), '');
  final String _primary;
  final _map = <String, ServerRoutePreference>{};
  List<ServerRoutePreference> get named => _map.values.toList();
  List<String> get urls => _map.keys.toList();

  void add(String address, [String name = '']) {
    final url = serverImportUrl(address);
    if (url == null) throw const FormatException('备用线路地址无效');
    final key = normalize(url);
    if (key == _primary || _map[key]?.name.isNotEmpty == true) return;
    if (name.length > 120 || RegExp(r'[\r\n]').hasMatch(name)) {
      throw const FormatException('线路名无效');
    }
    _map[key] = ServerRoutePreference(name: name.trim(), url: key);
    if (_map.length > 64) throw const FormatException('最多 64 条备用线路');
  }

  void line(String text) {
    if (text.trim().isEmpty) return;
    final split = text.indexOf(';');
    if (split < 0) return add(text);
    final first = text.substring(0, split).trim();
    final second = text.substring(split + 1).trim();
    if (serverImportUrl(first) != null) {
      add(first, second);
    } else {
      add(second, first);
    }
  }

  void parse(String value) {
    if (value.trimLeft().startsWith('[')) {
      for (final item in jsonDecode(value) as List) {
        if (item is String) {
          add(item);
        } else if (item is Map && (item['url'] ?? item['address']) is String) {
          add(
            item['url'] ?? item['address'],
            (item['name'] ?? item['title'] ?? '').toString(),
          );
        } else {
          throw const FormatException('线路格式无效');
        }
      }
    } else {
      value.split(RegExp(r'[,\r\n]')).forEach(line);
    }
  }
}

abstract final class ExternalServerImportLink {
  static bool matches(String raw) => RegExp(
    r'^coveplayer://(?:(?:import|import-server)/?|x-callback-url/import)(?:\?|$)',
    caseSensitive: false,
  ).hasMatch(raw);

  static BatchServerDraft parse(String raw) {
    if (raw.length > 32768 ||
        utf8.encode(raw).length > 32768 ||
        !matches(raw) ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(raw)) {
      throw const FormatException('导入链接无效');
    }
    final uri = Uri.parse(raw);
    if (uri.hasFragment || uri.userInfo.isNotEmpty || uri.hasPort) {
      throw const FormatException('导入链接无效');
    }
    final params = uri.queryParametersAll;
    String pick(String names, [String fallback = '']) {
      final values = [for (final key in names.split(' ')) ...?params[key]];
      if (values.length > 1) throw const FormatException('重复参数');
      return values.firstOrNull ?? fallback;
    }

    final type = pick('type serverType protocol', 'emby').toLowerCase();
    final kind = ServerKind.values.where((k) => k.name == type).firstOrNull;
    if (kind == null) throw const FormatException('服务器类型无效');
    final url = _address(
      pick('url href address serverUrl'),
      pick('host'),
      pick('scheme', 'https'),
      pick('port'),
      pick('path'),
    );
    final name = pick('name title displayName serverName').trim();
    final remark = pick('remark note').trim();
    final user = pick('username user').trim();
    final token = pick('token accessToken').trim();
    final password = pick('password pass pwd');
    final icon = pick('icon iconUrl');
    final danmu = pick('danmuUrl danmu');
    if (name.length > 120 ||
        remark.length > 240 ||
        (user.isEmpty && (token.isEmpty || password.isNotEmpty)) ||
        (icon.isNotEmpty && importIcon(icon) == null) ||
        (danmu.isNotEmpty &&
            DanmuApiEndpoint.tryParse(name: '', baseUrl: danmu) == null)) {
      throw const FormatException('请检查名称、账号、图标或弹幕接口');
    }
    final routes = ImportRoutes(url);
    for (final key in params.keys) {
      if (_routeParams.contains(key)) {
        for (final value in params[key]!) {
          routes.parse(value);
        }
      } else if (key == 'address1' || key == 'line1') {
        final prefix = key.substring(0, key.length - 1);
        for (var i = 1; params.containsKey('$prefix$i'); i++) {
          routes.add(
            pick('$prefix$i'),
            pick('$prefix${i}name $prefix${i}title'),
          );
        }
      }
    }
    return BatchServerDraft(
      line: 1,
      url: url,
      kind: kind,
      username: user,
      password: password,
      displayName: name,
      remark: remark,
      accessToken: token,
      userId: pick('userId').trim(),
      iconUrl: importIcon(icon),
      danmuUrl: danmu,
      routes: routes.urls,
      namedRoutes: routes.named,
    );
  }

  static const _routeParams = {
    'routes',
    'backupHref',
    'lines',
    'route',
    'backup',
  };

  static String _address(
    String url,
    String host,
    String scheme,
    String port,
    String path,
  ) {
    if (url.isEmpty) {
      if (host.isEmpty ||
          RegExp(r'[/\\@?#\s]').hasMatch(host) ||
          !{'http', 'https'}.contains(scheme.toLowerCase()) ||
          (port.isNotEmpty && !RegExp(r'^\d{1,5}$').hasMatch(port)) ||
          RegExp(r'[?#\\]').hasMatch(path)) {
        throw const FormatException('主线路无效');
      }
      final n = int.tryParse(port);
      if (n != null && (n < 1 || n > 65535)) {
        throw const FormatException('端口无效');
      }
      url = Uri(scheme: scheme, host: host, port: n, path: path).toString();
    }
    return serverImportUrl(url) ?? (throw const FormatException('主线路无效'));
  }
}
