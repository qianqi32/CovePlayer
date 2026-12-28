import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/storage/app_preferences.dart';
import '../core/storage/canonical_json.dart';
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

  static Map<String, dynamic> publicGlobals(Map globals) =>
      ForwardWidgets.publicGlobals(globals);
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
        'badgeSubscriptions':
            badges.packs.keys.where(ForwardWidgets.publicUrl).toList()..sort(),
        'iconSubscriptions':
            (await icons.load())
                .map((p) => p.sourceUrl)
                .where(ForwardWidgets.publicUrl)
                .toList()
              ..sort(),
        'forwardSubscriptions': widgets.subscriptionSnapshot,
      };
      if (preferences.catalogs == this &&
          canonicalJson(data) != canonicalJson(snapshot)) {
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
      if (data[name] != null &&
          !(data[name] as List).every(ForwardWidgets.publicUrl)) {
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
              : !ForwardWidgets.publicUrl(entry['url'])) ||
          entry.containsKey('subscription') &&
              !ForwardWidgets.publicUrl(entry['subscription'])) {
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
        ...?local?.toJson(),
        ...entry,
        for (final key in _fields) key: entry[key],
      });
  @override
  Future<void> apply(Json data) async {
    validate(data);
    final captured = canonicalJson(preferences.toBackupJson());
    final icons = ServerIconCatalog();
    try {
      await badges.ready;
      final oldIcons = (await icons.load())
          .map((p) => p.sourceUrl)
          .where(ForwardWidgets.publicUrl)
          .toSet();
      final oldBadges = badges.packs.keys
          .where(ForwardWidgets.publicUrl)
          .toSet();
      final wantedIcons =
          (data['iconSubscriptions'] as List?)?.cast<String>().toSet() ??
          oldIcons;
      final wantedBadges =
          (data['badgeSubscriptions'] as List?)?.cast<String>().toSet() ??
          oldBadges;
      final addedIcons = <ServerIconPack>[];
      final addedBadges = <BadgePack>[];
      for (final url in wantedIcons.difference(oldIcons)) {
        try {
          addedIcons.add(await icons.fetch(url));
        } on Object {
          throw FormatException('图标包加载失败（${Uri.parse(url).host}），请重试');
        }
      }
      for (final url in wantedBadges.difference(oldBadges)) {
        try {
          addedBadges.add(await badges.fetch(url));
        } on Object {
          throw FormatException('徽章包加载失败（${Uri.parse(url).host}），请重试');
        }
      }
      // 拉取期间可能新增了订阅或修改了播放设置，不能用旧快照覆盖。
      await refresh();
      if (canonicalJson(preferences.toBackupJson()) != captured) {
        throw CatalogChangedDuringSync();
      }
      _applying = true;
      if (!setEquals(oldIcons, wantedIcons)) {
        await icons.applySubscriptions(
          oldIcons.difference(wantedIcons),
          addedIcons,
        );
      }
      if (!setEquals(oldBadges, wantedBadges)) {
        await badges.applySubscriptions(
          oldBadges.difference(wantedBadges),
          addedBadges,
        );
      }
      if (data['forwardSubscriptions'] case final List rows) {
        await widgets.restoreSubscriptions(rows.cast<WidgetJson>());
      }
      if (data['scrapedLibraries'] case final List rows) {
        await _applyLibraries(rows.cast<Json>());
      }
    } finally {
      icons.dispose();
      _applying = false;
      await refresh();
    }
  }

  Future<void> _applyLibraries(List<Json> rows) async {
    final store = await ScrapedLibraryStore.open();
    await store.db.transaction(() async {
      final ids = rows.map((row) => row['id']).toSet();
      for (final library in await store.libraries()) {
        if (!ids.contains(library.id)) await store.remove(library.id);
      }
      for (final row in rows) {
        final local = await store.library(row['id']);
        final config = _config(row, local);
        await store.restoreDefinition(config, [
          for (final r in row['rules'])
            ScrapedFolderRule.fromPortable(r, config),
        ]);
      }
    });
  }
}
