import 'package:prism_ui/prism_ui.dart' as prism;

import '../../ui/cove_cupertino_switch.dart';

import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_modal.dart';
import '../../core/storage/app_preferences.dart';
import '../home/cupertino_home_components.dart';
import '../library/playback_media_source.dart';
import 'badge_catalog.dart';
import 'badge_svg.dart';

class BadgeSettingsPage extends StatelessWidget {
  const BadgeSettingsPage(this.preferences, {super.key, this.url});
  final AppPreferences preferences;
  final String? url;

  static Future<void> add(BuildContext context) async {
    var value = '';
    final address = await prism.showFloatingDialog<String>(
      context: context,
      child: Center(
        child: Builder(
          builder: (context) => CoveCupertinoAlert(
            title: const Text('添加徽章包'),
            content: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: CupertinoTextField(
                autofocus: true,
                placeholder: 'https://…/badges.json',
                keyboardType: TextInputType.url,
                autocorrect: false,
                enableIMEPersonalizedLearning: false,
                enableSuggestions: false,
                onChanged: (v) => value = v.trim(),
              ),
            ),
            actions: [
              CoveCupertinoAlertAction(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
              CoveCupertinoAlertAction(
                primary: true,
                onPressed: () => Navigator.pop(context, value),
                child: const Text('添加'),
              ),
            ],
          ),
        ),
      ),
    );
    if (address != null && address.isNotEmpty) {
      await BadgeCatalog.shared.refresh(address);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    BadgeCatalog catalog,
    BadgePack pack, {
    required bool popAfter,
  }) async {
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: '删除“${pack.name}”？',
      message: '将移除此徽章包订阅及本地缓存规则。',
      confirmLabel: '删除',
      destructive: true,
      onConfirm: () async {
        await catalog.update(() => catalog.packs.remove(pack.url));
        if (catalog.packs.containsKey(pack.url)) {
          throw StateError(catalog.error ?? '徽章包仍在使用中');
        }
      },
      failureMessage: '删除失败，请重试',
    );
    if (confirmed && popAfter && context.mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _showPackActions(
    BuildContext context,
    BadgeCatalog catalog,
    BadgePack pack,
  ) async {
    final action = await showCoveActionSheet<String>(
      context: context,
      builder: (sheet) => CoveActionSheet(
        title: Text(pack.name),
        actions: [
          CoveSheetAction(
            onPressed: () => Navigator.pop(sheet, 'toggle'),
            child: Text(pack.enabled ? '停用' : '启用'),
          ),
          CoveSheetAction(
            onPressed: () => Navigator.pop(sheet, 'refresh'),
            child: const Text('刷新订阅'),
          ),
          CoveSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheet, 'delete'),
            child: const Text('删除徽章包'),
          ),
        ],
        cancelButton: CoveSheetAction(
          onPressed: () => Navigator.pop(sheet),
          child: const Text('取消'),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'toggle':
        await catalog.update(() => pack.enabled = !pack.enabled);
      case 'refresh':
        await catalog.refresh(pack.url);
      case 'delete':
        await _confirmDelete(context, catalog, pack, popAfter: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = BadgeCatalog.shared;
    catalog.ready;
    return ListenableBuilder(
      listenable: Listenable.merge([catalog, preferences]),
      builder: (context, _) {
        final ui = preferences.playerUiPreferences;
        final pack = catalog.packs[url];
        Widget toggle(String label, bool value, ValueChanged<bool> change) =>
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: CoveCupertinoTypography.settingsTitle(context),
                    ),
                  ),
                  CoveCupertinoSwitch(
                    value: value,
                    onChanged: catalog.busy ? null : change,
                  ),
                ],
              ),
            );
        return CoveCupertinoPage(
          title: pack?.name ?? '徽章',
          role: CoveCupertinoPageRole.standard,
          trailing: catalog.busy
              ? const CupertinoActivityIndicator()
              : url == null
              ? CoveCupertinoGlassIconButton(
                  icon: CupertinoIcons.add,
                  label: '添加徽章包',
                  onPressed: () => BadgeSettingsPage.add(context),
                )
              : null,
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CoveCupertinoFormSection(
                      title: '预览',
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: MediaBadgeStrip(
                            source: const PlaybackMediaSource(
                              id: 'badge-preview',
                              label:
                                  '4K Dolby Vision HDR10+ HEVC 10bit Dolby Atmos 7.1 WEB-DL 中字 MKV',
                              fileName:
                                  'Example.2160p.DV.HDR10+.HEVC.Atmos.7.1.WEB-DL.chs.mkv',
                              width: 3840,
                              height: 2160,
                              videoCodec: 'HEVC',
                              videoRange: 'Dolby Vision HDR10+',
                              videoBitDepth: 10,
                              container: 'mkv',
                              videoFrameRate: 24,
                              bitrate: 18000000,
                            ),
                            wrap: true,
                            fallback: Text(
                              catalog.enabled &&
                                      catalog.packs.values.any((p) => p.enabled)
                                  ? '当前规则未匹配示例片源'
                                  : '启用并添加徽章包后即可预览效果',
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (catalog.error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: ShapeDecoration(
                          color: CupertinoColors.systemRed
                              .resolveFrom(context)
                              .withValues(alpha: .10),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          catalog.error!,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: CupertinoColors.systemRed.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (pack == null) ...[
                      CoveCupertinoFormSection(
                        title: '显示',
                        children: [
                          toggle(
                            '启用媒体徽章',
                            catalog.enabled,
                            (v) => catalog.update(() => catalog.enabled = v),
                          ),
                          toggle(
                            '资源页显示徽章',
                            ui.resourceBadges,
                            (v) => preferences.setPlayerUiPreferences(
                              ui.copyWith(resourceBadges: v),
                            ),
                          ),
                          toggle(
                            '播放器显示徽章',
                            ui.playerBadges,
                            (v) => preferences.setPlayerUiPreferences(
                              ui.copyWith(playerBadges: v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      if (catalog.packs.isEmpty)
                        CoveCupertinoFormSection(
                          title: '徽章包',
                          footer: '输入兼容的徽章规则 JSON 订阅地址，所有订阅均可随时删除。',
                          children: [
                            CoveCupertinoFormAction(
                              '添加徽章包',
                              busy: catalog.busy,
                              onPressed: catalog.busy
                                  ? null
                                  : () => add(context),
                            ),
                          ],
                        )
                      else
                        CoveCupertinoFormSection(
                          title: '徽章包（${catalog.packs.length}）',
                          children: [
                            for (final entry in catalog.packs.values)
                              CupertinoListTile(
                                title: Text(entry.name),
                                subtitle: Text(
                                  '${entry.enabled ? '已启用' : '已停用'} · ${entry.groups.length} 组 · ${entry.count} 条规则',
                                ),
                                leading: Icon(
                                  entry.enabled
                                      ? CupertinoIcons.check_mark_circled_solid
                                      : CupertinoIcons.circle,
                                  color: entry.enabled
                                      ? CupertinoColors.systemGreen.resolveFrom(
                                          context,
                                        )
                                      : CupertinoColors.tertiaryLabel
                                            .resolveFrom(context),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CupertinoButton(
                                      padding: const EdgeInsets.all(6),
                                      minimumSize: const Size.square(32),
                                      onPressed: catalog.busy
                                          ? null
                                          : () => _showPackActions(
                                              context,
                                              catalog,
                                              entry,
                                            ),
                                      child: Icon(
                                        CupertinoIcons.ellipsis,
                                        size: 18,
                                        color: CupertinoColors.secondaryLabel
                                            .resolveFrom(context),
                                        semanticLabel: '管理徽章包',
                                      ),
                                    ),
                                    const CupertinoListTileChevron(),
                                  ],
                                ),
                                onTap: () => Navigator.of(context).push(
                                  CupertinoPageRoute<void>(
                                    builder: (_) => BadgeSettingsPage(
                                      preferences,
                                      url: entry.url,
                                    ),
                                  ),
                                ),
                              ),
                            CoveCupertinoFormAction(
                              '添加徽章包',
                              onPressed: catalog.busy
                                  ? null
                                  : () => add(context),
                            ),
                          ],
                        ),
                    ] else ...[
                      CoveCupertinoFormSection(
                        title: '管理',
                        children: [
                          toggle(
                            '启用此包',
                            pack.enabled,
                            (v) => catalog.update(() => pack.enabled = v),
                          ),
                          CoveCupertinoFormAction(
                            '刷新订阅',
                            busy: catalog.busy,
                            onPressed: catalog.busy
                                ? null
                                : () => catalog.refresh(pack.url),
                          ),
                          CoveCupertinoFormAction(
                            '删除徽章包',
                            destructive: true,
                            onPressed: catalog.busy
                                ? null
                                : () => _confirmDelete(
                                    context,
                                    catalog,
                                    pack,
                                    popAfter: true,
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      CoveCupertinoFormSection(
                        title: '规则分组（${pack.groups.length}）',
                        children: [
                          for (final g in pack.groups.values)
                            toggle(
                              g.name,
                              !pack.disabled.contains(g.id),
                              (v) => catalog.update(() {
                                if (v) {
                                  pack.disabled.remove(g.id);
                                } else {
                                  pack.disabled.add(g.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
