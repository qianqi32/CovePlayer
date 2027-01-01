import 'package:prism_ui/metrics.dart' as prism;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../app/cove_cupertino_design.dart';
import 'surface.dart';
import 'typography.dart';

class AppleSettingsSection extends StatelessWidget {
  const AppleSettingsSection({
    super.key,
    required this.title,
    required this.children,
    this.dividerInset = 56,
    this.topGap = prism.listSectionGap,
  });

  final String title;
  final List<Widget> children;
  final double dividerInset;
  final double topGap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final level = CoveSurfaceScope.of(context).next;
    return Padding(
      padding: EdgeInsets.only(top: topGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, prism.listHeaderGap),
            child: Text(
              title,
              style: CoveTextStyle.caption1
                  .of(context)
                  .copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: .82),
                  ),
            ),
          ),
          Material(
            color: level.colorOf(scheme),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.groupRadius,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: CoveSurfaceScope(
              level: level,
              child: Column(
                children: [
                  for (var index = 0; index < children.length; index++) ...[
                    if (index > 0)
                      Divider(
                        height: .5,
                        thickness: .5,
                        indent: dividerInset,
                        endIndent: 12,
                        color: scheme.onSurface.withValues(alpha: .14),
                      ),
                    children[index],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AppleSettingsIcon extends StatelessWidget {
  const AppleSettingsIcon({super.key, required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 30,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Center(child: Icon(icon, color: Colors.white, size: 17)),
    ),
  );
}

class AppleSettingsRow extends StatelessWidget {
  const AppleSettingsRow({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.value,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final detail = value?.trim();
    return Semantics(
      button: true,
      label: detail == null || detail.isEmpty ? title : '$title，$detail',
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  AppleSettingsIcon(icon: icon, color: iconColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: CoveCupertinoTypography.settingsTitle(context),
                    ),
                  ),
                  if (detail != null && detail.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        detail,
                        textAlign: TextAlign.end,
                        style: CoveCupertinoTypography.settingsValue(context),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Icon(
                    CupertinoIcons.chevron_forward,
                    size: 18,
                    color: scheme.onSurfaceVariant.withValues(alpha: .8),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
