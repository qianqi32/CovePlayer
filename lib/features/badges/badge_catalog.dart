import 'dart:collection';

import 'builtin_vector_badges.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/network/cove_http_client.dart';
import '../../core/storage/playback_records.dart';
import '../../core/diagnostics/runtime_diagnostic_log.dart';
import '../library/playback_media_source.dart';
import '../player/playback_inspector.dart';

class BadgeGroup {
  BadgeGroup(this.id, Map data)
    : name = data['name']?.toString() ?? id,
      color = data['color']?.toString(),
      borderColor = data['borderColor']?.toString(),
      isExpanded = data['isExpanded'] != false;
  final String id, name;
  final String? color, borderColor;
  final bool isExpanded;
  final rules = <BadgeRule>[];
  bool get optional =>
      id.startsWith('jp-') || id == 'cn-brand' || id == 'us-brand';
}

class BadgeRule {
  BadgeRule(Map data, BadgeGroup group, Uri base)
    : id = data['id']?.toString() ?? '',
      name = data['name'].toString().trim(),
      pattern = data['pattern'].toString(),
      groupId = group.id,
      tagColor = data['tagColor']?.toString() ?? group.color,
      borderColor = data['borderColor']?.toString() ?? group.borderColor,
      textColor = data['textColor']?.toString(),
      tagStyle = data['tagStyle']?.toString(),
      type = data['type']?.toString(),
      enabled = data['isEnabled'] != false {
    final image = (data['imageURL'] ?? data['imageUrl'])?.toString().trim();
    if (image != null && image.isNotEmpty) {
      final uri = base.resolve(image);
      if ({'https', 'http'}.contains(uri.scheme)) imageUrl = uri.toString();
    }
    var flags = '';
    var body = pattern;
    while (true) {
      final prefix = _prefix.firstMatch(body);
      if (prefix == null) break;
      flags += prefix[1]!;
      body = body.substring(prefix.end);
    }
    expression = RegExp(
      body,
      caseSensitive: !flags.contains('i'),
      multiLine: flags.contains('m'),
      dotAll: flags.contains('s'),
    );
  }
  static final _prefix = RegExp(r'^\(\?([ims]+)\)');
  final String id, name, pattern, groupId;
  final String? tagColor, borderColor, textColor, tagStyle, type;
  final bool enabled;
  String? imageUrl;
  Uint8List? localImage;
  bool svg = false;
  bool builtin = false;
  late final RegExp expression;
}

class BadgePack {
  BadgePack(this.url, this.originalName, this.raw);
  final String url, originalName, raw;
  String? customName;
  String get name => customName ?? originalName;
  final groups = <String, BadgeGroup>{};
  final disabled = <String>{};
  final invalid = <String>[];
  bool enabled = true;
  int get count => groups.values.fold(0, (n, g) => n + g.rules.length);
  Map<String, Object> get stored => {
    'raw': raw,
    'customName': ?customName,
    'enabled': enabled,
    'disabled': disabled.toList(),
  };
  static BadgePack parse((String, String) input) {
    final (url, raw) = input;
    final base = Uri.parse(url);
    final data = jsonDecode(raw.replaceFirst(RegExp(r'^\uFEFF'), ''));
    final root = data is Map ? data : {'groups': data};
    final pack = BadgePack(
      url,
      root['name']?.toString() ??
          (base.pathSegments.lastOrNull?.isNotEmpty == true
              ? base.pathSegments.last
              : base.host),
      raw,
    );
    void add(Object? items, [String? parent]) {
      if (items is! List) return;
      for (final row in items.whereType<Map>()) {
        if (row['name'] is! String ||
            row['pattern'] is! String ||
            row['pattern'].trim().isEmpty) {
          continue;
        }
        final id = parent ?? row['groupId']?.toString() ?? 'default';
        final group = pack.groups.putIfAbsent(id, () => BadgeGroup(id, {}));
        try {
          final rule = BadgeRule(row, group, base);
          if (base.scheme == 'local') {
            final path = row['imageURL'] ?? row['imageUrl'];
            final icons = root['_localIcons'];
            if (icons is Map && icons[path] is String) {
              rule.localImage = base64Decode(icons[path]);
              rule.svg = path.toString().toLowerCase().endsWith('.svg');
            }
          }
          group.rules.add(rule);
        } on FormatException {
          pack.invalid.add(row['id']?.toString() ?? id);
        }
      }
    }

    final groups = root['groups'];
    if (groups is List) {
      for (final row in groups.whereType<Map>()) {
        final id = (row['id'] ?? row['groupId'] ?? row['name']).toString();
        pack.groups[id] = BadgeGroup(id, row);
        add(row['filters'] ?? row['rules'] ?? row['items'], id);
      }
    } else if (groups is Map) {
      for (final entry in groups.entries) {
        final id = entry.key.toString();
        final group = entry.value;
        pack.groups[id] = BadgeGroup(id, group is Map ? group : {});
        add(group is Map ? group['filters'] : group, id);
      }
    }
    add(root['filters']);
    if (pack.count == 0 && pack.invalid.isEmpty) {
      throw const FormatException('订阅中没有徽章规则');
    }
    pack.disabled.addAll(
      pack.groups.values.where((g) => g.optional).map((g) => g.id),
    );
    return pack;
  }
}

