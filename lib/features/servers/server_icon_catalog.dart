import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../core/network/cove_user_agent.dart';
import '../../core/network/cove_http_client.dart';
import '../../core/network/server_http_error_message.dart';
import '../../core/storage/cove_secure_storage.dart';
import 'server_icon_cache.dart';

abstract class ServerIconCatalogStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureServerIconCatalogStore implements ServerIconCatalogStore {
  SecureServerIconCatalogStore({FlutterSecureStorage? storage})
    : _storage = storage ?? coveSecureStorage;

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

typedef ServerIconImagePrefetcher = Future<void> Function(String url);

String _directUrl(Uri uri) {
  final parts = uri.pathSegments;
  if (uri.host == 'github.com' && parts.length >= 5 && parts[2] == 'raw') {
    return uri
        .replace(
          host: 'raw.githubusercontent.com',
          pathSegments: [parts[0], parts[1], ...parts.skip(3)],
        )
        .toString();
  }
  return uri.toString();
}

String _packUrl(Uri uri) {
  final url = _directUrl(uri);
  if (!url.startsWith('https://raw.githubusercontent.com/')) return url;
  final shortUrl = url.replaceFirst('/refs/heads/', '/');
  for (final pack in ServerIconCatalog.builtInPacks) {
    if (pack.url.replaceFirst('/refs/heads/', '/') == shortUrl) return pack.url;
  }
  return url;
}

class ServerIconEntry {
  const ServerIconEntry({required this.name, required this.url});

  final String name;
  final String url;

  Map<String, String> toJson() => {'name': name, 'url': url};

  static ServerIconEntry? fromJson(Object? value) {
    if (value is! Map || value['name'] is! String || value['url'] is! String) {
      return null;
    }
    final name = (value['name'] as String).trim();
    final url = (value['url'] as String).trim();
    final uri = Uri.tryParse(url);
    if (name.isEmpty || uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    if (uri.scheme != 'https') return null;
    return ServerIconEntry(name: name, url: _directUrl(uri));
  }
}

class ServerIconPack {
  const ServerIconPack({
    required this.sourceUrl,
    required this.name,
    required this.description,
    required this.icons,
  });

  final String sourceUrl;
  final String name;
  final String description;
  final List<ServerIconEntry> icons;

  Map<String, Object> toJson() => {
    'sourceUrl': sourceUrl,
    'name': name,
    'description': description,
    'icons': icons.map((icon) => icon.toJson()).toList(growable: false),
  };

  static ServerIconPack? fromStoredJson(Object? value) {
    if (value is! Map ||
        value['sourceUrl'] is! String ||
        value['name'] is! String ||
        value['icons'] is! List) {
      return null;
    }
    final sourceUrl = (value['sourceUrl'] as String).trim();
    final name = (value['name'] as String).trim();
    final icons = (value['icons'] as List)
        .map(ServerIconEntry.fromJson)
        .whereType<ServerIconEntry>()
        .toList(growable: false);
    if (sourceUrl.isEmpty || name.isEmpty || icons.isEmpty) return null;
    final uri = Uri.tryParse(sourceUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return ServerIconPack(
      sourceUrl: _packUrl(uri),
      name: name,
      description: value['description'] is String
          ? (value['description'] as String).trim()
          : '',
      icons: icons,
    );
  }

  static ServerIconPack parse(String sourceUrl, String body) {
    final normalizedBody = body.startsWith('\ufeff') ? body.substring(1) : body;
    final decoded = jsonDecode(normalizedBody);
    if (decoded is! Map) throw const FormatException('图标包格式无效');
    final name = decoded['name'];
    final description = decoded['description'];
    final rawIcons = decoded['icons'];
    if (name is! String || rawIcons is! List) {
      throw const FormatException('图标包缺少名称或图标列表');
    }
    final icons = rawIcons
        .map(ServerIconEntry.fromJson)
        .whereType<ServerIconEntry>()
        .toList(growable: false);
    if (name.trim().isEmpty || icons.isEmpty) {
      throw const FormatException('图标包没有可用图标');
    }
    return ServerIconPack(
      sourceUrl: sourceUrl,
      name: name.trim(),
      description: description is String ? description.trim() : '',
      icons: icons,
    );
  }
}

class ServerIconCatalog {
  ServerIconCatalog({
    http.Client? client,
    ServerIconCatalogStore? storage,
    ServerIconImagePrefetcher? prefetchIcon,
  }) : _client =
           client ??
           CoveNetworkSecurity.createClient(
             service: CoveNetworkService.iconCatalog,
           ),
       _storage = storage ?? SecureServerIconCatalogStore() {
    _prefetchIcon =
        prefetchIcon ?? ((url) => ServerIconCache.prefetch(url, _client));
  }

