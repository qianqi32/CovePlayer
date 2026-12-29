import 'package:prism_ui/segmented_control.dart' as prism;
import 'cove_modal.dart';
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';

import 'cove_design.dart';
import 'cove_cupertino_design.dart';
import 'cove_fluent.dart';
import 'cove_localizations.dart';
import 'cove_activation_shortcuts.dart';
import 'cove_motion.dart';
import '../ui/color.dart';
import '../ui/cove_cupertino_switch.dart';
import '../ui/typography.dart';

part 'cove_choices.dart';

/// The presentation family selected by the application shell.
///
/// This is deliberately independent from color mode. A platform may change
/// between light and dark while retaining its established control language.
enum CoveInterfaceStyle { material3, fluent, cupertino }

/// Makes the active control language available to feature pages without
/// coupling them to Material, Fluent, or Cupertino directly.
class CoveDesignSystemScope extends InheritedWidget {
  const CoveDesignSystemScope({
    super.key,
    required this.style,
    required super.child,
  });

  final CoveInterfaceStyle style;

  static CoveInterfaceStyle of(material.BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveDesignSystemScope>()
          ?.style ??
      _fallbackStyle;

  static CoveInterfaceStyle get _fallbackStyle =>
      switch (defaultTargetPlatform) {
        TargetPlatform.windows => CoveInterfaceStyle.fluent,
        TargetPlatform.android => CoveInterfaceStyle.cupertino,
        TargetPlatform.iOS => CoveInterfaceStyle.cupertino,
        _ => CoveInterfaceStyle.material3,
      };

  @override
  bool updateShouldNotify(CoveDesignSystemScope oldWidget) =>
      oldWidget.style != style;
}

enum CoveButtonTone { filled, outlined, text, destructive }

/// A semantic command button whose native implementation is chosen by the
/// current [CoveDesignSystemScope].
class CoveButton extends material.StatelessWidget {
  const CoveButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.tone = CoveButtonTone.filled,
    this.icon,
    this.padding,
  });

  final material.Widget child;
  final VoidCallback? onPressed;
  final CoveButtonTone tone;
  final material.Widget? icon;
  final material.EdgeInsetsGeometry? padding;

  material.Widget get content => icon == null
      ? child
      : material.Row(
          mainAxisSize: material.MainAxisSize.min,
          children: [icon!, const material.SizedBox(width: 8), child],
        );

  @override
  material.Widget build(material.BuildContext context) {
    return switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveDesktopPill(selected:tone==CoveButtonTone.filled,onPressed:onPressed,padding:padding,child:content),
CoveInterfaceStyle.cupertino => _buildCupertinoButton(context, content),
      CoveInterfaceStyle.material3 => switch (tone) {
        CoveButtonTone.filled => material.FilledButton(
          style: padding == null
              ? null
              : material.FilledButton.styleFrom(padding: padding),
          onPressed: onPressed,
          child: content,
        ),
        CoveButtonTone.outlined => material.OutlinedButton(
          style: padding == null
              ? null
              : material.OutlinedButton.styleFrom(padding: padding),
          onPressed: onPressed,
          child: content,
        ),
        CoveButtonTone.text => material.TextButton(
          style: padding == null
              ? null
              : material.TextButton.styleFrom(padding: padding),
          onPressed: onPressed,
          child: content,
        ),
        CoveButtonTone.destructive => material.FilledButton(
          style: material.FilledButton.styleFrom(
            backgroundColor: material.Theme.of(context).colorScheme.error,
            foregroundColor: material.Theme.of(context).colorScheme.onError,
            padding: padding,
          ),
          onPressed: onPressed,
          child: content,
        ),
      },
    };
  }

  material.Widget _buildCupertinoButton(
    material.BuildContext context,
    material.Widget content,
  ) {
    final scheme = material.Theme.of(context).colorScheme;
    final dark = material.Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null;
    final fill = CupertinoColors.tertiarySystemFill.resolveFrom(context);
    final (Color? background, Color disabledBg, Color foreground, FontWeight weight, double minHeight, material.EdgeInsetsGeometry defaultPadding, double pressedOpacity) =
        switch (tone) {
          CoveButtonTone.filled => (
            scheme.primary,
            scheme.primary.withValues(alpha: 0.14),
            enabled ? scheme.onPrimary : scheme.primary.withValues(alpha: 0.38),
            FontWeight.w600,
            42.0,
            const material.EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            0.72,
          ),
          CoveButtonTone.outlined => (
            fill,
            fill.withValues(alpha: 0.5),
            enabled
                ? scheme.primary
                : scheme.primary.withValues(alpha: 0.38),
            FontWeight.w500,
            42.0,
            const material.EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            0.68,
          ),
          CoveButtonTone.destructive => (
            scheme.coveDestructive.withValues(alpha: dark ? 0.22 : 0.12),
            fill,
            enabled
                ? scheme.coveDestructive
                : scheme.coveDestructive.withValues(alpha: 0.4),
            FontWeight.w600,
            42.0,
            const material.EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            0.68,
          ),
          CoveButtonTone.text => (
            null,
            material.Colors.transparent,
            enabled
                ? scheme.primary
                : scheme.primary.withValues(alpha: 0.38),
            FontWeight.w500,
            38.0,
            const material.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            0.6,
          ),
        };
    return CovePressable(enabled: enabled,
      child: CupertinoButton(
        minimumSize: Size(0, minHeight),
        padding: padding ?? defaultPadding,
        borderRadius: BorderRadius.circular(999),
        color: background,
        disabledColor: disabledBg,
        pressedOpacity: pressedOpacity.clamp(.85, 1.0),
        onPressed: onPressed == null ? null : () {
          if (tone == CoveButtonTone.filled) CoveHaptics.light();
          onPressed!();
        },
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground, fontSize: 15, fontWeight: weight),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground, size: 18),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// A text input with platform-native field chrome and shared form semantics.
class CoveTextField extends material.StatelessWidget {
  const CoveTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.helperText,
    this.errorText,
    this.prefix,
    this.suffix,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.enabled = true,
    this.autofocus = false,
    this.minLines,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
  });

  final material.TextEditingController? controller;
  final material.FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? helperText;
  final String? errorText;
  final material.Widget? prefix;
  final material.Widget? suffix;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool enabled;
  final bool autofocus;
  final int? minLines;
  final int maxLines;
  final int? maxLength;
  final material.TextInputType? keyboardType;
  final material.TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final nativeField = switch (style) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: fluent.TextBox(
          controller: controller,
          focusNode: focusNode,
          placeholder: placeholder,
          prefix: prefix,
          suffix: suffix,
          obscureText: obscureText,
          autocorrect: autocorrect,
          enableSuggestions: enableSuggestions,
          enabled: enabled,
          autofocus: autofocus,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLength,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          inputFormatters: inputFormatters,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
        ),
      ),
      CoveInterfaceStyle.cupertino => CupertinoTextField(
        cursorOpacityAnimates: false,
        placeholderStyle: CoveCupertinoInsetFieldRow.placeholderStyle(context),
        controller: controller,
        focusNode: focusNode,
        placeholder: placeholder,
        prefix: prefix,
        suffix: suffix,
        obscureText: obscureText,
        autocorrect: autocorrect && !obscureText && keyboardType != TextInputType.url,
        enableSuggestions: enableSuggestions && !obscureText && keyboardType != TextInputType.url,
        enableIMEPersonalizedLearning: !obscureText && keyboardType != TextInputType.url && enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
      ),
      CoveInterfaceStyle.material3 => material.TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        decoration: material.InputDecoration(
          labelText: label,
          hintText: placeholder,
          helperText: helperText,
          errorText: errorText,
          prefixIcon: prefix,
          suffixIcon: suffix,
        ),
      ),
    };
    final field = style == CoveInterfaceStyle.fluent
        ? material.IntrinsicHeight(child: nativeField)
        : nativeField;
    if (style == CoveInterfaceStyle.material3 ||
        (label == null && helperText == null && errorText == null)) {
      return field;
    }
    return material.Column(
      mainAxisSize: style == CoveInterfaceStyle.fluent
          ? material.MainAxisSize.min
          : material.MainAxisSize.max,
      crossAxisAlignment: material.CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          material.Text(
            label!,
            style: material.Theme.of(context).textTheme.labelLarge,
          ),
          const material.SizedBox(height: 6),
        ],
        field,
        if (helperText != null) ...[
          const material.SizedBox(height: 4),
          material.Text(
            helperText!,
            style: material.Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (errorText != null) ...[
          const material.SizedBox(height: 4),
          material.Text(
            errorText!,
            style: material.TextStyle(
              color: material.Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

class CoveSearchField extends material.StatelessWidget {
  const CoveSearchField({
    super.key,
    this.controller,
    this.focusNode,
    required this.hintText,
    this.autofocus = false,
    this.onSubmitted,
    this.onChanged,
    this.onCancel,
    this.showCancel = false,
  });

  final material.TextEditingController? controller;
  final material.FocusNode? focusNode;
  final String hintText;
  final bool autofocus;
  final material.ValueChanged<String>? onSubmitted;
  final material.ValueChanged<String>? onChanged;
  final material.VoidCallback? onCancel;
  final bool showCancel;

  @override
  material.Widget build(material.BuildContext context) {
    final field = CoveTextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      placeholder: hintText,
      prefix: const material.Icon(material.Icons.search_rounded),
      textInputAction: material.TextInputAction.search,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
    );
    if (!showCancel || onCancel == null) return field;
    return material.Row(
      children: [
        material.Expanded(child: field),
        CoveButton(
          tone: CoveButtonTone.text,
          onPressed: onCancel,
          child: material.Text(context.l10n.text('取消')),
        ),
      ],
    );
  }
}

class CoveContentState extends material.StatelessWidget {
  const CoveContentState({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.onRetry,
    this.loading = false,
  });

  final String? title;
  final material.IconData icon;
  final String message;
  final material.VoidCallback? onRetry;
  final bool loading;

  @override
  material.Widget build(material.BuildContext context) {
    final theme = material.Theme.of(context);
    final row = material.Row(
      mainAxisSize: title == null
          ? material.MainAxisSize.min
          : material.MainAxisSize.max,
      children: [
        if (loading)
          const material.SizedBox.square(
            dimension: 22,
            child: material.CircularProgressIndicator(strokeWidth: 2.5),
          )
        else
          material.Icon(
            icon,
            size: 24,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        const material.SizedBox(width: 10),
        material.Flexible(
          child: material.Text(message, style: theme.textTheme.bodyMedium),
        ),
        if (onRetry != null) ...[
          const material.SizedBox(width: 12),
          CoveButton(
            tone: CoveButtonTone.text,
            onPressed: onRetry,
            icon: const material.Icon(material.Icons.refresh_rounded, size: 18),
            child: material.Text(context.l10n.text('重试')),
          ),
        ],
      ],
    );
    if (title == null) return material.Center(child: row);
    return material.Column(
      crossAxisAlignment: material.CrossAxisAlignment.start,
      children: [
        material.Padding(
          padding: const material.EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: material.Text(title!, style: theme.textTheme.titleLarge),
        ),
        material.Padding(
          padding: const material.EdgeInsets.symmetric(horizontal: 20),
          child: row,
        ),
      ],
    );
  }
}

/// Form-aware variant of [CoveTextField] that preserves validation semantics
/// while changing the visual field implementation per platform.
class CoveTextFormField extends material.StatelessWidget {
  const CoveTextFormField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.helperText,
    this.suffix,
    this.obscureText = false,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.validator,
  });

  final material.TextEditingController? controller;
  final material.FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? helperText;
  final material.Widget? suffix;
  final bool obscureText;
  final bool autocorrect;
  final bool enableSuggestions;
  final bool enabled;
  final bool autofocus;
  final int maxLines;
  final int? maxLength;
  final material.TextInputType? keyboardType;
  final material.TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.material3) {
      return material.TextFormField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onChanged: onChanged,
        onFieldSubmitted: onSubmitted,
        validator: validator,
        decoration: material.InputDecoration(
          labelText: label,
          hintText: placeholder,
          helperText: helperText,
          suffixIcon: suffix,
        ),
      );
    }
    return material.FormField<String>(
      initialValue: controller?.text,
      validator: validator,
      builder: (field) => CoveTextField(
        controller: controller,
        focusNode: focusNode,
        label: label,
        placeholder: placeholder,
        helperText: helperText,
        errorText: field.errorText,
        suffix: suffix,
        obscureText: obscureText,
        autocorrect: autocorrect,
        enableSuggestions: enableSuggestions,
        enabled: enabled,
        autofocus: autofocus,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        onChanged: (value) {
          field.didChange(value);
          onChanged?.call(value);
        },
        onSubmitted: onSubmitted,
      ),
    );
  }
}

