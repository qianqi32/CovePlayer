part of '../cove_fluent.dart';

class CoveDesktopDialog extends StatelessWidget {
  const CoveDesktopDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.constraints,
  });
  final Widget? title, content;
  final List<Widget>? actions;
  final BoxConstraints? constraints;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: CoveDesktopPanel(
        radius: 22,
        constraints: constraints ?? const BoxConstraints(maxWidth: 460),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            if (title != null)
              Row(
                children: [
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: Theme.of(context).textTheme.titleLarge,
                      child: title!,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            if (content != null) Flexible(child: content!),
            if (actions?.isNotEmpty == true)
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 6,
                children: actions!,
              ),
          ],
        ),
      ),
    ),
  );
}

class CoveDesktopPage extends StatelessWidget {
  const CoveDesktopPage({
    super.key,
    required this.title,
    required this.actions,
    required this.child,
  });
  final String title;
  final List<Widget> actions;
  final Widget child;
  @override
  Widget build(BuildContext context) => CoveWindowsFluentTheme(
    child: Material(
      color: CoveWindowsFluentTokens.pageBackground(
        Theme.of(context).brightness,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 68, 18, 12),
            child: Row(
              children: [
                if (Navigator.canPop(context)) const BackButton(),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    ),
  );
}

InputDecoration desktopInputDecoration(
  BuildContext context,
  String? hint,
  Widget? prefix,
  Widget? suffix,
) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    prefixIcon: prefix,
    suffixIcon: suffix,
    filled: true,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    constraints: const BoxConstraints(minHeight: 40),
    fillColor: dark ? const Color(0x12ffffff) : const Color(0x0e000000),
    border: border,
    enabledBorder: border,
    disabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: dark ? Colors.white24 : Colors.black26),
    ),
  );
}

class CoveDesktopField extends StatefulWidget {
  const CoveDesktopField({super.key, required this.child});
  final Widget child;
  @override
  State<CoveDesktopField> createState() => _DesktopFieldState();
}

class _DesktopFieldState extends State<CoveDesktopField> {
  bool focused = false;
  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onFocusChange: (value) => setState(() => focused = value),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          if (focused)
            BoxShadow(color: desktopSoftFill(context), blurRadius: 9),
        ],
      ),
      child: widget.child,
    ),
  );
}