  static const _packsKey = 'server_icon_packs_v1';
  static const _prefetchIconLimit = 12;
  static const builtInPacks = [
    (
      name: '离歌 Emby 专用',
      url: 'https://raw.githubusercontent.com/lige47/QuanX-icon-rule/refs/heads/main/lige-emby-icon.json',
    ),
    (
      name: '白糖 Emby 图标库（圆形）',
      url: 'https://raw.githubusercontent.com/baiitang/Sakura/main/Fileball/Yuan/tubiao.json',
    ),
    (
      name: '白糖 Emby 图标库（透明）',
      url: 'https://raw.githubusercontent.com/baiitang/Sakura/main/Fileball/Toun/Fwicon/tubiao.json',
    ),
    (
      name: 'Gini 图标库（全集）',
      url: 'https://raw.githubusercontent.com/ginibond/ginibond/main/Icons/collection/tubiao.json',
    ),
    (
      name: 'Gini 图标库（透明）',
      url: 'https://raw.githubusercontent.com/ginibond/ginibond/main/Icons/Forward/tubiao.json',
    ),
    (
      name: '恩秀 Emby 图标库',
      url: 'https://raw.githubusercontent.com/sooyaaabo/IconLibrary/main/Emby-Icon.json',
    ),
    (
      name: '青梅 Emby 图标库',
      url: 'https://raw.githubusercontent.com/ftufkc/emby-icon/main/emby-icon.json',
    ),
    (
      name: 'Emby Icons',
      url: 'https://raw.githubusercontent.com/black2c7/Emby-icons/refs/heads/main/TheRaw.json',
    ),
    (
      name: 'HD-Icons',
      url: 'https://raw.githubusercontent.com/xushier/HD-Icons/refs/heads/main/icons.json',
    ),
  ];
  final http.Client _client;
  final ServerIconCatalogStore _storage;
  late final ServerIconImagePrefetcher _prefetchIcon;

  Future<List<ServerIconPack>> load({bool ensureBuiltIn = true}) async {
    final packs = await _packs();
    if (!ensureBuiltIn) return packs;
    final cached = {for (final pack in packs) pack.sourceUrl: pack};
    return [
      for (final entry in builtInPacks)
        ServerIconPack(
          sourceUrl: entry.url,
          name: entry.name,
          description: cached[entry.url]?.description ?? entry.url,
          icons: cached[entry.url]?.icons ?? const [],
        ),
      ...packs.where((pack) => !isBuiltIn(pack)),
    ];
  }

  static bool isBuiltIn(ServerIconPack pack) =>
      builtInPacks.any((entry) => entry.url == pack.sourceUrl);
  final _requests = <String, Future<ServerIconPack>>{};
  static Future<void> _writes = Future.value();
  Future<void> _update(
    List<ServerIconPack> Function(List<ServerIconPack>) change,
  ) {
    final write = _writes.then(
      (_) async => _writePacks(change(await _packs())),
    );
    _writes = write.catchError((Object _) {});
    return write;
  }

  Future<ServerIconPack> add(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    final existing = (await _packs())
        .where((item) => item.sourceUrl == source)
        .firstOrNull;
    return existing ?? await refresh(source);
  }

  Future<ServerIconPack> refresh(String sourceUrl) {
    final source = _validatedSource(sourceUrl);
    return _requests.putIfAbsent(
      source,
      () => _refresh(source).whenComplete(() {
        _requests.remove(source);
      }),
    );
  }

