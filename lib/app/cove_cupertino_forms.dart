part of 'cove_cupertino_design.dart';

class CoveCupertinoInputRow extends StatelessWidget {
  const CoveCupertinoInputRow({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    this.placeholder,
    this.obscureText = false,
    this.keyboardType,
    this.suffix,
    this.onChanged,
  });

  final ValueChanged<String>? onChanged;
  final String label;
  final TextEditingController controller;
  final bool enabled;
  final String? placeholder;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => CoveCupertinoInsetFieldRow(
    label: label,
    labelWidth: keyboardType == TextInputType.number ? 116 : 86,
    child: CupertinoTextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      cursorOpacityAnimates: false,
      placeholder: placeholder,
      obscureText: obscureText,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      keyboardType: keyboardType,
      decoration: null,
      padding: const EdgeInsets.symmetric(vertical: 8),
      style: CoveCupertinoTypography.settingsTitle(context),
      placeholderStyle: CoveCupertinoInsetFieldRow.placeholderStyle(context),
      suffix: suffix,
    ),
  );
}

class CoveCupertinoInsetFieldRow extends StatelessWidget {
  const CoveCupertinoInsetFieldRow({
    super.key,
    this.labelWidth = 86,
    required this.label,
    required this.child,
  });

  final String label;
  final double labelWidth;
  final Widget child;

  static TextStyle placeholderStyle(BuildContext context) => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: CupertinoColors.tertiaryLabel.resolveFrom(context),
  );

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 280 ||
              MediaQuery.textScalerOf(context).scale(16) > 19;
          final title = Text(
            label,
            style: CoveCupertinoTypography.settingsTitle(context)
                .copyWith(fontSize: 15.5, fontWeight: FontWeight.w400),
          );
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [const SizedBox(height: 4), title, child],
            );
          }
          return Row(
            children: [
              SizedBox(width: labelWidth, child: title),
              const SizedBox(width: 8),
              Expanded(child: child),
            ],
          );
        },
      ),
    ),
  );
}

class CoveCupertinoFormField extends StatelessWidget {
  const CoveCupertinoFormField({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.keyboardType,
    this.obscureText = false,
    this.enableSuggestions = true,
    this.autocorrect = true,
    this.enabled = true,
    this.maxLength,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool enableSuggestions;
  final bool autocorrect;
  final bool enabled;
  final int? maxLength;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7),
        child: Text(
          label,
          style: CoveCupertinoTypography.settingsDescription(context),
        ),
      ),
      Container(
        decoration: ShapeDecoration(
          color: CoveCupertinoColors.groupedSurface(context),
          shape: CoveShape.md,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: CoveCupertinoTokens.controlSize,
          ),
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(
                  right: suffix == null ? 0 : CoveCupertinoTokens.controlSize,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: TextFormField(
                    controller: controller,
                    style: CoveCupertinoTypography.settingsTitle(context),
                    keyboardType: keyboardType,
                    obscureText: obscureText,
                    enableSuggestions:
                        enableSuggestions &&
                        !obscureText &&
                        keyboardType != TextInputType.url,
                    autocorrect:
                        autocorrect &&
                        !obscureText &&
                        keyboardType != TextInputType.url,
                    enableIMEPersonalizedLearning: false,
                    enabled: enabled,
                    maxLength: maxLength,
                    onChanged: onChanged,
                    onFieldSubmitted: onSubmitted,
                    validator: validator,
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      filled: false,
                      hintText: placeholder,
                      hintStyle: CoveCupertinoTypography.settingsDescription(
                        context,
                      ),
                      counterText: '',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: CoveCupertinoTokens.groupContentInset,
                        vertical: CoveCupertinoTokens.formFieldVerticalInset,
                      ),
                    ),
                  ),
                ),
              ),
              if (suffix != null)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox.square(
                      dimension: CoveCupertinoTokens.controlSize,
                      child: Center(child: suffix),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class CoveCupertinoSelectionBadge extends StatelessWidget {
  const CoveCupertinoSelectionBadge({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        child: Icon(
          CupertinoIcons.check_mark,
          size: size * .65,
          color: scheme.onPrimary,
        ),
      ),
    );
  }
}

