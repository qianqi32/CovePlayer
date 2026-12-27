part of '../home/forward_widgets.dart';

Future<WidgetJson> widgetRequest(WidgetJson options, TmdbClient? tmdb) async {
  final params = <String, String>{
    for (final pair in (options['params'] as Map? ?? {}).entries)
      if (pair.value != null) '${pair.key}': '${pair.value}',
  };
  final timeout = num.tryParse('${options['timeout']}') ?? 18;
  final duration = Duration(
    milliseconds: ((timeout < 1000 ? timeout * 1000 : timeout).round()).clamp(
      1,
      30000,
    ),
  );
  final requestHeaders = widgetHeaders(options['headers']);
  if (options['tmdb'] is String && tmdb != null) {
    final path = (options['tmdb'] as String).replaceFirst(
      RegExp(r'^/?(3/)?'),
      '',
    );
    final base = field(options, 'baseUrl');
    final key = field(options, 'apiKey');
    if (base.isEmpty && key.isEmpty) {
      return tmdb
          .widgetQuery(
            path,
            params,
            headers: requestHeaders,
            usePersistentCache: false,
          )
          .timeout(duration);
    }
    if (!RegExp(r'^[a-zA-Z0-9_/-]+$').hasMatch(path)) {
      throw const FormatException('无效 TMDB 路径');
    }
    final root = base.isEmpty
        ? 'https://api.themoviedb.org'
        : base.replaceFirst(RegExp(r'/$'), '');
    final response = await widgetRequest({
      'url': '$root/${root.endsWith('/3') ? '' : '3/'}$path',
      'headers': requestHeaders,
      'params': {...params, if (key.isNotEmpty) 'api_key': key},
      'timeout': options['timeout'],
    }, null);
    if (response['ok'] != true || response['data'] is! Map) {
      throw const FormatException('TMDB 请求失败');
    }
    return response['data'];
  }
  final method = '${options['method'] ?? 'GET'}'.toUpperCase();
  if (!{'GET', 'POST', 'PUT', 'PATCH', 'DELETE'}.contains(method)) {
    throw const FormatException('不支持的请求方式');
  }
  var uri = Uri.parse(options['url'] as String);
  final body = options['data'] ?? options['body'];
  final form =
      body == null &&
      params.isNotEmpty &&
      {'POST', 'PUT', 'PATCH'}.contains(method);
  if (!form && params.isNotEmpty) {
    uri = uri.replace(queryParameters: {...uri.queryParameters, ...params});
  }
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  client.connectionFactory = (target, proxy, port) async {
    final addresses = await InternetAddress.lookup(
      target.host,
      type: InternetAddressType.IPv4,
    );
    final address = addresses.first;
    final bytes = address.rawAddress;
    if (address.isLoopback ||
        [0, 10, 127].contains(bytes[0]) ||
        bytes[0] >= 224 ||
        bytes[0] == 169 && bytes[1] == 254 ||
        bytes[0] == 192 && bytes[1] == 168 ||
        bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31 ||
        bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127) {
      throw const FormatException('组件不能访问本机或内网');
    }
    return Socket.startConnect(address, target.port);
  };
  Future<WidgetJson> send() async {
    for (var redirects = 0; redirects <= 4; redirects++) {
      if (!{'https', 'http'}.contains(uri.scheme) ||
          uri.userInfo.isNotEmpty ||
          uri.host.isEmpty) {
        throw const FormatException('地址必须是 HTTP 或 HTTPS 链接');
      }
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      if (redirects == 0) {
        for (final pair in requestHeaders.entries) {
          request.headers.set(pair.key, pair.value);
        }
      }
      if (form) {
        request.headers.contentType = ContentType(
          'application',
          'x-www-form-urlencoded',
          charset: 'utf-8',
        );
        request.add(utf8.encode(Uri(queryParameters: params).query));
      }
      if (body != null && method != 'GET') {
        request.headers.contentType ??= ContentType.json;
        request.add(utf8.encode(body is String ? body : jsonEncode(body)));
      }
      final response = await request.close();
      if (response.isRedirect &&
          method == 'GET' &&
          options['followRedirects'] != false) {
        uri = uri.resolve(response.headers.value('location')!);
        continue;
      }
      final buffer = BytesBuilder(copy: false);
      await for (final bytes in response) {
        if (buffer.length + bytes.length > ForwardWidgets.limit) {
          throw const FormatException('响应超过 2 MB');
        }
        buffer.add(bytes);
      }
      final raw = buffer.takeBytes();
      final text = utf8.decode(raw, allowMalformed: true);
      Object? data = text;
      if (options['base64Data'] == true) {
        data = base64Encode(raw);
      } else if (options['decodable'] != false &&
          options['responseType'] != 'text') {
        try {
          data = jsonDecode(
            text,
            reviver: (_, v) =>
                v is int && v.abs() > 9007199254740991 ? v.toString() : v,
          );
        } on FormatException {
          data = text;
        }
      }
      final headers = <String, String>{};
      response.headers.forEach(
        (name, values) => headers[name.toLowerCase()] = values.join(', '),
      );
      return {
        'ok': response.statusCode >= 200 && response.statusCode < 300,
        'data': data,
        'body': text,
        'headers': headers,
        'status': response.statusCode,
        'statusCode': response.statusCode,
      };
    }
    throw const FormatException('重定向过多');
  }

  try {
    return await send().timeout(duration);
  } finally {
    client.close(force: true);
  }
}
