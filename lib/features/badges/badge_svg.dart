import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'package:xml/xml.dart';

import '../library/playback_media_source.dart';
import '../player/playback_inspector.dart';
import 'badge_catalog.dart';
import 'builtin_vector_badges.dart';

class BadgeSvgCache {
  // flutter_svg 只解析内联样式，CorelDRAW 导出的徽章用类声明透明背景与填色。
  static Uint8List inlineStyles(Uint8List bytes) {
    final source = utf8.decode(bytes);
    if (!source.contains('<style')) return bytes;
    final document = XmlDocument.parse(source);
    final classes = <String, String>{};
    final selector = RegExp(r'\.([\w-]+)\s*\{([^{}]+)\}');
    for (final style in document.findAllElements('style').toList()) {
      for (final match in selector.allMatches(style.innerText)) {
        classes[match[1]!] = match[2]!.trim();
      }
      style.remove();
    }
    for (final element in document.descendants.whereType<XmlElement>()) {
      final names = element.getAttribute('class');
      if (names == null) continue;
      final declarations = [
        for (final name in names.split(RegExp(r'\s+'))) classes[name],
        element.getAttribute('style'),
      ].whereType<String>();
      if (declarations.isNotEmpty) {
        element.setAttribute('style', declarations.join(';'));
      }
    }
    return utf8.encode(document.toXmlString());
  }

  static final _disk = CacheManager(
    Config(
      'coveBadgeSvg',
      stalePeriod: const Duration(days: 90),
      maxNrOfCacheObjects: 700,
    ),
  );
  static final _memory = <String, Uint8List>{};
  static final _loading = <String, Future<Uint8List>>{};
  static Uint8List? cached(String url) {
    final bytes = _memory.remove(url);
    if (bytes != null) _memory[url] = bytes;
    return bytes;
  }

  static Future<Uint8List> load(String url) => _loading.putIfAbsent(
    url,
    () => _read(url).whenComplete(() {
      _loading.remove(url);
    }),
  );
  static Future<Uint8List> _read(String url) async {
    final local = await _disk.getFileFromCache(url);
    final file = local?.file ?? await _disk.getSingleFile(url);
    late final Uint8List bytes;
    try {
      bytes = await compute(inlineStyles, await file.readAsBytes());
      await SvgBytesLoader(bytes).loadBytes(null);
    } on Object {
      await _disk.removeFile(url);
      rethrow;
    }
    if (_memory.length >= 160) _memory.remove(_memory.keys.first);
    return _memory[url] = bytes;
  }
}

class LightBadgeColors extends ColorMapper {
  const LightBadgeColors();

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    if (attributeName != 'fill' && attributeName != 'stroke') return color;
    final rgb = color.toARGB32() & 0xffffff;
    return switch (rgb) {
      0xffffff ||
      0xfefefe => const Color(0xff202128).withValues(alpha: color.a),
      0xc4cdd8 => const Color(0xff525e70).withValues(alpha: color.a),
      _ => color,
    };
  }
}

class MediaBadgeStrip extends StatelessWidget {
  const MediaBadgeStrip({
    super.key,
    required this.source,
    this.snapshot,
    this.height = 18,
    this.wrap = false,
    this.onDark = false,
    this.fadeTrailing = false,
    this.enabled = true,
    this.fallback = const SizedBox.shrink(),
  });
  final PlaybackMediaSource? source;
  final PlaybackInspectorSnapshot? snapshot;
  final Widget fallback;
  final double height;
  final bool wrap, enabled, onDark, fadeTrailing;
  @override
  Widget build(BuildContext context) {
    if (!enabled) return fallback;
    final catalog = BadgeCatalog.shared;
    catalog.ready;
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final rules = catalog.match(source, snapshot);
        if (rules.isEmpty) return fallback;
        final icons = [
          for (final rule in rules)
            _BadgeImage(
              key: ValueKey((rule.imageUrl, rule.name)),
              rule: rule,
              height: height,
              onDark: onDark || Theme.of(context).brightness == Brightness.dark,
            ),
        ];
        if (wrap) return Wrap(spacing: 6, runSpacing: 5, children: icons);
        final hud = onDark && snapshot != null;
        final fade = hud || fadeTrailing;
        const fadeWidth = 16.0;
        final row = Row(spacing: 6, children: icons);
        final strip = SizedBox(
          height: height,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // 末尾留出渐隐区，滑到底时最后一枚徽章可以完整显示。
            padding: fade ? const EdgeInsets.only(right: fadeWidth) : null,
            child: hud
                ? DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [
                        BoxShadow(color: Color(0x55000000), blurRadius: 7),
                      ],
                    ),
                    child: row,
                  )
                : row,
          ),
        );
        if (!fade) return strip;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) =>
              const LinearGradient(colors: [Colors.white, Colors.transparent])
                  .createShader(
                    Rect.fromLTWH(
                      bounds.right - fadeWidth,
                      0,
                      fadeWidth,
                      bounds.height,
                    ),
                  ),
          child: strip,
        );
      },
    );
  }
}

Color? _color(String? value) {
  if (value == null) return null;
  final hex = value.replaceFirst('#', '');
  final number = int.tryParse(hex, radix: 16);
  if (number == null || (hex.length != 6 && hex.length != 8)) return null;
  return Color(hex.length == 6 ? 0xff000000 | number : number);
}

class _BadgeImage extends StatelessWidget {
  const _BadgeImage({
    super.key,
    required this.rule,
    required this.height,
    required this.onDark,
  });
  final BadgeRule rule;
  final double height;
  final bool onDark;
  @override
  Widget build(BuildContext context) {
    if (rule.builtin) {
      return VectorSpecBadge(
        rule.name,
        BadgeCatalog.shared.style,
        height,
        onDark,
      );
    }
    final local = rule.localImage;
    if (local != null) {
      return rule.svg
          ? _svg(context, local)
          : Image.memory(
              local,
              height: height,
              cacheHeight: (height * 3).round(),
              errorBuilder: (_, _, _) => _text(context),
            );
    }
    final url = rule.imageUrl;
    if (url == null) return _text(context);
    final bytes = BadgeSvgCache.cached(url);
    if (bytes != null) return _svg(context, bytes);
    return FutureBuilder<Uint8List>(
      future: BadgeSvgCache.load(url),
      builder: (context, state) {
        if (state.hasError) return _text(context);
        if (!state.hasData) return SizedBox(height: height, width: height);
        return _svg(context, state.data!);
      },
    );
  }

  Widget _svg(BuildContext context, Uint8List bytes) => SvgPicture.memory(
    bytes,
    height: height,
    colorMapper: onDark ? null : const LightBadgeColors(),
    semanticsLabel: rule.name,
    errorBuilder: (context, error, stack) => _text(context),
  );
  Widget _text(BuildContext context) {
    final foreground = _color(rule.textColor);
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: _color(rule.tagColor),
        border: Border.all(
          color: _color(rule.borderColor) ?? Colors.transparent,
          width: .6,
        ),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Text(
        rule.name,
        style: TextStyle(
          fontSize: height * .66,
          fontWeight: FontWeight.w600,
          height: 1.28,
          color: foreground != null && foreground.a > 0
              ? foreground
              : onDark
              ? Colors.white
              : Theme.of(context).colorScheme.onSurface,
          shadows: onDark
              ? const [Shadow(color: Colors.black87, blurRadius: 5)]
              : null,
        ),
      ),
    );
  }
}