class CoveIconButton extends material.StatelessWidget {
  const CoveIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final material.Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  material.Widget build(material.BuildContext context) {
    return switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: tooltip == null
            ? material.SizedBox.square(
                dimension: 40,
                child: fluent.IconButton(icon: icon, onPressed: onPressed),
              )
            : fluent.Tooltip(
                message: tooltip!,
                child: material.SizedBox.square(
                  dimension: 40,
                  child: fluent.IconButton(icon: icon, onPressed: onPressed),
                ),
              ),
      ),
      CoveInterfaceStyle.cupertino => CovePressable(enabled: onPressed != null,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          pressedOpacity: .85,
          onPressed: onPressed,
          child: icon,
        ),
      ),
      CoveInterfaceStyle.material3 => material.IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: icon,
      ),
    };
  }
}

class CoveMenuAction {
  const CoveMenuAction({
    required this.label,
    required this.onPressed,
    this.key,
    this.icon,
    this.selected = false,
    this.destructive = false,
    this.separatorBefore = false,
  });

  final Key? key;
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected;
  final bool destructive;
  final bool separatorBefore;
}

typedef CoveMenuOpener = void Function({material.Offset? position});

typedef CoveMenuButtonBuilder = material.Widget Function(
  material.BuildContext context,
  CoveMenuOpener onPressed,
  bool isOpen,
);