  Future<ServerIconPack> _refresh(String source) async {
    final pack = await fetch(source);
    await _update(
      (items) => [
        for (final item in items)
          if (item.sourceUrl == source) pack else item,
        if (!items.any((item) => item.sourceUrl == source)) pack,
      ],
    );
    if (!isBuiltIn(pack)) unawaited(_prefetchPacks([pack]));
    return pack;
  }

  Future<void> remove(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    if (builtInPacks.any((entry) => entry.url == source)) return;
    await _requests[source];
    await _update(
      (items) => items.where((item) => item.sourceUrl != source).toList(),
    );
  }

  Future<ServerIconPack> fetch(String sourceUrl) async {
    final source = _validatedSource(sourceUrl);
    late http.Response response;
    const delays = [600, 1500];
    for (var attempt = 0; ; attempt++) {
      try {
        response = await _client
            .get(Uri.parse(source), headers: withCovePlayerUserAgent())
            .timeout(const Duration(seconds: 35));
        if (attempt == delays.length ||
            !{429, 503}.contains(response.statusCode)) {
          break;
        }
      } on http.ClientException catch (error) {
        if (attempt == delays.length ||
            !RegExp(
              'timed? ?out|timeout',
              caseSensitive: false,
            ).hasMatch(error.message)) {
          rethrow;
        }
      } on TimeoutException {
        if (attempt == delays.length) {
          throw const FormatException('图标包请求超时，请稍后重试');
        }
      }
      await Future<void>.delayed(Duration(milliseconds: delays[attempt]));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException(
        '图标包请求失败：${serverHttpErrorMessage(response.statusCode)}',
      );
    }
    final contentType = response.headers['content-type']?.toLowerCase() ?? '';
    if (contentType.contains('text/html')) {
      throw const FormatException('图标包地址返回了网页，请使用 JSON 原始文件地址');
    }
    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    return compute(_parse, (source, body));
  }

  static ServerIconPack _parse((String, String) input) =>
      ServerIconPack.parse(input.$1, input.$2);
  Future<List<ServerIconPack>> _packs() async {
    final raw = await _storage.read(_packsKey);
    if (raw == null) return const [];
    return compute(_decode, raw);
  }

  static List<ServerIconPack> _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map(ServerIconPack.fromStoredJson)
          .whereType<ServerIconPack>()
          .fold(<String, ServerIconPack>{}, (packs, pack) {
            packs[pack.sourceUrl] = pack;
            return packs;
          })
          .values
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  static String _encode(List<ServerIconPack> packs) => jsonEncode(packs);
  Future<void> _writePacks(List<ServerIconPack> packs) async =>
      _storage.write(_packsKey, await compute(_encode, packs));

  Future<void> _prefetchPacks(List<ServerIconPack> packs) async {
    for (final pack in packs) {
      final prefetchCount = pack.icons.length.clamp(0, _prefetchIconLimit);
      for (var index = 0; index < prefetchCount; index += 8) {
        final end = (index + 8).clamp(0, prefetchCount).toInt();
        await Future.wait(
          pack.icons
              .sublist(index, end)
              .map((icon) => _prefetchIcon(icon.url).catchError((_) {})),
        );
      }
    }
  }

  String _validatedSource(String value) {
    final uri = Uri.tryParse(_normalizeSourceInput(value));
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('请输入有效的 HTTPS 图标包地址');
    }
    return _packUrl(uri);
  }

  String _normalizeSourceInput(String value) {
    var normalized = value
        .replaceAll(RegExp(r'[\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '')
        .trim();
    final markdown = RegExp(r'^\[[^\]]*\]\((https://[^\s)]+)\)[，,。.]?$')
        .firstMatch(normalized);
    if (markdown != null) normalized = markdown.group(1)!;
    if (normalized.startsWith('<') && normalized.endsWith('>')) {
      normalized = normalized.substring(1, normalized.length - 1).trim();
    }
    normalized = normalized.replaceFirst(RegExp(r'[，,。.;；]+$'), '');
    return normalized;
  }

  void dispose() => _client.close();
}
