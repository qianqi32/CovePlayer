import 'package:flutter/material.dart';

import '../../app/cove_feedback.dart';
import '../../core/storage/app_preferences.dart';

enum SubtitleStylePreset {
  classic('影院经典', 0xffffffff, 2.5, 1),
  warm('暗房暖黄', 0xfff5d78e, 1.5, .6),
  soft('柔光黑底', 0xffffffff, .4, 0, backgroundOpacity: .55),
  contrast('高对比度', 0xffffffff, 4, 2, scale: 1.1),
  minimal('柔和极简', 0xffebebeb, 0, .8);

  const SubtitleStylePreset(
    this.label,
    this.color,
    this.outline,
    this.shadow, {
    this.backgroundOpacity = 0,
    this.scale = 1,
  });
  final String label;
  final int color;
  final double outline, shadow, backgroundOpacity, scale;
  static SubtitleStylePreset? match(AppPreferences p) => values
      .where(
        (s) =>
            p.subtitleColor == s.color &&
            p.subtitleOpacity == 1 &&
            p.subtitleOutlineSize == s.outline &&
            p.subtitleShadowOffset == s.shadow &&
            p.subtitleBackgroundColor == 0xff000000 &&
            p.subtitleBackgroundOpacity == s.backgroundOpacity &&
            p.subtitleScale == s.scale,
      )
      .firstOrNull;
  Future<void> apply(AppPreferences p) => p.applySubtitleStyle(
    subtitleColor: color,
    subtitleOpacity: 1,
    subtitleOutlineSize: outline,
    subtitleShadowOffset: shadow,
    subtitleBackgroundColor: 0xff000000,
    subtitleBackgroundOpacity: backgroundOpacity,
    subtitleScale: scale,
  );
}

class SubtitleStylePreviewCard extends StatelessWidget {
  const SubtitleStylePreviewCard({
    super.key,
    required this.preferences,
    this.onScale,
  });
  final AppPreferences preferences;
  final ValueChanged<double>? onScale;
  Widget _line(String text, double size) {
    final p = preferences;
    final style = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.none,
    );
    return ColoredBox(
      color: Color(p.subtitleBackgroundColor)
          .withValues(alpha: p.subtitleBackgroundOpacity),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Stack(
          children: [
            if (p.subtitleOutlineSize > 0)
              Text(
                text,
                style: style.copyWith(
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = p.subtitleOutlineSize
                    ..color = Colors.black,
                ),
              ),
            Text(
              text,
              style: style.copyWith(
                color: Color(p.subtitleColor)
                    .withValues(alpha: p.subtitleOpacity),
                shadows: [
                  if (p.subtitleShadowOffset > 0)
                    Shadow(
                      offset: Offset(
                        p.subtitleShadowOffset,
                        p.subtitleShadowOffset,
                      ),
                      blurRadius: 2,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) {
      final selected = SubtitleStylePreset.match(preferences);
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 110,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xff49505a), Color(0xff101216)],
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _line('海面映着遥远的星光', 19 * preferences.subtitleScale),
                    _line(
                      'Stars shimmer on the sea.',
                      14 * preferences.secondarySubtitleScale,
                    ),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                Expanded(child: Text(selected?.label ?? '自定义')),
                TextButton(
                  onPressed: () => _apply(context, null),
                  child: const Text('恢复默认'),
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final preset in SubtitleStylePreset.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Material(
                        type: MaterialType.transparency,
                        child: ChoiceChip(
                          shape: const StadiumBorder(),
                          side: BorderSide.none,
                          showCheckmark: false,
                          label: Text(preset.label),
                          selected: preset == selected,
                          onSelected: (_) => _apply(context, preset),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
  Future<void> _apply(BuildContext context, SubtitleStylePreset? preset) async {
    try {
      final saving = preset == null
          ? preferences.resetSubtitleStyle()
          : preset.apply(preferences);
      onScale?.call(preferences.subtitleScale);
      await saving;
    } on Exception {
      if (context.mounted) showCoveFeedback(context, '字幕样式保存失败');
    }
  }
}
