part of '../home/forward_widgets.dart';

extension ForwardSubscriptions on ForwardWidgets {
  Iterable<WidgetJson> get pendingSubscriptions => _pending.values;

  List<WidgetJson> get subscriptionSnapshot {
    final rows = <String, WidgetJson>{
      for (final e in entries)
        if (e['builtin'] == true || ForwardWidgets.publicUrl(e['url']))
          e['meta']['id']: {
            'id': e['meta']['id'],
            'enabled': e['enabled'] == true,
            'globals': ForwardWidgets.publicGlobals(e['globals'] ?? {}),
            if (ForwardWidgets.publicUrl(e['url'])) 'url': e['url'],
            if (ForwardWidgets.publicUrl(e['subscription']))
              'subscription': e['subscription'],
          },
      for (final pair in _pending.entries)
        pair.key: {...pair.value}..remove('lastError'),
    };
    return [
      for (final id in {..._subscriptionOrder, ...rows.keys})
        if (rows.containsKey(id)) rows[id]!,
    ];
  }

  WidgetJson _withSubscription(WidgetJson entry, WidgetJson row) {
    final globals = Map<String, dynamic>.from(entry['globals'] ?? {});
    for (final key in ForwardWidgets.publicGlobals(globals).keys) {
      globals.remove(key);
    }
    return {
      ...entry,
      'enabled': row['enabled'],
      'subscription': row['subscription'],
      'globals': {...globals, ...ForwardWidgets.publicGlobals(row['globals'])},
    };
  }

  Future<void> restoreSubscription(WidgetJson row) =>
      restoreSubscriptions([row], replace: false);

  Future<void> restoreSubscriptions(
    List<WidgetJson> rows, {
    bool replace = true,
  }) => _serial(() async {
    final pending = <String, WidgetJson>{if (!replace) ..._pending};
    final next = {..._entries};
    final ids = <String>{if (!replace) ..._subscriptionOrder};
    for (final row in rows) {
      final String id = row['id'];
      ids.add(id);
      final entry = next[id];
      if (entry != null && entry['url'] == row['url']) {
        next[id] = _withSubscription(entry, row);
        pending.remove(id);
      } else {
        pending[id] = {
          ...row,
          'globals': ForwardWidgets.publicGlobals(row['globals']),
          if (entry != null)
            'lastError': '本机已有不同来源的同名组件'
          else if (row['url'] == null)
            'lastError': '当前设备不支持此内置组件'
          else if (_pending[id]?['url'] == row['url'] &&
              _pending[id]?['lastError'] != null)
            'lastError': _pending[id]!['lastError'],
        };
      }
    }
    if (replace) {
      next.removeWhere(
        (id, e) =>
            !ids.contains(id) &&
            e['builtin'] != true &&
            ForwardWidgets.publicUrl(e['url']),
      );
    }
    await _persist(next, pending, ids.toList());
  }, 'writes');

  Future<void> ignoreSubscription(String id) => _serial(() async {
    await _persist(
      {..._entries},
      {..._pending}..remove(id),
      _subscriptionOrder.where((key) => key != id).toList(),
    );
  }, 'writes');

  Future<void> installPending(WidgetJson row) async {
    final String id = row['id'];
    if (!identical(_pending[id], row)) throw const FormatException('待安装订阅已变化');
    try {
      final url = row['url'];
      if (!ForwardWidgets.publicUrl(url)) {
        throw const FormatException('组件来源不可用');
      }
      if (_entries.containsKey(id)) throw const FormatException('请先处理本机同名组件');
      final script = await download(url);
      if (utf8.encode(script).length > ForwardWidgets.limit) {
        throw const FormatException('文件超过 2 MB');
      }
      await _installScript(script, url, null, id, row);
    } on Object catch (error) {
      final message = error is FormatException && error.source == null
          ? redactWidgetLog(error.message)
          : '下载或解析失败，请检查网络和组件格式';
      await _serial(() async {
        if (!identical(_pending[id], row)) return;
        await _persist(
          {..._entries},
          {
            ..._pending,
            id: {...row, 'lastError': message},
          },
          _subscriptionOrder,
        );
      }, 'writes');
      throw FormatException(message);
    }
  }
}
