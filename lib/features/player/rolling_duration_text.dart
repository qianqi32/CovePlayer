import 'package:flutter/material.dart';

import '../../app/cove_motion.dart';

class RollingDurationText extends StatefulWidget {
  const RollingDurationText(
    this.label, {
    super.key,
    required this.style,
    this.enabled = true,
    this.isSeeking = false,
    this.textAlign = TextAlign.start,
  });

  final String label;
  final TextStyle style;
  final bool enabled;
  final bool isSeeking;
  final TextAlign textAlign;

  @override
  State<RollingDurationText> createState() => _RollingDurationTextState();
}

class _RollingDurationTextState extends State<RollingDurationText> {
  bool _up = true;
  static final _duration = RegExp(r'^-?[0-9]+(?::[0-9]+)*$');

  int _seconds(String label) =>
      label
          .split(':')
          .fold<int>(0, (total, part) => total * 60 + int.parse(part).abs()) *
      (label.startsWith('-') ? -1 : 1);

  @override
  void didUpdateWidget(RollingDurationText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.label != widget.label &&
        _duration.hasMatch(oldWidget.label) &&
        _duration.hasMatch(widget.label)) {
      _up = _seconds(widget.label) > _seconds(oldWidget.label);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    final style = widget.style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (!widget.enabled ||
        widget.isSeeking ||
        !CoveMotion.spatial(context) ||
        !_duration.hasMatch(label)) {
      return Text(
        label,
        style: style,
        textAlign: widget.textAlign,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: widget.textAlign == TextAlign.end
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.ltr,
          children: [
            for (int i = 0; i < label.length; i++)
              if (label[i] == ':' || label[i] == '-')
                Text(label[i], style: style)
              else
                _Digit(
                  key: ValueKey(i - label.length),
                  value: label[i],
                  up: _up,
                  style: style,
                ),
          ],
        ),
      ),
    );
  }
}

class _Digit extends StatefulWidget {
  const _Digit({
    required super.key,
    required this.value,
    required this.up,
    required this.style,
  });
  final String value;
  final bool up;
  final TextStyle style;

  @override
  State<_Digit> createState() => _DigitState();
}

class _DigitState extends State<_Digit> {
  String? _previous;
  double _direction = 1;

  @override
  void didUpdateWidget(_Digit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _previous = oldWidget.value;
      _direction = widget.up ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final digit = Text(widget.value, style: widget.style);
    if (_previous == null) return digit;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        key: ValueKey(widget.value),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        onEnd: () => setState(() => _previous = null),
        child: digit,
        builder: (_, t, child) => Stack(
          children: [
            FractionalTranslation(
              translation: Offset(0, -_direction * t),
              child: Text(_previous!, style: widget.style),
            ),
            FractionalTranslation(
              translation: Offset(0, _direction * (1 - t)),
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}
