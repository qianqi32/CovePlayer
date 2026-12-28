import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:path_provider/path_provider.dart';

import '../../core/domain/cupertino_home_configuration.dart';
import '../library/tmdb_api.dart';

import '../widgets/forward_widget_metadata.dart';
import '../widgets/forward_widget_protocol.dart';
import '../widgets/forward_widget_cache.dart';

part '../widgets/forward_widget_http.dart';
part '../widgets/forward_widget_subscriptions.dart';
part '../widgets/forward_widget_execution.dart';

typedef WidgetJson = Map<String, dynamic>;

class ForwardWidgets extends ChangeNotifier {
  ForwardWidgets({this.directory});
  final Directory? directory;
  static final instance = ForwardWidgets();
  static const limit = 2 * 1024 * 1024;
  static bool publicUrl(Object? value) {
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
  final _pending = <String, WidgetJson>{};
  List<String> _subscriptionOrder = [];
  final _entries = <String, WidgetJson>{};
  final _cache = ForwardResultCache();
  late ForwardSharedCache _shared;
  bool aggregate = true;
  int _nextLane = 0;
  Iterable<WidgetJson> get entries => _entries.values;
  Iterable<WidgetJson> get enabledEntries =>
      entries.where((entry) => entry['enabled'] == true);
  final _logs = <String, ListQueue<String>>{};
  List<String> logs(String id) =>
      _logs[id]?.toList().reversed.toList() ?? const [];
  void clearLogs(String id) => _logs.remove(id);

  Future<List<T>> _record<T>(
    String id,
    String function,
    Map<String, dynamic> params,
    Future<List<T>> Function() run,
  ) async {
    final started = DateTime.now();
    final timer = Stopwatch()..start();
    var outcome = '';
    try {
      final rows = await run();
      outcome = '命中 ${rows.length} 条';
      return rows;
    } catch (error, stack) {
      final reason = error is FormatException && error.source == null
          ? error.message
                .split('\n')
                .first
                .replaceAll(RegExp(r'https?://\S+'), '[地址]')
          : error.runtimeType.toString();
      outcome =
          '失败 · $reason\n${stack.toString().split('\n').take(2).join('\n')}';
      rethrow;
    } finally {
      // 只展示公开筛选参数，脚本自定义字段可能含令牌或用户数据。
      const visible = {
        'page',
        'count',
        'offset',
        'language',
        'mediaType',
        'type',
        'sort',
        'year',
        'region',
      };
      final summary = params.entries
          .where((p) => !p.key.startsWith('__'))
          .map((p) {
            final value =
                visible.contains(p.key) &&
                    RegExp(r'^[\w.-]{1,20}$').hasMatch('${p.value}')
                ? p.value
                : '•••';
            return redactWidgetLog('${p.key}=$value');
          })
          .take(16)
          .join(', ');
      if (_entries.containsKey(id)) {
        final log = _logs.putIfAbsent(id, ListQueue<String>.new);
        if (log.length >= 50) log.removeFirst();
        log.add(
          '${started.toString().substring(11, 19)}  ${redactWidgetLog(function)} · ${timer.elapsedMilliseconds} ms\n$summary\n${redactWidgetLog(outcome)}',
        );
      }
    }
  }

  Future<void>? _opening;
  Future<void> get ready => _opening ??= _open();
  final failedBuiltins = <String>{};
  String? runtimeError;
  final _builtinState = <String, WidgetJson>{};
  Future<void> setAggregation(bool enabled) => _serial(() async {
    final file = File('${_file.parent.path}/forward_aggregation');
    await file.writeAsString(enabled ? '1' : '0', flush: true);
    aggregate = enabled;
    notifyListeners();
  }, 'writes');
  Future<void> retry() async {
    if (failedBuiltins.isEmpty) {
      _opening = _open();
      await ready;
    } else {
      await Future.wait(failedBuiltins.toList().map(_openBuiltin));
    }
    notifyListeners();
  }

  late File _file;
  final _queues = <String, Future<void>>{};

  Future<void> _open() async {
    final root = directory ?? await getApplicationSupportDirectory();
    _shared = ForwardSharedCache(root);
    await _shared.read();
    final flag = File('${root.path}/forward_aggregation');
    aggregate = !await flag.exists() || await flag.readAsString() != '0';
    _file = File('${root.path}/forward_widgets.json');
    if (await _file.exists()) {
      final data = jsonDecode(await _file.readAsString()) as Map;
      final sync = data.remove(':sync') as Map?;
      _pending
        ..clear()
        ..addAll(Map<String, WidgetJson>.from(sync?['pending'] ?? {}));
      _subscriptionOrder = List<String>.from(sync?['order'] ?? []);
      final entries = Map<String, WidgetJson>.from(data);
      for (final pair in entries.entries) {
        if (pair.key.startsWith('cove.builtin.')) {
          _builtinState[pair.key] = pair.value;
        } else {
          final entry = pair.value;
          try {
            entry['meta'] = normalizeWidget(
              entry['meta'],
              script: entry['script'],
              url: entry['url'],
            )..['id'] = pair.key;
          } on FormatException {
            entry['enabled'] = false;
          }
          _entries[pair.key] = entry;
        }
      }
    }
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.windows) {
      return;
    }
    await Future.wait(['tmdb', 'douban', 'bangumi'].map(_openBuiltin));
  }