/// A semantic menu trigger whose popup presentation follows the active
/// platform backend: MenuAnchor, Fluent Flyout, or a Cupertino action sheet.
class CoveMenuButton extends material.StatefulWidget {
  const CoveMenuButton({
    super.key,
    required this.actions,
    required this.builder,
    this.minimumWidth = 208,
    this.maximumHeight,
    this.onOpenChanged,
    this.cupertinoPressToOpen = false,
  });

  final List<CoveMenuAction> actions;
  final CoveMenuButtonBuilder builder;
  final double minimumWidth;
  final double? maximumHeight;
  final ValueChanged<bool>? onOpenChanged;
  final bool cupertinoPressToOpen;

  @override
  material.State<CoveMenuButton> createState() => _CoveMenuButtonState();
}

class _CoveMenuButtonState extends material.State<CoveMenuButton> {
  final _fluentController = fluent.FlyoutController();
  bool _reportedOpen = false;

  void _syncOpenState(bool open) {
    if (_reportedOpen == open) return;
    _reportedOpen = open;
    material.WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _reportedOpen == open) widget.onOpenChanged?.call(open);
    });
  }

  @override
  void dispose() {
    _fluentController.dispose();
    super.dispose();
  }

  void _invoke(CoveMenuAction action, {VoidCallback? close}) {
    if (action.onPressed == null) return;
    close?.call();
    action.onPressed!();
  }

  material.MenuStyle _menuStyle(BuildContext context) {
    final scheme = material.Theme.of(context).colorScheme;
    return material.MenuStyle(
      backgroundColor: material.WidgetStatePropertyAll(
        scheme.surfaceContainerHigh,
      ),
      surfaceTintColor: const material.WidgetStatePropertyAll(
        material.Colors.transparent,
      ),
      minimumSize: material.WidgetStatePropertyAll(
        material.Size(widget.minimumWidth, 0),
      ),
      maximumSize: widget.maximumHeight == null
          ? null
          : material.WidgetStatePropertyAll(
              material.Size(double.infinity, widget.maximumHeight!),
            ),
      padding: const material.WidgetStatePropertyAll(
        material.EdgeInsets.symmetric(vertical: 4),
      ),
      shape: const material.WidgetStatePropertyAll(
        material.RoundedRectangleBorder(
          borderRadius: material.BorderRadius.all(material.Radius.circular(12)),
        ),
      ),
    );
  }

  material.Widget _material(BuildContext context) {
    final menuChildren = <material.Widget>[];
    for (var index = 0; index < widget.actions.length; index++) {
      final action = widget.actions[index];
      if (action.separatorBefore) {
        menuChildren.add(const material.Divider(height: 9));
      }
      menuChildren.add(
        material.MenuItemButton(
          key: action.key,
          onPressed: action.onPressed == null ? null : () => _invoke(action),
          leadingIcon: action.icon == null
              ? null
              : material.Icon(action.icon),
          trailingIcon: action.selected
              ? const material.Icon(material.Icons.check_rounded)
              : null,
          child: material.Text(action.label),
        ),
      );
    }
    return material.MenuAnchor(
      style: _menuStyle(context),
      consumeOutsideTap: true,
      menuChildren: menuChildren,
      builder: (context, controller, child) {
        _syncOpenState(controller.isOpen);
        void toggle({material.Offset? position}) {
          if (controller.isOpen) {
            controller.close();
          } else {
            controller.open(position: position);
          }
        }

        return widget.builder(context, toggle, controller.isOpen);
      },
    );
  }

  material.Widget _fluent(BuildContext context) => CoveWindowsFluentTheme(
    child: material.AnimatedBuilder(
      animation: _fluentController,
      builder: (context, _) {
        _syncOpenState(_fluentController.isOpen);
        return fluent.FlyoutTarget(
          controller: _fluentController,
          child: widget.builder(context, ({material.Offset? position}) {
            if (_fluentController.isOpen) {
              _fluentController.close();
              return;
            }
            final inheritedTheme = material.Theme.of(context);
            unawaited(
              _fluentController.showFlyout<void>(
                position: position,
                builder: (_) => material.Theme(
                  data: inheritedTheme,
                  child: CoveWindowsFluentTheme(
                    child: fluent.MenuFlyout(
                    items: [
                      for (final action in widget.actions) ...[
                        if (action.separatorBefore)
                          const fluent.MenuFlyoutSeparator(),
                        fluent.MenuFlyoutItem(
                          key: action.key,
                          leading: action.icon == null
                              ? null
                              : material.Icon(action.icon),
                          text: material.Text(action.label),
                          selected: action.selected,
                          onPressed: action.onPressed == null
                              ? null
                              : () => _invoke(
                                  action,
                                  close: _fluentController.close,
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
          }, _fluentController.isOpen),
        );
      },
    ),
  );

  material.Widget _cupertino(BuildContext context) {
    if (widget.actions.length <= 4 ||
        CoveCupertinoLayout.usesAndroidStyle(context)) {
      void open(BuildContext anchorContext) {
        unawaited(() async {
          widget.onOpenChanged?.call(true);
          try {
            final index = await showCoveCupertinoAnchoredMenu<int>(
              context,
              anchorContext: anchorContext,
              barrierLabel: '关闭菜单',
              items: [
                for (var i = 0; i < widget.actions.length; i++)
                  CoveCupertinoAnchoredMenuItem<int>(
                    key: widget.actions[i].key,
                    value: i,
                    label: widget.actions[i].label,
                    icon: widget.actions[i].icon,
                    selected: widget.actions.any((action) => action.selected)
                        ? widget.actions[i].selected
                        : null,
                    destructive: widget.actions[i].destructive,
                    separatorBefore: widget.actions[i].separatorBefore,
                    enabled: widget.actions[i].onPressed != null,
                  ),
              ],
            );
            if (index != null) widget.actions[index].onPressed?.call();
          } finally {
            widget.onOpenChanged?.call(false);
          }
        }());
      }

      Widget trigger(BuildContext anchorContext) => widget.builder(
        anchorContext,
        ({material.Offset? position}) => open(anchorContext),
        false,
      );

      if (widget.cupertinoPressToOpen &&
          CoveCupertinoLayout.usesAndroidStyle(context)) {
        return CoveCupertinoMenuAnchor(
          onPointerOpen: open,
          builder: trigger,
        );
      }
      return material.Builder(builder: trigger);
    }
    return widget.builder(context, ({material.Offset? position}) {
      unawaited(() async {
        widget.onOpenChanged?.call(true);
        try {
          await showCoveActionSheet<void>(
            context: context,
            builder: (context) => CoveActionSheet(
              actions: [
                for (final action in widget.actions)
                  CoveSheetAction(
                    key: action.key,
                    isDestructiveAction: action.destructive,
                    onPressed: () {
                      if (action.onPressed == null) return;
                      Navigator.of(context).pop();
                      action.onPressed!();
                    },
                    child: material.Text(action.label),
                  ),
              ],
            ),
          );
        } finally {
          widget.onOpenChanged?.call(false);
        }
      }());
    }, false);
  }

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => _fluent(context),
        CoveInterfaceStyle.cupertino => _cupertino(context),
        CoveInterfaceStyle.material3 => _material(context),
      };
}

/// A shared content surface. Platform shells keep ownership of page layout,
/// while feature-level panels can use this without selecting a widget kit.
class CoveCard extends material.StatelessWidget {
  const CoveCard({super.key, required this.child, this.padding});

  final material.Widget child;
  final material.EdgeInsetsGeometry? padding;

  @override
  material.Widget build(material.BuildContext context) {
    final content = material.Padding(
      padding: padding ?? const material.EdgeInsets.all(CoveDesign.space16),
      child: child,
    );
    return switch (CoveDesignSystemScope.of(context)) {
      CoveInterfaceStyle.fluent => CoveWindowsFluentTheme(
        child: ClipRSuperellipse(
          borderRadius: CoveWindowsFluentTokens.sectionBorderRadius,
          child: CoveDesktopSurface(radius:20,child:content),
        ),
      ),
      CoveInterfaceStyle.cupertino => material.DecoratedBox(
        decoration: BoxDecoration(
          color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
            context,
          ),
          borderRadius: CoveDesign.contentSurfaceBorderRadius,
        ),
        child: content,
      ),
      CoveInterfaceStyle.material3 => material.Card(
        clipBehavior: material.Clip.antiAlias,
        child: content,
      ),
    };
  }
}

/// Platform-aware page frame. Feature pages use this for their outer chrome;
/// complex navigation shells remain owned by the platform-specific app shell.
class CovePageScaffold extends material.StatelessWidget {
  const CovePageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.floatingAction,
    this.onPrimaryAction,
    this.primaryActionIcon = material.Icons.add,
    this.primaryActionTooltip,
  });

  final String title;
  final material.Widget body;
  final List<material.Widget>? actions;
  final material.Widget? floatingAction;
  final VoidCallback? onPrimaryAction;
  final material.IconData primaryActionIcon;
  final String? primaryActionTooltip;

  @override
  material.Widget build(material.BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.fluent) {
      final fluentActions = [
        ...?actions,
        if (onPrimaryAction != null)
          CoveIconButton(
            tooltip: primaryActionTooltip,
            icon: material.Icon(primaryActionIcon),
            onPressed: onPrimaryAction,
          ),
      ];
      return CoveWindowsFluentTheme(
        child: material.Builder(
          builder: (context) => fluent.ScaffoldPage(
            header: fluent.PageHeader(
              leading: material.Navigator.canPop(context)
                  ? material.Padding(
                      padding: material.EdgeInsetsDirectional.only(
                        start: fluent.PageHeader.horizontalPadding(context),
                        end: 8,
                      ),
                      child: fluent.Tooltip(
                        message: material.MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        child: material.SizedBox.square(
                          dimension: 40,
                          child: fluent.IconButton(
                            onPressed: () =>
                                material.Navigator.maybePop(context),
                            icon: const material.Icon(
                              material.Icons.arrow_back_rounded,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
              title: material.Text(
                title,
                maxLines: 1,
                overflow: material.TextOverflow.ellipsis,
                style: fluent.FluentTheme.of(context).typography.titleLarge,
              ),
              commandBar: fluentActions.isEmpty
                  ? null
                  : material.Row(
                      mainAxisSize: material.MainAxisSize.min,
                      children: fluentActions,
                    ),
            ),
            content: body,
          ),
        ),
      );
    }
    if (style == CoveInterfaceStyle.cupertino) {
      final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
      Widget circleButton({
        required IconData icon,
        required String label,
        required VoidCallback? onPressed,
      }) => Semantics(
        button: true,
        label: label,
        child: ExcludeSemantics(
          child: SizedBox.square(
            dimension: 36,
            child: CoveCupertinoFloatingSurface(
              shape: BoxShape.circle,
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                onPressed: onPressed,
                child: Icon(
                  icon,
                  size: 18,
                  color: CoveCupertinoColors.primaryText(context),
                ),
              ),
            ),
          ),
        ),
      );
      final cupertinoAction = onPrimaryAction == null
          ? null
          : useAndroidStyle
          ? circleButton(
              icon: primaryActionIcon,
              label: primaryActionTooltip ?? title,
              onPressed: onPrimaryAction,
            )
          : CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: onPrimaryAction,
              child: material.Icon(
                primaryActionIcon,
                color: CoveCupertinoColors.primaryText(context),
              ),
            );
      final pageBg = CoveCupertinoColors.background(context);
      return CupertinoPageScaffold(
        backgroundColor: pageBg,
        navigationBar: CoveCupertinoNavigationBar(
          middle: material.Text(
            title,
            maxLines: 1,
            overflow: material.TextOverflow.ellipsis,
            style: useAndroidStyle
                ? CoveCupertinoTypography.navigationTitle(context)
                : null,
          ),
          trailing:
              cupertinoAction ??
              (actions == null || actions!.isEmpty ? null : actions!.last),
        ),
        child: body,
      );
    }
    return material.Scaffold(
      appBar: material.AppBar(title: material.Text(title), actions: actions),
      body: body,
      floatingActionButton:
          floatingAction ??
          (onPrimaryAction == null
              ? null
              : material.FloatingActionButton(
                  tooltip: primaryActionTooltip,
                  onPressed: onPrimaryAction,
                  child: material.Icon(primaryActionIcon),
                )),
    );
  }
}

class CoveDialogAction {
  const CoveDialogAction({
    required this.label,
    required this.onPressed,
    this.tone = CoveButtonTone.text,
  });

  final String label;
  final VoidCallback? onPressed;
  final CoveButtonTone tone;
}

/// A simple confirmation/form dialog that chooses native dialog controls.
class CoveDialog extends material.StatelessWidget {
  const CoveDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.constraints,
  });

  final material.Widget title;
  final material.Widget content;
  final List<CoveDialogAction> actions;
  final material.BoxConstraints? constraints;

  @override
  material.Widget build(material.BuildContext context) =>
      switch (CoveDesignSystemScope.of(context)) {
        CoveInterfaceStyle.fluent => material.Padding(
          padding: const material.EdgeInsets.all(CoveDesign.space24),
          child: CoveWindowsFluentTheme(
            child: fluent.ContentDialog(
              title: title,
              content: content,
              constraints: constraints ?? CoveDesign.compactDialogConstraints,
              actions: [
                for (final action in actions)
                  CoveDesktopPill(selected:action.tone==CoveButtonTone.filled,
                          onPressed: action.onPressed,
                          child: material.Text(action.label),
                        ),
              ],
            ),
          ),
        ),
        CoveInterfaceStyle.cupertino => CoveCupertinoAlert(
            title: title,
            content: content,
            constraints: constraints,
            actions: [
              for (final action in actions)
                CoveCupertinoAlertAction(
                  primary: action.tone == CoveButtonTone.filled,
                  destructive: action.tone == CoveButtonTone.destructive,
                  onPressed: action.onPressed,
                  child: material.Text(action.label),
                ),
            ],
          ),
        CoveInterfaceStyle.material3 => material.AlertDialog(
          title: title,
          content: content,
          constraints: constraints,
          actions: [
            for (final action in actions)
              CoveButton(
                onPressed: action.onPressed,
                tone: action.tone,
                child: material.Text(action.label),
              ),
          ],
        ),
      };
}
