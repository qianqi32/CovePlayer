import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_localizations.dart';
import 'server_icon_catalog.dart';

class CupertinoServerIconAddPackSheet extends StatelessWidget {
  const CupertinoServerIconAddPackSheet({
    super.key,
    required this.controller,
    required this.added,
  });
  final Set<String> added;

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
                const SizedBox(height: 24),
                Text('推荐', style: CoveCupertinoTypography.body(context)),
                for (final pack in ServerIconCatalog.recommendedPacks)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: CoveCupertinoGroupedSurface(
                      child: CupertinoButton(
                        padding: const EdgeInsets.all(13),
                        onPressed: added.contains(pack.url)
                            ? null
                            : () => Navigator.pop(context, pack.url),
                        child: Row(
                          spacing: 12,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: CupertinoColors.systemGrey5.resolveFrom(
                                  context,
                                ),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(9),
                                child: Icon(
                                  CupertinoIcons.cube_box,
                                  color: CupertinoColors.systemGrey,
                                  size: 20,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pack.name,
                                    style: CoveCupertinoTypography.body(
                                      context,
                                    ),
                                  ),
                                  Text(
                                    pack.url,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: CupertinoColors.secondaryLabel
                                          .resolveFrom(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (added.contains(pack.url))
                              const Text('已添加', style: TextStyle(fontSize: 13))
                            else
                              const Icon(
                                CupertinoIcons.chevron_right,
                                size: 16,
                                color: CupertinoColors.systemGrey,
                              ),
                          ],
                        ),
                      ),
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