/// 设置项共用的彩色图标底座。
class CoveCupertinoSettingsIcon extends StatelessWidget {
  const CoveCupertinoSettingsIcon({
    super.key,
    required this.icon,
    this.color,
    this.neutral = false,
  });

  final bool neutral;

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = prism.ColorScheme.of(context);
    final (plate, ink) = neutral
        ? (scheme.onSurface.withValues(alpha: .08), scheme.onSurfaceVariant)
        : scheme.glyphFills.of(prism.GlyphTone.settings);
    return ClipRSuperellipse(
      borderRadius: CoveRadius.sm,
      child: ColoredBox(
        color: color == null
            ? plate
            : CupertinoDynamicColor.resolve(color!, context),
        child: SizedBox.square(
          dimension: CoveCupertinoTokens.rowIconSize,
          child: Icon(
            CoveCupertinoIcons.resolve(icon),
            size: 18,
            color: color == null ? ink : CupertinoColors.white,
          ),
        ),
      ),
    );
  }
}

/// 设置分组和普通管理内容使用稳定实色，不使用模糊或悬浮阴影。
class CoveCupertinoFormSection extends StatelessWidget {
  const CoveCupertinoFormSection({
    super.key,
    this.title,
    this.footer,
    required this.children,
    this.indent = 16,
  });
  final String? title;
  final String? footer;
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final secondary = CupertinoColors.secondaryLabel.resolveFrom(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 7),
            child: Text(
              title!,
              style: TextStyle(
                color: secondary,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        if (children.isNotEmpty)
          CoveCupertinoGroupedSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: .5,
                      margin: EdgeInsetsDirectional.only(start: indent),
                      color: CoveCupertinoColors.hairline(context),
                    ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: children[i],
                  ),
                ],
              ],
            ),
          ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
            child: Text(
              footer!,
              style: TextStyle(
                color: secondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
      ],
    );
  }
}

class CoveCupertinoFormAction extends StatelessWidget {
  const CoveCupertinoFormAction(
    this.label, {
    super.key,
    required this.onPressed,
    this.destructive = false,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool destructive;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      onPressed: busy ? null : onPressed,
      child: busy
          ? const CupertinoActivityIndicator()
          : Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: destructive && onPressed != null
                    ? CupertinoColors.systemRed.resolveFrom(context)
                    : null,
              ),
            ),
    ),
  );
}

class CoveCupertinoGroupedSurface extends StatelessWidget {
  const CoveCupertinoGroupedSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final level = CoveSurfaceScope.maybeOf(context);
    final surface = DecoratedBox(
      decoration: ShapeDecoration(
        color: CoveCupertinoColors.groupedSurface(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
        ),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
        child: child,
      ),
    );
    return level == null
        ? surface
        : CoveSurfaceScope(level: level.next, child: surface);
  }
}

class CoveCupertinoGroupedRow extends StatelessWidget {
  const CoveCupertinoGroupedRow({
    super.key,
    required this.first,
    required this.last,
    required this.child,
    this.inset = 50,
  });

  final bool first;
  final bool last;
  final Widget child;
  final double inset;

  @override
  Widget build(BuildContext context) {
    const corner = Radius.circular(CoveCupertinoTokens.groupRadius);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: CoveCupertinoColors.groupedSurface(context),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(
            top: first ? corner : Radius.zero,
            bottom: last ? corner : Radius.zero,
          ),
        ),
      ),
      child: CoveSurfaceScope(
        level: context.coveRaisedSurfaceLevel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            child,
            if (!last)
              Divider(
                height: .5,
                thickness: .5,
                indent: inset,
                endIndent: 12,
                color: Theme.of(context).colorScheme.coveHairline,
              ),
          ],
        ),
      ),
    );
  }
}