  Future<void> _openBuiltin(String name) async {
    try {
      final script = await rootBundle.loadString('assets/widgets/$name.js');
      final meta = normalizeWidget(
        (await _run({'script': script}, null, name))['data'],
        script: script,
      );
      final String id = meta['id'];
      if (id != 'cove.builtin.$name' || meta['modules'] is! List) {
        throw const FormatException('内置组件描述无效');
      }
      _entries[id] = {
        'builtin': true,
        'meta': meta,
        'script': script,
        'enabled': _builtinState[id]?['enabled'] ?? true,
        'storage': _builtinState[id]?['storage'] ?? {},
        'globals': _builtinState[id]?['globals'] ?? {},
      };
      failedBuiltins.remove(name);
      if (failedBuiltins.isEmpty) runtimeError = null;
    } catch (error) {
      if (error is FormatException && error.message.contains('WebView2')) {
        runtimeError = error.message;
      }
      failedBuiltins.add(name);
    }
  }

  Future<T> _serial<T>(
    Future<T> Function() action, [
    String lane = 'external',
  ]) async {
    final previous = _queues[lane];
    final done = Completer<void>();
    _queues[lane] = done.future;
    try {
      await previous;
      await ready;
      return await action();
    } finally {
      done.complete();
    }
  }

  Future<void> _save(
    String id,
    WidgetJson? entry, {
    bool changed = true,
  }) async {
    final next = {..._entries};
    if (entry == null) {
      next.remove(id);
    } else {
      next[id] = entry;
    }
    final pending = {..._pending};
    if (entry != null && entry['url'] == pending[id]?['url']) {
      pending.remove(id);
    }
    await _persist(next, pending, _subscriptionOrder, changed: changed);
    if (entry == null) clearLogs(id);
  }

