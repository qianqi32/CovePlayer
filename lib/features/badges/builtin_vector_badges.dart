import 'package:flutter/material.dart';

enum VectorBadgeStyle {
  community('仅徽章包'),
  borderless('无界字标'),
  mono('线性图徽'),
  spectrum('流光色阶');

  const VectorBadgeStyle(this.label);
  final String label;
}

final _specs = <String, RegExp>{
  for (final e in const {
    '4K': r'4k|2160p|uhd',
    '1080P': '1080p',
    '720P': '720p',
    'Dolby Vision': r'dolby[ .-]?vision|dv|dovi',
    'HDR10+': r'hdr10\+|hdr10plus',
    'HDR10': r'hdr10(?!\+)',
    'HLG': 'hlg',
    'SDR': 'sdr',
    '10bit': r'10[ -]?bit',
    '12bit': r'12[ -]?bit',
    'HEVC': r'hevc|h\.?265|x265',
    'AV1': 'av1',
    'H.264': r'h\.?264|avc|x264',
    'Atmos': 'atmos',
    'TrueHD': r'true[ -]?hd',
    'DTS:X': r'dts[ :.-]?x',
    'DTS-HD MA': r'dts[ .-]?hd[ .-]?ma',
    'DD+': r'dd\+|e-?ac-?3|ddp',
    'FLAC': 'flac',
    'Opus': 'opus',
    '7.1': r'7\.1',
    '5.1': r'5\.1',
    '2.0': r'2\.0',
    'ISO': 'iso',
    'REMUX': 'remux',
    'Blu-ray': r'blu[ -]?ray',
    'WEB-DL': r'web[ .-]?dl',
  }.entries)
    e.key: RegExp(
      '(?<![a-z0-9])(?:${e.value})(?![a-z0-9])',
      caseSensitive: false,
    ),
};

Iterable<String> vectorBadgeNames(String text) sync* {
  for (final e in _specs.entries) {
    if (e.value.hasMatch(text)) yield e.key;
  }
}

class VectorSpecBadge extends StatelessWidget {
  const VectorSpecBadge(
    this.label,
    this.style,
    this.height,
    this.dark, {
    super.key,
  });
  final String label;
  final VectorBadgeStyle style;
  final double height;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final color = dark ? Colors.white : const Color(0xff182237);
    final text = Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: height * .67,
        height: 1.12,
        fontWeight: FontWeight.w800,
        letterSpacing: height * .015,
      ),
    );
    if (style == VectorBadgeStyle.spectrum) {
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (rect) => LinearGradient(
          colors: dark
              ? const [Color(0xff91dfff), Color(0xfff8efff), Color(0xfffebdaf)]
              : const [Color(0xff005c93), Color(0xff55358b), Color(0xff993852)],
        ).createShader(rect),
        child: text,
      );
    }
    if (style != VectorBadgeStyle.mono) return text;
    final audio = RegExp(r'Atmos|TrueHD|DTS|DD|FLAC|Opus|^\d\.')
        .hasMatch(label);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size.square(height * .8),
          painter: _SpecMark(color, audio),
        ),
        const SizedBox(width: 3),
        text,
      ],
    );
  }
}

class _SpecMark extends CustomPainter {
  _SpecMark(this.color, this.audio);
  final Color color;
  final bool audio;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * .095;
    if (audio) {
      for (final bar in const [.15, .32, .44, .24, .12].indexed) {
        final x = w * (bar.$1 + .5) / 5;
        canvas.drawLine(
          Offset(x, w * (.5 - bar.$2)),
          Offset(x, w * (.5 + bar.$2)),
          pen,
        );
      }
    } else {
      canvas.drawRRect(
        RRect.fromLTRBR(
          w * .05,
          w * .15,
          w * .95,
          w * .85,
          Radius.circular(w * .15),
        ),
        pen,
      );
      canvas.drawLine(Offset(w * .28, w * .62), Offset(w * .72, w * .38), pen);
    }
  }

  @override
  bool shouldRepaint(_SpecMark old) => old.audio != audio || old.color != color;
}
