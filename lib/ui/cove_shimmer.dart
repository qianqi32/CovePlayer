import 'package:flutter/material.dart';

import '../app/cove_motion.dart';

class CoveShimmer extends StatefulWidget {
  const CoveShimmer({super.key, required this.child});

  final Widget child;

  @override
  State<CoveShimmer> createState() => _CoveShimmerState();
}

class _CoveShimmerState extends State<CoveShimmer>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = CoveMotion.duration(
      context,
      standard: _sweep.duration!,
      reduced: Duration.zero,
    );
    if (duration == Duration.zero) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_sweep.isAnimating) return widget.child;
    return AnimatedBuilder(
      animation: _sweep,
      child: widget.child,
      builder: (context, child) {
        final x = _sweep.value * 4 - 2;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(x - .65, -.1),
            end: Alignment(x + .65, .1),
            colors: const [
              Colors.transparent,
              Colors.white24,
              Colors.transparent,
            ],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}