class CoveCupertinoModalSurface extends StatelessWidget {
  const CoveCupertinoModalSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(CoveCupertinoTokens.modalRadius),
    ),
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scoped = CoveSurfaceScope.maybeOf(context) != null;
    final scheme = Theme.of(context).colorScheme;
    final level = scheme.brightness == Brightness.dark
        ? CoveSurfaceLevel.card
        : CoveSurfaceLevel.page;
    final content = scoped
        ? CoveSurfaceScope(level: level, child: child)
        : child;
    if (CoveCupertinoLayout.usesAndroidStyle(context)) {
      final color = scoped
          ? level.colorOf(scheme)
          : CupertinoColors.secondarySystemBackground.resolveFrom(context);
      return CoveCupertinoMaterialSurface(
        borderRadius: borderRadius,
        fallbackColor: color.withValues(alpha: .78),
        borderColor: CoveCupertinoColors.floatingBorder.resolveFrom(context),
        frostedFallback: true,
        elevated: true,
        child: content,
      );
    }
    return ClipRSuperellipse(
      borderRadius: borderRadius,
      child: ColoredBox(
        color: scoped
            ? level.colorOf(scheme)
            : CupertinoColors.secondarySystemBackground.resolveFrom(context),
        child: content,
      ),
    );
  }
}

class CoveCupertinoAlert extends StatelessWidget {
  const CoveCupertinoAlert({
    super.key,
    this.title,
    this.content,
    this.actions = const [],
    this.constraints,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget> actions;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final label = title is Text ? (title as Text).data : null;
    final last = actions.lastOrNull;
    final alert = prism.AlertDialog(
      title: label ?? '',
      destructive: last is CoveCupertinoAlertAction && last.destructive,
      actions: actions,
      child: label == null && title != null
          ? Column(mainAxisSize: MainAxisSize.min, children: [title!, ?content])
          : content,
    );
    return ConstrainedBox(
      constraints: constraints ?? const BoxConstraints(maxWidth: 348),
      child: alert,
    );
  }
}

class CoveCupertinoAlertAction extends StatelessWidget {
  const CoveCupertinoAlertAction({
    super.key,
    required this.child,
    required this.onPressed,
    this.primary = false,
    this.destructive = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) => prism.TextButton(
    onPressed: onPressed,
    child: destructive
        ? DefaultTextStyle.merge(
            style: TextStyle(
              color: CupertinoColors.systemRed.resolveFrom(context),
            ),
            child: child,
          )
        : child,
  );
}

class CoveCupertinoNavigationBar extends StatelessWidget
    implements ObstructingPreferredSizeWidget {
  const CoveCupertinoNavigationBar({
    super.key,
    required this.middle,
    this.trailing,
  });
  final Widget middle;
  final Widget? trailing;

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  bool shouldFullyObstruct(BuildContext context) => true;

  @override
  Widget build(BuildContext context) {
    final back = Navigator.canPop(context);
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: preferredSize.height,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: CoveCupertinoLayout.pageHorizontalInset(context),
          ),
          child: Row(
            children: [
              if (back)
                CoveCupertinoFloatingSurface(
                  shape: BoxShape.circle,
                  child: CupertinoButton(
                    minimumSize: const Size.square(
                      CoveCupertinoTokens.controlSize,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.maybePop(context),
                    child: Icon(
                      CupertinoIcons.back,
                      size: 19,
                      semanticLabel: context.l10n.text('返回'),
                      color: CoveCupertinoColors.primaryText(context),
                    ),
                  ),
                ),
              Expanded(
                child: DefaultTextStyle(
                  style: CoveCupertinoTypography.navigationTitle(context),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  child: middle,
                ),
              ),
              if (trailing != null)
                trailing!
              else if (back)
                const SizedBox(width: CoveCupertinoTokens.controlSize),
            ],
          ),
        ),
      ),
    );
  }
}