class BadgeCatalog extends ChangeNotifier {
  static final shared = BadgeCatalog();
  final _store = PlaybackRecords('media_badges_v1');
  final packs = <String, BadgePack>{};
  final _cache = <(String, String, int), List<BadgeRule>>{};
  PlaybackMediaSource? _lastSource;
  Object? _lastRuntime;
  String? _lastText;
  int _version = 0;
  VectorBadgeStyle style = VectorBadgeStyle.community;
  bool enabled = false, busy = false;
  String? error;
  late final Future<void> ready = _load();
  Future<BadgePack> _parse(String url, String raw) async {
    final pack = await compute(BadgePack.parse, (url, raw));
    if (pack.invalid.isNotEmpty) {
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.warning,
        category: RuntimeDiagnosticCategory.library,
        event: 'badge_invalid_pattern',
        fields: {
          'count': pack.invalid.length,
          'rules': pack.invalid.take(8).join(','),
        },
      );
    }
    if (pack.count == 0) throw const FormatException('没有有效徽章规则');
    return pack;
  }

  Future<void> _load() async {
    busy = true;
    try {
      final values = await _store.read();
      enabled = values['enabled'] == true;
      style =
          VectorBadgeStyle.values
              .where((s) => s.name == values['style'])
              .firstOrNull ??
          VectorBadgeStyle.community;
      for (final entry in (values['packs'] as Map? ?? {}).entries) {
        final value = entry.value;
        final pack = await _parse(entry.key, value['raw']);
        pack.customName = value['customName'] as String?;
        pack.enabled = value['enabled'] != false;
        pack.disabled
          ..clear()
          ..addAll((value['disabled'] as List).cast<String>());
        packs[pack.url] = pack;
      }
    } on Object {
      error = '无法读取本地徽章包';
    }
    busy = false;
    _changed();
  }

  void _changed() {
    _cache.clear();
    _version++;
    notifyListeners();
  }

  Future<void> update(void Function() change) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    final previous = {...packs};
    final settings = {for (final p in packs.values) p: p.stored};
    final previousStyle = style;
    final active = enabled;
    try {
      change();
      await _save();
    } on Object {
      style = previousStyle;
      enabled = active;
      packs
        ..clear()
        ..addAll(previous);
      for (final p in packs.values) {
        p.customName = settings[p]!['customName'] as String?;
        p.enabled = settings[p]!['enabled'] == true;
        p.disabled
          ..clear()
          ..addAll(settings[p]!['disabled'] as List<String>);
      }
      error = '徽章设置保存失败';
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> _save() => _store.save({
    'style': style.name,
    'enabled': enabled,
    'packs': {for (final p in packs.values) p.url: p.stored},
  });
  Future<BadgePack> fetch(String url) async {
    final client = CoveNetworkSecurity.createClient(
      service: CoveNetworkService.iconCatalog,
      allowInvalidCertificates: false,
    );
    try {
      final uri = Uri.parse(url);
      if (!{'http', 'https'}.contains(uri.scheme) || uri.host.isEmpty) {
        throw const FormatException('请输入有效的订阅地址');
      }
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        throw FormatException('订阅请求失败（${response.statusCode}）');
      }
      return await _parse(url, utf8.decode(response.bodyBytes));
    } finally {
      client.close();
    }
  }

  Future<void> applySubscriptions(
    Set<String> removed,
    List<BadgePack> added,
  ) async {
    if (busy) throw const FormatException('徽章包正在更新，请稍后重试');
    await update(() {
      packs.removeWhere((key, _) => removed.contains(key));
      for (final pack in added) {
        packs[pack.url] = pack;
      }
    });
    if (error != null) throw FormatException(error!);
  }

  Future<void> refresh(String url) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    final old = packs[url];
    try {
      final pack = await fetch(url);
      if (old != null) {
        pack.customName = old.customName;
        pack.enabled = old.enabled;
        pack.disabled
          ..removeAll(old.groups.keys)
          ..addAll(old.disabled);
      }
      packs[url] = pack;
      await _save();
    } on Object catch (e) {
      if (old == null) {
        packs.remove(url);
      } else {
        packs[url] = old;
      }
      error = e is FormatException && e.source == null
          ? e.message
          : '徽章包加载失败，请检查网络和订阅格式';
    } finally {
      busy = false;
      _changed();
    }
  }

  List<BadgeRule> match(
    PlaybackMediaSource? source,
    PlaybackInspectorSnapshot? snapshot,
  ) {
    if (!enabled || (packs.isEmpty && style == VectorBadgeStyle.community)) {
      return const [];
    }
    // HUD 每次刷新进度时复用轨道及画质指纹。
    final runtime = (
      snapshot?.videoWidth,
      snapshot?.videoHeight,
      snapshot?.videoBitDepth,
      snapshot?.videoFrameRate,
      snapshot?.videoBitrate,
      snapshot?.videoCodec,
      snapshot?.videoHdrFormat,
      snapshot?.videoColorTransfer,
      snapshot?.dvDetails,
      snapshot?.mpvDvProfile,
      snapshot?.audioCodec,
      snapshot?.audioChannels,
    );
    if (!identical(_lastSource, source) || runtime != _lastRuntime) {
      _lastSource = source;
      _lastRuntime = runtime;
      _lastText = _matchText(source, snapshot);
    }
    final text = _lastText!;
    final key = (source?.id ?? '', text, _version);
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    final names = <String>{}, exclusive = <String>{};
    final result = <BadgeRule>[];
    for (final pack in packs.values) {
      if (!pack.enabled) continue;
      for (final group in pack.groups.values) {
        if (pack.disabled.contains(group.id) || exclusive.contains(group.id)) {
          continue;
        }
        for (final rule in group.rules) {
          if (!rule.enabled ||
              names.contains(rule.name) ||
              !rule.expression.hasMatch(text)) {
            continue;
          }
          names.add(rule.name);
          result.add(rule);
          if (const {
            'resolution',
            'video-codec',
            'bit-depth',
            'dv-profile',
            'audio-channels',
          }.contains(group.id)) {
            exclusive.add(group.id);
            break;
          }
        }
      }
    }
    if (style != VectorBadgeStyle.community) {
      final group = BadgeGroup('builtin', {});
      for (final name in vectorBadgeNames(text)) {
        if (names.add(name)) {
          result.add(
            BadgeRule(
              {'name': name, 'pattern': RegExp.escape(name)},
              group,
              Uri(),
            )..builtin = true,
          );
        }
      }
    }
    if (_cache.length >= 256) _cache.remove(_cache.keys.first);
    return _cache[key] = result;
  }
}

