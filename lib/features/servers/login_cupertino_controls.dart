part of 'login_page.dart';
extension _LoginCupertinoControls on _LoginPageState {
  Widget _cupertinoField({
    required String label,
    required TextEditingController controller,
    String? placeholder,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enableSuggestions = true,
    bool autocorrect = true,
    int? maxLength,
    Widget? suffix,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    String? Function(String?)? validator,
  }) => CoveCupertinoFormField(
    label: label,
    controller: controller,
    placeholder: placeholder,
    keyboardType: keyboardType,
    obscureText: obscureText,
    enableSuggestions: enableSuggestions,
    autocorrect: autocorrect,
    enabled: !_busy,
    maxLength: maxLength,
    suffix: suffix,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    validator: validator,
  );

  Widget _cupertinoEditToggle({
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => Padding(
    padding: EdgeInsets.zero,
    child: ConstrainedBox(
      constraints: CoveCupertinoLayout.usesAndroidStyle(context)
          ? const BoxConstraints(minHeight: 48)
          : const BoxConstraints.tightFor(height: 42),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: CoveCupertinoTypography.body(context)),
          ),
          CoveCupertinoSwitch(
            value: value,
            onChanged: _busy ? null : onChanged,
            label: label,
          ),
        ],
      ),
    ),
  );

  Widget _cupertinoCircleAction({
    required String label,
    required Widget child,
    required VoidCallback? onPressed,
  }) => Semantics(
    button: true,
    label: label,
    child: CupertinoButton(
      foregroundColor: CoveCupertinoColors.primaryText(context),
      minimumSize: const Size.square(CoveCupertinoTokens.controlSize),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: CoveCupertinoFloatingSurface(
        shape: BoxShape.circle,
        child: SizedBox.square(
          dimension: CoveCupertinoTokens.controlSize,
          child: Center(child: child),
        ),
      ),
    ),
  );

  Widget _insetTextField(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    String? placeholder,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enableSuggestions = false,
    bool autocorrect = false,
    int? maxLength,
    TextInputAction textInputAction = TextInputAction.next,
    Widget? suffix,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
  }) => CoveCupertinoInsetFieldRow(
    label: label,
    child: CupertinoTextField(
      controller: controller,
      cursorOpacityAnimates: false,
      placeholder: placeholder,
      keyboardType: keyboardType,
      obscureText: obscureText,
      enableIMEPersonalizedLearning: false,
      enableSuggestions: enableSuggestions && autocorrect && !obscureText,
      autocorrect: autocorrect && !obscureText,
      enabled: !_busy,
      maxLength: maxLength,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: null,
      style: CoveCupertinoTypography.settingsTitle(context),
      placeholderStyle: CoveCupertinoInsetFieldRow.placeholderStyle(context),
      suffix: suffix,
    ),
  );

  Widget _insetDivider(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Container(
      height: .5,
      color: CoveCupertinoColors.hairline(context),
    ),
  );

  Widget _cupertinoRouteManagement(BuildContext context) => CupertinoButton(
    padding: const EdgeInsets.symmetric(
      horizontal: CoveCupertinoTokens.groupContentInset,
      vertical: 11,
    ),
    color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    ),
    borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
    onPressed: _busy ? null : _openRoutes,
    child: Row(
      children: [
        const Icon(
          CupertinoIcons.arrow_2_squarepath,
          size: CoveCupertinoTokens.controlIconSize,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text('线路管理'),
                style: CoveCupertinoTypography.body(context),
              ),
              const SizedBox(height: 2),
              Text(
                '${(_editingServer ?? widget.initialServer!).routeName} · 自动发现备用线路',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
        Icon(
          CupertinoIcons.chevron_forward,
          size: 16,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ],
    ),
  );
}
