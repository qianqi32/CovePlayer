import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/platform_interactions.dart';
import '../../ui/color.dart';

String colorHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';

Future<Color?> editThemeColor(
  BuildContext context,
  Color initial,
  CoveColorStyle style,
  bool oled,
) {
  final editor = _ColorEditor(initial, style, oled);
  if (isWindowsDesktop) {
    return showDialog<Color>(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(width: 420, child: editor),
      ),
    );
  }
  return showModalBottomSheet<Color>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(top: false, child: editor),
    ),
  );
}

class _ColorEditor extends StatefulWidget {
  const _ColorEditor(this.initial, this.style, this.oled);
  final Color initial;
  final CoveColorStyle style;
  final bool oled;
  @override
  State<_ColorEditor> createState() => _ColorEditorState();
}

class _ColorEditorState extends State<_ColorEditor> {
  late HSVColor hsv = HSVColor.fromColor(widget.initial);
  bool get blackSpectrum => hsv.value == 0 && tab == 1;
  Color get color => hsv.toColor();
  late final hex = TextEditingController(text: colorHex(color));
  late final channels = List.generate(
    3,
    (i) => TextEditingController(text: channel(i).toString()),
  );
  int tab = 0;
  bool invalidHex = false;
  bool get invalidRgb =>
      channels.any((c) => (int.tryParse(c.text) ?? 256) > 255);
  int channel(int i) => (color.toARGB32() >> (16 - i * 8)) & 255;

  @override
  void dispose() {
    hex.dispose();
    for (final field in channels) {
      field.dispose();
    }
    super.dispose();
  }

  void update(HSVColor value, {bool fromHex = false, bool fromRgb = false}) {
    setState(() {
      hsv = value;
      invalidHex = false;
      if (!fromHex) hex.text = colorHex(color);
      if (!fromRgb) {
        for (var i = 0; i < 3; i++) {
          channels[i].text = channel(i).toString();
        }
      }
    });
  }