String _matchText(
  PlaybackMediaSource? source,
  PlaybackInspectorSnapshot? runtime,
) {
  final width = runtime?.videoWidth ?? source?.width ?? 0,
      height = runtime?.videoHeight ?? source?.height ?? 0;
  final depth = runtime?.videoBitDepth ?? source?.videoBitDepth;
  final fps = runtime?.videoFrameRate ?? source?.videoFrameRate;
  final bits =
      source?.bitrate ?? runtime?.videoBitrate ?? source?.videoBitrate ?? 0;
  final codec = runtime?.videoCodec ?? source?.videoCodec;
  final range = [
    runtime?.videoHdrFormat,
    runtime?.videoColorTransfer,
    source?.videoRangeType,
    source?.videoRange,
    source?.videoColorTransfer,
  ].whereType<String>().join(' ');
  String channels(int? n) => switch (n) {
    2 => '2.0',
    6 => '5.1',
    8 => '7.1',
    null => '',
    _ => '${n}ch',
  };
  final values = <String?>[
    source?.fileName,
    source?.description,
    source?.label,
    source?.container,
    source?.videoDisplayTitle,
    source?.videoProfile,
    if (width >= 7600 || height >= 4320)
      '8K 4320p'
    else if (width >= 3800 || height >= 2160)
      '4K 2160p'
    else if (width >= 1900 || height >= 1080)
      '1080p'
    else if (width >= 1280 || height >= 720)
      '720p'
    else if (height > 0)
      '${height}p',
    range,
    runtime?.dvDetails,
    if (runtime?.mpvDvProfile != null)
      'Dolby Vision DV P${runtime!.mpvDvProfile}',
    if (RegExp(r'dovi|dolbyvision', caseSensitive: false).hasMatch(range))
      'Dolby Vision',
    if (source?.dolbyVisionDetails != null)
      'Dolby Vision DV ${source!.dolbyVisionDetails}',
    if (RegExp('arib-std-b67', caseSensitive: false).hasMatch(range)) 'HLG',
    if (RegExp('smpte2084', caseSensitive: false).hasMatch(range)) 'HDR',
    codec,
    if (codec != null &&
        RegExp(r'hevc|h\.?265', caseSensitive: false).hasMatch(codec))
      'HEVC H.265'
    else if (codec != null &&
        RegExp(r'avc|h\.?264', caseSensitive: false).hasMatch(codec))
      'AVC H.264',
    if (depth != null) '${depth}bit',
    if (fps != null && fps.isFinite && fps > 0) '${fps.round()}fps',
    if (bits > 0)
      '${(bits / 1000000).toStringAsFixed(2)} Mbps <=${(bits / 10000000).ceil() * 10} Mbps',
    runtime?.audioCodec,
    channels(runtime?.audioChannels),
  ];
  for (final audio in [true, false]) {
    for (final track
        in (audio ? source?.audioTracks : source?.subtitleTracks) ??
            const <PlaybackMediaStream>[]) {
      final lang =
          '${track.language ?? ''} ${track.displayLanguage ?? ''} ${track.label}';
      values.addAll([
        lang,
        track.codec,
        track.profile,
        track.channelLayout,
        channels(track.channels),
      ]);
      if (audio) {
        if (RegExp(
          'e-?ac-?3|ddp',
          caseSensitive: false,
        ).hasMatch(track.codec ?? '')) {
          values.add('DDP Dolby Digital+');
        }
        if (RegExp(
          r'\b(zh|zho|chi|cmn)\b|普通话|国语|中文',
          caseSensitive: false,
        ).hasMatch(lang)) {
          values.add('国配');
        }
      } else {
        values.add(track.isExternal ? '外挂' : '内封');
        if (RegExp(
          r'\b(zh|chi|zho|chs|cht)\b|中文|简体|繁体',
          caseSensitive: false,
        ).hasMatch(lang)) {
          values.add('中字');
        }
        if (RegExp('简体|简中|hans', caseSensitive: false).hasMatch(lang)) {
          values.add('chs');
        }
        if (RegExp('繁体|繁中|hant', caseSensitive: false).hasMatch(lang)) {
          values.add('cht');
        }
      }
    }
  }
  return values.whereType<String>().join(' ');
}
