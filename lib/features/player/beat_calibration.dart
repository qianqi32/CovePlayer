import 'package:flutter/material.dart';

int calibratedDelay(
  int previous,
  int sound,
  int visual, {
  required bool subtitle,
}) {
  final difference = visual - sound;
  return subtitle
      ? (previous - difference).clamp(-10000, 10000)
      : (previous + difference).clamp(-2000, 2000);
}

class BeatCalibration extends StatefulWidget {
  const BeatCalibration(
    this.current,
    this.apply, {
    this.subtitle = false,
    super.key,
  });
  final int current;
  final ValueChanged<int> apply;
  final bool subtitle;

  @override
  State<BeatCalibration> createState() => _BeatCalibrationState();
}

class _BeatCalibrationState extends State<BeatCalibration> {
  final clock = Stopwatch()..start();
  int? sound;
  int? visual;
  bool active = false;

  void tap(bool heard) {
    setState(() {
      if (heard) {
        sound = clock.elapsedMilliseconds;
      } else {
        visual = clock.elapsedMilliseconds;
      }
      if (sound == null || visual == null) return;
      widget.apply(
        calibratedDelay(
          widget.current,
          sound!,
          visual!,
          subtitle: widget.subtitle,
        ),
      );
      visual = sound = null;
      active = false;
    });
  }

  @override
  Widget build(BuildContext context) => active
      ? Wrap(
          children: [
            TextButton(
              onPressed: () => tap(true),
              child: Text(sound == null ? '声音出现' : '已记录声音'),
            ),
            TextButton(
              onPressed: () => tap(false),
              child: Text(
                visual != null
                    ? '已记录画面'
                    : widget.subtitle
                    ? '字幕出现'
                    : '画面出现',
              ),
            ),
            IconButton(
              tooltip: '取消',
              onPressed: () => setState(() {
                active = false;
                sound = visual = null;
              }),
              icon: const Icon(Icons.close, size: 16),
            ),
          ],
        )
      : TextButton(
          onPressed: () => setState(() => active = true),
          child: const Text('拍子校准'),
        );
}
