part of '../home/forward_widgets.dart';

extension ForwardExecution on ForwardWidgets {
  Iterable<({String id, String title, WidgetJson module})> modules(
    String type,
  ) sync* {
    for (final entry in enabledEntries) {
      final meta = entry['meta'];
      for (final module in objects(meta['modules'])) {
        if (module['type'] == type) {
          yield (
            id: meta['id'] as String,
            title: meta['title'] as String,
            module: module,
          );
        }
      }
    }
  }

  Future<void> saveGlobals(String id, WidgetJson globals) => _serial(
    () => _save(id, {..._entries[id]!, 'globals': globals}),
    'writes',
  );
  Future<List<WidgetJson>> categories(
    String id,
    String function,
    TmdbClient tmdb,
  ) async {
    final raw = await execute(id, function, {}, tmdb);
    return objects(raw).where((row) => row['params'] is Map).toList();
  }

  Future<List<TmdbDiscoveryItem>> load(
    CupertinoHomeDataSourceConfiguration source,
    TmdbClient tmdb, {
    required bool force,
  }) async {
    await ready;
    final id = source.widgetId!;
    final fn = source.functionName!;
    final meta = _entries[id]?['meta'];
    if (meta == null) throw const FormatException('组件已停用或尚未导入');
    final candidates = objects(meta['modules'])
        .where((m) => m['functionName'] == fn);
    final module = candidates.firstWhere(
      (m) => candidates.length == 1 || m['title'] == source.filterName,
      orElse: () => throw const FormatException('组件已更新，请重新选择模块'),
    );
    final params = <String, dynamic>{...source.parameters}
      ..remove('__covePaging');
    for (final field in objects(module['params'])) {
      final name = field['name'];
      switch (field['type']) {
        case 'page':
          params[name] = source.page - 1 + (field['startPage'] as int? ?? 1);
        case 'offset':
          params[name] = (source.page - 1) * source.itemCount;
        case 'count':
          params[name] = source.itemCount;
      }
    }
    final raw = await execute(
      id,
      fn,
      params,
      tmdb,
      force: force,
      module: module,
    );
    return discoveryRows(raw, id).take(source.itemCount).toList();
  }

  List<ForwardDiscovery> discoveryRows(dynamic raw, String id) {
    final rows = raw is Map
        ? raw['items'] ?? raw['results'] ?? raw['data']
        : raw;
    if (rows is! List) throw const FormatException('此模块未返回影片列表');
    final items = objects(rows)
        .map((row) => ForwardMediaItem(row, widgetId: id))
        .where((m) => m.title.isNotEmpty)
        .map(ForwardDiscovery.new)
        .toList();
    if (rows.isNotEmpty && items.isEmpty) {
      throw const FormatException('组件结果缺少影片标题');
    }
    return items;
  }

  Future<dynamic> execute(
    String id,
    String function,
    WidgetJson runtime,
    TmdbClient tmdb, {
    bool force = false,
    WidgetJson? module,
  }) async {
    await ready;
    final entry = _entries[id];
    if (entry == null || entry['enabled'] != true) {
      throw const FormatException('组件已停用或尚未导入');
    }
    final meta = entry['meta'];
    final spec =
        module ??
        objects(meta['modules'])
            .where((m) => m['functionName'] == function)
            .firstOrNull;
    if (spec == null && function != 'loadDetail') {
      throw const FormatException('组件未声明该模块');
    }
    final params = mergeWidgetParams(
      meta,
      spec ?? {},
      runtime,
      entry['globals'] ?? {},
    );
    if (spec?['type'] == 'stream' && !runtime.containsKey('link')) {
      params.remove('link');
    }
    final key = jsonEncode([id, function, spec?['id'], params]);
    final lane = entry['builtin'] == true
        ? id.split('.').last
        : spec?['type'] == 'stream'
        ? 'stream${_nextLane++ % 3}'
        : 'external';
    return _serial(
      () => _serial(() async {
        final active = _entries[id];
        if (active == null ||
            active['enabled'] != true ||
            active['script'] != entry['script']) {
          throw const FormatException('组件已更改');
        }
        return _cache.execute(
          key,
          force: force,
          retries: spec?['retryCount'] ?? 1,
          seconds: int.tryParse('${spec?['cacheDuration']}') ?? 300,
          run: () async {
            dynamic data;
            await _record<dynamic>(id, function, params, () async {
              final result = await _run(
                {
                  'id': id,
                  'script': active['script'],
                  'storage': active['storage'],
                  'fn': function,
                  'params': params,
                  'timeoutSeconds': spec?['timeoutSeconds'] ?? 30,
                },
                tmdb,
                lane,
              );
              if (_entries[id] != active) {
                throw const FormatException('组件已更改，请刷新');
              }
              final storage = result['storage'];
              final changes = result['changes'];
              final dirty =
                  storage is Map &&
                  jsonEncode(storage) != jsonEncode(active['storage']);
              if (dirty && utf8.encode(jsonEncode(storage)).length > 262144) {
                throw const FormatException('组件存储超过 256 KB');
              }
              data = result['data'];
              final rows = data is Map
                  ? data['items'] ?? data['results'] ?? data['data']
                  : data;
              if (function == 'loadDetail'
                  ? data is! Map && data is! List
                  : rows is! List) {
                throw const FormatException('组件结果格式错误');
              }
              if (dirty || changes is List && changes.isNotEmpty) {
                await _serial(() async {
                  if (_entries[id] != active) {
                    throw const FormatException('组件已更改，请刷新');
                  }
                  if (changes is List) await _shared.apply(changes);
                  if (dirty) {
                    await _save(id, {
                      ...active,
                      'storage': storage,
                    }, changed: false);
                  }
                }, 'writes');
              }
              return rows is List ? rows : [data];
            });
            return data;
          },
        );
      }, lane),
      'widget:$id',
    );
  }
}