  void readHex(String text) {
    final digits = text.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(digits)) {
      setState(() => invalidHex = true);
      return;
    }
    update(
      HSVColor.fromColor(Color(0xff000000 | int.parse(digits, radix: 16))),
      fromHex: true,
    );
  }

  void readRgb() {
    if (invalidRgb) {
      setState(() {});
      return;
    }
    final rgb = channels.map((field) => int.parse(field.text)).toList();
    update(
      HSVColor.fromColor(Color.fromARGB(255, rgb[0], rgb[1], rgb[2])),
      fromRgb: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final valid = !invalidHex && !invalidRgb;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: '取消',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Text(
                  '自定义主题色',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton.filled(
                tooltip: '确认',
                onPressed: valid ? () => Navigator.pop(context, color) : null,
                icon: const Icon(Icons.check),
              ),
            ],
          ),
          Row(
            spacing: 10,
            children: [
              for (final b in [Brightness.light, Brightness.dark])
                Expanded(child: preview(b)),
            ],
          ),
          TextField(
            controller: hex,
            onChanged: readHex,
            decoration: InputDecoration(
              prefixIcon: Center(
                widthFactor: 1,
                child: CircleAvatar(radius: 11, backgroundColor: color),
              ),
              labelText: 'HEX',
              hintText: '#RRGGBB',
              errorText: invalidHex ? '请输入六位色值，例如 #427BEF' : null,
              suffixIcon: IconButton(
                tooltip: '复制色值',
                onPressed: valid
                    ? () => Clipboard.setData(
                        ClipboardData(text: colorHex(color)),
                      )
                    : null,
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
            ),
          ),
          SegmentedButton<int>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('网格')),
              ButtonSegment(value: 1, label: Text('光谱')),
              ButtonSegment(value: 2, label: Text('滑块')),
            ],
            selected: {tab},
            onSelectionChanged: (s) {
              FocusScope.of(context).unfocus();
              update(hsv);
              setState(() => tab = s.first);
            },
          ),
          switch (tab) {
            0 => picker(false),
            1 => Column(
              children: [
                picker(true),
                Row(
                  children: [
                    const Icon(Icons.brightness_6_outlined),
                    Expanded(
                      child: Slider(
                        value: hsv.value,
                        onChanged: (v) => update(hsv.withValue(v)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            _ => rgbSliders(),
          },
        ],
      ),
    );
  }

  Widget preview(Brightness brightness) {
    final scheme = coveColorScheme(
      seedColor: color,
      brightness: brightness,
      style: widget.style,
      oled: widget.oled,
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              brightness == Brightness.light ? '浅色' : '深色',
              style: TextStyle(color: scheme.onSurface),
            ),
          ),
          CircleAvatar(
            radius: 17,
            backgroundColor: scheme.primary,
            child: Icon(Icons.play_arrow_rounded, color: scheme.onPrimary),
          ),
        ],
      ),
    );
  }

  Widget rgbSliders() => Column(
    spacing: 12,
    children: [
      for (var i = 0; i < 3; i++)
        Row(
          children: [
            Text('RGB'[i]),
            Expanded(
              child: Slider(
                min: 0,
                max: 255,
                divisions: 255,
                value: channel(i).toDouble(),
                activeColor: [Colors.red, Colors.green, Colors.blue][i],
                onChanged: (v) {
                  final shift = 16 - i * 8;
                  final argb =
                      (color.toARGB32() & ~(255 << shift)) |
                      (v.round() << shift);
                  update(HSVColor.fromColor(Color(argb)));
                },
              ),
            ),
            SizedBox(
              width: 68,
              child: TextField(
                controller: channels[i],
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                onChanged: (_) => readRgb(),
              ),
            ),
          ],
        ),
      if (invalidRgb)
        Text(
          '请输入 0 至 255 的整数',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );

  Widget picker(bool spectrum) => AspectRatio(
    aspectRatio: spectrum ? 1.6 : 1.2,
    child: LayoutBuilder(
      builder: (context, box) {
        void pick(Offset point) {
          final x = (point.dx / box.maxWidth).clamp(0.0, 1.0);
          final y = (point.dy / box.maxHeight).clamp(0.0, 1.0);
          update(
            spectrum
                ? HSVColor.fromAHSV(
                    1,
                    x * 359.99,
                    1 - y,
                    blackSpectrum ? 1 : hsv.value,
                  )
                : _Palette.grid(
                    (x * 12).floor().clamp(0, 11),
                    (y * 10).floor().clamp(0, 9),
                  ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (d) => pick(d.localPosition),
            onPanUpdate: (d) => pick(d.localPosition),
            child: CustomPaint(
              painter: _Palette(
                blackSpectrum ? hsv.withValue(1) : hsv,
                spectrum,
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _Palette extends CustomPainter {
  _Palette(this.hsv, this.spectrum);
  final HSVColor hsv;
  final bool spectrum;
  static HSVColor grid(int x, int y) => y == 0
      ? HSVColor.fromAHSV(1, 0, 0, 1 - x / 11)
      : HSVColor.fromAHSV(
          1,
          x * 30.0,
          (y / 5).clamp(0.0, 1.0),
          y <= 5 ? 1 : 1 - (y - 5) * .16,
        );
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint();
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.white;
    if (spectrum) {
      paint.shader = LinearGradient(
        colors: [
          for (int i = 0; i <= 6; i++)
            HSVColor.fromAHSV(1, i * 60.0, 1, hsv.value).toColor(),
        ],
      ).createShader(bounds);
      canvas.drawRect(bounds, paint);
      final grey = hsv.withSaturation(0).toColor();
      paint.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [grey.withValues(alpha: 0), grey],
      ).createShader(bounds);
      canvas.drawRect(bounds, paint);
      final center = Offset(
        size.width * hsv.hue / 360,
        size.height * (1 - hsv.saturation),
      );
      canvas.drawCircle(
        center,
        10,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = Colors.black45,
      );
      canvas.drawCircle(center, 10, ring);
      return;
    }
    Rect? selected;
    for (int y = 0; y < 10; y++) {
      for (int x = 0; x < 12; x++) {
        final rect = Rect.fromLTRB(
          size.width * x / 12,
          size.height * y / 10,
          size.width * (x + 1) / 12,
          size.height * (y + 1) / 10,
        );
        final color = grid(x, y).toColor();
        canvas.drawRect(
          rect,
          paint
            ..isAntiAlias = false
            ..color = color,
        );
        if (color.toARGB32() == hsv.toColor().toARGB32()) selected = rect;
      }
    }
    if (selected != null) {
      canvas.drawRect(selected.deflate(2), ring..color = Colors.black54);
      canvas.drawRect(selected.deflate(4), ring..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Palette oldDelegate) =>
      oldDelegate.hsv != hsv || oldDelegate.spectrum != spectrum;
}
