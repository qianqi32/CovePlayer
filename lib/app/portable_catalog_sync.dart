import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/storage/app_preferences.dart';
import '../features/badges/badge_catalog.dart';
import '../features/home/forward_widgets.dart';
import '../features/servers/server_icon_catalog.dart';
import '../features/scraped_library/scraped_library_models.dart';
import '../features/scraped_library/scraped_library_store.dart';

class PortableCatalogSync implements PortableCatalogs {
  PortableCatalogSync(this.preferences) {
    preferences.catalogs = this;
    for (final source in sources) {
      source.addListener(_changed);
    }
  }
  final AppPreferences preferences;
  final widgets = ForwardWidgets.instance;
  final badges = BadgeCatalog.shared;
  late final sources = <Listenable>[
    widgets,
    badges,
    ServerIconCatalog.revision,
    ScrapedLibraryStore.revision,
  ];
  @override
  Map<String, List<Object?>> snapshot = {};
  Timer? _timer;
  bool _applying = false;
  void dispose() {
    _timer?.cancel();
    for (final s in sources) {
      s.removeListener(_changed);
    }
    preferences.catalogs = null;
  }

  void _changed() {
    if (_applying) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), () async {
      try {
        await refresh();
      } on Object {
        debugPrint('无法刷新 WebDAV 订阅与媒体库快照，同步时将重新读取');
      }
    });
  }

  static bool _publicUrl(Object? value) {
    if (value is! String) return false;
    final u = Uri.tryParse(value);
    return u != null &&
        u.scheme == 'https' &&
        u.host.isNotEmpty &&
        u.userInfo.isEmpty &&
        !u.hasQuery &&
        !u.hasFragment &&
        !RegExp(
          r'(token|password|secret|api[_-]?key|[a-zA-Z0-9_-]{40,})',
          caseSensitive: false,
        ).hasMatch(u.path);
  }

  static Map<String, dynamic> publicGlobals(Map globals) => {
    for (final e in globals.entries)
      if (const {
            'language',
            'lang',
            'locale',
            'region',
            'country',
            'sort',
            'order',
            'limit',
            'pageSize',
            'year',
            'category',
            'type',
            'adult',
            'includeAdult',
            'timezone',
            'theme',
            'layout',
          }.contains(e.key) &&
          (e.value is bool ||
              e.value is num ||
              e.value is String &&
                  RegExp(r'^[\w .\u4e00-\u9fff-]{1,24}$').hasMatch(e.value)))
        e.key as String: e.value,
  };
  Future<void> _tail = Future.value();
  @override
  Future<void> refresh() {
    final task = _tail.then((_) => _read());
    _tail = task.catchError((Object _) {});
    return task;
  }

  Future<void> _read() async {
    await Future.wait([
      widgets.ready,
      badges.ready,
      preferences.wetrakr.load(),
    ]);
    final store = await ScrapedLibraryStore.open();
    final icons = ServerIconCatalog();
    try {
      final data = <String, List<Object?>>{
        'scrapedLibraries': [
          for (final config in await store.libraries())
            await _definition(store, config),
        ],
        'badgeSubscriptions': badges.packs.keys.where(_publicUrl).toList()
          ..sort(),
        'iconSubscriptions':
            (await icons.load())
                .map((p) => p.sourceUrl)
                .where(_publicUrl)
                .toList()
              ..sort(),
        'forwardSubscriptions': [
          for (final e in widgets.entries)
            if (e['builtin'] == true || _publicUrl(e['url']))
              {
                'id': e['meta']['id'],
                'enabled': e['enabled'] == true,
                'globals': publicGlobals(e['globals'] ?? {}),
                if (_publicUrl(e['url'])) 'url': e['url'],
                if (_publicUrl(e['subscription']))
                  'subscription': e['subscription'],
              },
        ],
      };
      if (preferences.catalogs == this &&
          jsonEncode(data) != jsonEncode(snapshot)) {
        snapshot = data;
        preferences.catalogsChanged();
      }
    } finally {
      icons.dispose();
    }
  }

  static const _fields = {
    'id',
    'name',
    'metadataLanguage',
    'sourceKind',
    'contentType',
    'recursive',
    'preferLocalNfo',
    'autoGroupVersions',
    'autoUpdateOnOpen',
    'rootName',
  };
  Future<Json> _definition(
    ScrapedLibraryStore store,
    ScrapedLibraryConfig config,
  ) async {
    return {
      for (final e in config.toJson().entries)
        if (_fields.contains(e.key)) e.key: e.value,
      if (config.sourceKind != ScrapedSourceKind.local)
        'connectionId': config.connectionId,

      'rules': [
        for (final rule in await store.rules(config.id))
          if (rule.portable(config) case final Json relative) relative,
      ],
    };
  }

  bool _relative(String path) =>
      !path.startsWith('/') &&
      !path.contains('\\') &&
      !path.contains(':') &&
      !path.split('/').contains('..');
  @override
  void validate(Json data) {
    for (final name in ['iconSubscriptions', 'badgeSubscriptions']) {
      if (data[name] != null && !(data[name] as List).every(_publicUrl)) {
        throw const FormatException('订阅地址无效');
      }
    }
    for (final entry in data['forwardSubscriptions'] ?? []) {
      if (entry is! Map ||
          !entry.keys.every(
            const {'id', 'enabled', 'globals', 'url', 'subscription'}.contains,
          ) ||
          entry['id'] is! String ||
          entry['enabled'] is! bool ||
          entry['globals'] is! Map ||
          publicGlobals(entry['globals']).length != entry['globals'].length ||
          (entry['id'].startsWith('cove.builtin.')
              ? entry.containsKey('url')
              : !_publicUrl(entry['url'])) ||
          entry.containsKey('subscription') &&
              !_publicUrl(entry['subscription'])) {
        throw const FormatException('组件订阅配置无效');
      }
    }
    for (final entry in data['scrapedLibraries'] ?? []) {
      try {
        if (!(entry as Map).keys.every(
              {..._fields, 'connectionId', 'rules'}.contains,
            ) ||
            entry['rules'] is! List) {
          throw const FormatException();
        }
        final config = _config(entry as Json, null);
        for (final r in entry['rules'] as List) {
          final rule = ScrapedFolderRule.fromJson(r);
          if ((r as Map).length != rule.toJson().length ||
              rule.libraryId != config.id ||
              !_relative(rule.folderPath)) {
            throw const FormatException();
          }
        }
      } on Object {
        throw const FormatException('媒体库定义或分集规则无效');
      }
    }
  }

  ScrapedLibraryConfig _config(Json entry, ScrapedLibraryConfig? local) =>
      ScrapedLibraryConfig.fromJson({
        'itemCount': 0,
        'unmatchedCount': 0,
        'conflictCount': 0,
        'rootPath': '',
        'sourceRoot': '',
        ...entry,
        ...?local?.toJson(),
        for (final key in _fields) key: entry[key],
      });
  @override
  Future<void> apply(Json data) async {
    validate(data);
    _applying = true;
    final icons = ServerIconCatalog();
    try {
      for (final url in data['iconSubscriptions'] ?? []) {
        await icons.add(url);
      }
      for (final url in data['badgeSubscriptions'] ?? []) {
        if (!badges.packs.containsKey(url)) {
          await badges.refresh(url);
          if (!badges.packs.containsKey(url)) {
            throw FormatException(badges.error ?? '徽章包导入失败');
          }
        }
      }
      for (final row in data['forwardSubscriptions'] ?? []) {
        await widgets.restoreSubscription(row);
      }
      if (data.containsKey('scrapedLibraries')) {
        final store = await ScrapedLibraryStore.open();
        await store.db.transaction(() async {
          for (final row in data['scrapedLibraries']) {
            final local = await store.library(row['id']);
            final config = _config(row, local);
            await store.restoreDefinition(config, [
              for (final r in row['rules'])
                ScrapedFolderRule.fromPortable(r, config),
            ]);
          }
        });
      }
    } finally {
      icons.dispose();
      _applying = false;
      await refresh();
    }
  }
}
