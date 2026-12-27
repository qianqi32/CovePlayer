import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef ForwardMap = Map<String, dynamic>;
String field(Map row, String keys, {String fallback = ''}) {
  for (final key in keys.split(' ')) {
    final value = row[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return fallback;
}

List<ForwardMap> objects(dynamic values) => values is List
    ? values.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList()
    : [];
List<ForwardMap> _parameters(dynamic values) => [
  for (final p in objects(values))
    if (field(p, 'name').isNotEmpty) _parameter(p),
];
ForwardMap _parameter(ForwardMap p) {
  final type = field(p, 'type');
  final label = field(p, 'label title name');
  final options = p['enumOptions'] ?? p['enumValues'];
  final choices = [
    if (options is List)
      for (final o in options)
        if (o is Map)
          {...o, 'title': field(o, 'title label name value')}
        else
          {'title': '$o', 'value': o},
  ];
  return {
    ...p,
    'title': label,
    'label': label,
    'type': type == 'enumeration' ? 'enum' : type,
    'enumOptions': choices,
    'defaultValue':
        p['defaultValue'] ?? p['value'] ?? choices.firstOrNull?['value'],
    if (type == 'page') 'startPage': '${p['startPage']}' == '0' ? 0 : 1,
  };
}

ForwardMap normalizeWidget(
  dynamic input, {
  required String script,
  String? url,
}) {
  if (input is! Map) throw const FormatException('组件元数据无效');
  if ({
    'music',
    'audiobook',
  }.contains(field(input, 'contentType').toLowerCase())) {
    throw const FormatException('暂不支持音乐或有声书组件');
  }
  final id = field(input, 'id');
  final title = field(input, 'title name');
  final modules = <ForwardMap>[];
  for (final m in objects(input['modules'])) {
    final fn = field(m, 'functionName');
    if (fn.isEmpty) throw const FormatException('组件模块缺少 functionName');
    final type = field(m, 'type').toLowerCase();
    final ms = num.tryParse(field(m, 'timeoutMs'));
    final timeout = num.tryParse(field(m, 'timeout')) ?? 30;
    final seconds =
        num.tryParse(field(m, 'timeoutSeconds')) ??
        (ms != null
            ? ms / 1000
            : timeout >= 1000
            ? timeout / 1000
            : timeout);
    modules.add({
      ...m,
      'functionName': fn,
      'id': field(m, 'id', fallback: fn),
      'title': field(m, 'title name', fallback: fn),
      'type': type.isEmpty || type == 'list' ? 'media_list' : type,
      'timeoutSeconds': seconds.ceil().clamp(1, 120),
      'retryCount': (int.tryParse(field(m, 'retryCount retry')) ?? 1).clamp(
        0,
        5,
      ),
      'params': _parameters(m['params']),
    });
  }
  if (title.isEmpty || modules.isEmpty) {
    throw const FormatException('未找到可用的组件名称或模块');
  }
  return {
    ...input,
    'id': id.isEmpty
        ? 'js.${sha256.convert(utf8.encode(url?.trim().isNotEmpty == true ? url! : script))}'
        : id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_'),
    'title': title,
    'icon': field(input, 'icon iconUrl iconurl iconURL'),
    'modules': modules,
    'globalParams': _parameters(input['globalParams']),
  };
}

bool visibleParameter(Map field, Map values) {
  dynamic rule = field['belongTo'];
  if (rule is List) rule = rule.firstOrNull;
  if (rule is! Map) return true;
  final expected = rule['value'];
  final value = values[rule['paramName']];
  return (expected is List ? expected : [expected]).any(
    (v) => '$v' == '$value',
  );
}

ForwardMap mergeWidgetParams(Map meta, Map module, Map runtime, Map saved) => {
  for (final p in [
    ...objects(meta['globalParams']),
    ...objects(module['params']),
  ])
    if (p['defaultValue'] != null) p['name']: p['defaultValue'],
  ...runtime,
  for (final e in saved.entries)
    if (e.value != null && '${e.value}'.trim().isNotEmpty) e.key: e.value,
};
