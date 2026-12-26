import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';

class CupertinoServerIconAddPackSheet extends StatelessWidget {
  const CupertinoServerIconAddPackSheet({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  context.l10n.text('添加图标包'),
                  style: CoveCupertinoTypography.sectionTitle(context),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: CupertinoButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      context.l10n.text('取消'),
                      style: TextStyle(
                        color: CupertinoColors.secondaryLabel.resolveFrom(
                          context,
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: CupertinoButton(
                    onPressed: () =>
                        Navigator.pop(context, controller.text.trim()),
                    child: Text(
                      context.l10n.text('添加'),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              children: [
                Text(
                  context.l10n.text('图标包地址'),
                  style: CoveCupertinoTypography.body(context),
                ),
                const SizedBox(height: 10),
                CoveCupertinoGroupedSurface(
                  child: CupertinoTextField(
                    controller: controller,
                    cursorOpacityAnimates: false,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    clearButtonMode: OverlayVisibilityMode.editing,
                    placeholder: context.l10n.text('输入图标包 JSON 地址'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    enableIMEPersonalizedLearning: false,
                    enableSuggestions: false,
                    decoration: null,
                    onSubmitted: (value) =>
                        Navigator.pop(context, value.trim()),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