  Future<void> _persist(
    Map<String, WidgetJson> next,
    Map<String, WidgetJson> pending,
    List<String> order, {
    bool changed = true,
  }) async {
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({
        if (pending.isNotEmpty || order.isNotEmpty)
          ':sync': {'pending': pending, 'order': order},
        for (final name in failedBuiltins)
          'cove.builtin.$name':
              _builtinState['cove.builtin.$name'] ?? {'enabled': true},
        for (final pair in next.entries)
          pair.key: pair.value['builtin'] == true
              ? {
                  for (final key in ['enabled', 'storage', 'globals'])
                    key: pair.value[key],
                }
              : pair.value,
      }),
      flush: true,
    );
    await temporary.rename(_file.path);
    _entries
      ..clear()
      ..addAll(next);
    _pending
      ..clear()
      ..addAll(pending);
    _subscriptionOrder = order;
    if (changed) {
      _cache.clear();
      notifyListeners();
    }
  }

  Future<void> change(String id, {bool? enabled}) => _serial(
    () => _save(
      id,
      enabled == null ? null : {..._entries[id]!, 'enabled': enabled},
    ),
    'writes',
  );

  Future<WidgetJson> _run(
    WidgetJson job, [
    TmdbClient? tmdb,
    String lane = 'external',
  ]) async {
    final channel = MethodChannel('cove/forward/$lane');
    channel.setMethodCallHandler((call) async {
      if (tmdb == null) {
        throw PlatformException(code: 'import', message: '导入阶段不能请求网络');
      }
      try {
        return jsonEncode(
          await widgetRequest(jsonDecode(call.arguments), tmdb),
        );
      } catch (error) {
        throw PlatformException(
          code: 'request',
          message: error is FormatException ? error.message : '组件网络请求失败',
        );
      }
    });
    try {
      final text = await channel.invokeMethod<String>(
        'run',
        jsonEncode({
          ...job,
          'language': WidgetsBinding.instance.platformDispatcher.locale
              .toLanguageTag(),
          'shared': _shared.data,
        }),
      );
      final result = jsonDecode(text!) as WidgetJson;
      final id = job['id'];
      if (id is String && result['logs'] is List && _entries.containsKey(id)) {
        final log = _logs.putIfAbsent(id, ListQueue<String>.new);
        for (final line in (result['logs'] as List).whereType<String>().take(
          50,
        )) {
          if (log.length >= 50) log.removeFirst();
          log.add(redactWidgetLog(line));
        }
      }
      if (result['error'] != null) {
        throw const FormatException('脚本执行失败，请检查脚本和模块参数');
      }
      return result;
    } on PlatformException catch (error) {
      throw FormatException(error.message ?? '组件执行失败');
    } finally {
      channel.setMethodCallHandler(null);
    }
  }

  Future<String> download(String url) async {
    final response = await widgetRequest({
      'url': url,
      'responseType': 'text',
    }, null);
    if (response['status'] != 200) {
      throw FormatException('下载失败，HTTP ${response['status']}');
    }
    return response['body'];
  }

  Future<String> install(String text, {String? url, String? updating}) async {
    if (utf8.encode(text).length > limit) {
      throw const FormatException('文件超过 2 MB');
    }
    if (text.trimLeft().startsWith('{') && updating == null) {
      final manifest = jsonDecode(text) as Map;
      final widgets = manifest['widgets'];
      if (widgets is! List || widgets.isEmpty || widgets.length > 64) {
        throw const FormatException('清单需要包含 1 到 64 个组件');
      }
      var count = 0;
      final failed = <String>[];
      for (final child in widgets) {
        try {
          final link = Uri.parse(url ?? '')
              .resolve(child['url'] as String)
              .toString();
          await _installScript(await download(link), link, url, null);
          count++;
        } catch (error) {
          failed.add(
            child is Map
                ? '${child['title'] ?? child['id'] ?? '未知组件'}'
                : '无效条目',
          );
        }
      }
      if (failed.isNotEmpty) {
        throw FormatException(
          '已导入 $count 个，${failed.length} 个失败（${failed.take(3).join('、')}）',
        );
      }
      return '已导入 $count 个组件';
    }
    return _installScript(text, url, null, updating);
  }

  Future<String> _installScript(
    String script,
    String? url,
    String? subscription,
    String? updating, [
    WidgetJson? confirmed,
  ]) => _serial(() async {
    if (confirmed != null && !identical(_pending[updating], confirmed)) {
      throw const FormatException('待安装订阅已变化，请重新确认');
    }
    final meta = normalizeWidget(
      (await _run({'script': script}))['data'],
      script: script,
      url: url,
    );
    final String id = meta['id'];
    if (id.startsWith('cove.builtin.')) throw const FormatException('不能覆盖内置组件');
    return _serial(() async {
      final old = _entries[id];
      if (updating != null && updating != id) {
        throw const FormatException('更新文件的组件 ID 不一致');
      }
      if (old != null && old['url'] != url) {
        throw const FormatException('同 ID 组件已从其他来源安装');
      }
      if (confirmed != null && !identical(_pending[id], confirmed)) {
        throw const FormatException('待安装订阅已变化，请重新确认');
      }
      final synced = _pending[id]?['url'] == url ? _pending[id] : null;
      final entry = <String, dynamic>{
        'meta': meta,
        'script': script,
        'url': url,
        'subscription': subscription ?? old?['subscription'],
        'enabled': old?['enabled'] ?? true,
        'globals': old?['globals'] ?? {},
        'storage': old?['storage'] ?? {},
      };
      await _save(
        id,
        synced == null ? entry : _withSubscription(entry, synced),
      );
      return '已${old == null ? '导入' : '更新'} ${meta['title']}';
    }, 'writes');
  });
}
