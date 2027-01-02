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
import 'badge_import_action.dart';
import 'builtin_vector_badges.dart';

class BadgeSettingsPage extends StatelessWidget {
  const BadgeSettingsPage(this.preferences, {super.key, this.url});
  final AppPreferences preferences;
  final String? url;

  static Future<void> add(BuildContext context) async {
    var value = '';
    final address = await showCoveAdaptiveSheet<String>(
      context,
      builder: (sheet) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  CoveCupertinoGlassIconButton(
                    icon: CupertinoIcons.xmark,
                    label: '取消',
                    onPressed: () => Navigator.pop(sheet),
                  ),
                  Expanded(
                    child: Text(
                      '添加徽章包',
                      textAlign: TextAlign.center,
                      style: CoveCupertinoTypography.navigationTitle(sheet),
                    ),
                  ),
                  CoveCupertinoGlassIconButton(
                    icon: CupertinoIcons.plus,
                    label: '添加',
                    onPressed: () {
                      if (value.isNotEmpty) Navigator.pop(sheet, value);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '粘贴徽章包 URL，获取匹配规则并预览效果。',
                style: CoveCupertinoTypography.metadata(sheet),
              ),
              const SizedBox(height: 20),
              CupertinoTextField(
                autofocus: true,
                placeholder: 'https://.../badges.json',
                keyboardType: TextInputType.url,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: CupertinoColors.secondarySystemGroupedBackground
                      .resolveFrom(sheet),
                  borderRadius: BorderRadius.circular(1000),
                ),
                autocorrect: false,
                enableIMEPersonalizedLearning: false,
                enableSuggestions: false,
                onChanged: (v) => value = v.trim(),
                onSubmitted: (v) {
                  if (v.trim().isNotEmpty) Navigator.pop(sheet, v.trim());
                },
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

  Future<void> _rename(BuildContext context, BadgePack pack) async {
    var value = pack.name;
    final name = await prism.showFloatingDialog<String>(
      context: context,
      child: Center(
        child: Builder(
          builder: (dialog) => CoveCupertinoAlert(
            title: const Text('重命名'),
            content: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: CupertinoTextFormFieldRow(
                initialValue: value,
                autofocus: true,
                placeholder: pack.originalName,
                onChanged: (v) => value = v.trim(),
              ),
            ),
            actions: [
              CoveCupertinoAlertAction(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('取消'),
              ),
              CoveCupertinoAlertAction(
                primary: true,
                onPressed: () => Navigator.pop(dialog, value),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
    );
    if (name != null) {
      await BadgeCatalog.shared.update(
        () => pack.customName = name.isEmpty ? null : name,
      );
    }
  }

  static const _samples = [
    (
      'WEB-DL',
      28,
      25,
      '2160p 4K WEB-DL Dolby Vision DV HDR10+ H.265 HEVC Dolby Atmos',
    ),
    ('WEB-DL', 1, 8, '720p WEB-DL H.264 AVC Dolby Digital Plus DDP MKV'),
    (
      'WEB-DL',
      11,
      18,
      '2160p 4K WEB-DL HDR Dolby Atmos Dolby Digital Plus DDP 5.1',
    ),
    (
      'BluRay Remux',
      56,
      62,
      '2160p 4K BluRay Remux Dolby Vision DV TrueHD Atmos MKV 中字 chs',
    ),
  ];

  Widget _sample(BuildContext context, (String, int, int, String) sample) {
    final (title, gb, rate, tags) = sample;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
            context,
          ),
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: CupertinoColors.separator
                  .resolveFrom(context)
                  .withValues(alpha: .12),
              width: .5,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                title,
                style: CoveCupertinoTypography.settingsTitle(context),
              ),
              Text(
                '$gb GB · $rate Mbps',
                style: CoveCupertinoTypography.metadata(context),
              ),
              MediaBadgeStrip(
                source: PlaybackMediaSource(
                  id: 'sample-$gb',
                  label: tags,
                  fileName: tags.replaceAll(' ', '.'),
                  bitrate: rate * 1000000,
                  width: gb == 1 ? 1280 : 3840,
                  height: gb == 1 ? 720 : 2160,
                  videoCodec: gb == 1 ? 'AVC' : 'HEVC',
                  container: tags.contains('MKV') ? 'mkv' : null,
                ),
                fadeTrailing: true,
                fallback: Text(
                  '当前规则未匹配示例片源',
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
                  ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      1,
                      0,
                      0,
                      0,
                      0,
                      1,
                      0,
                      0,
                      0,
                      0,
                      1,
                      0,
                      0,
                      0,
                      0,
                      0,
                      0,
                      0,
                      1,
                      0,
                    ]),
                    child: CoveCupertinoSwitch(
                      value: value,
                      onChanged:
                          catalog.busy ||
                              (label == '随播放控件显示或隐藏' && !ui.playerBadges)
                          ? null
                          : change,
                    ),
                  ),
                ],
              ),
            );
        return CoveCupertinoPage(
          title: pack?.name ?? '媒体徽章',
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
                        title: '内置风格',
                        children: [
                          for (final style in VectorBadgeStyle.values)
                            CoveCupertinoFormAction(
                              '${style.label}${catalog.style == style ? '  ✓' : ''}',
                              onPressed: catalog.busy
                                  ? null
                                  : () => catalog.update(() {
                                      catalog.style = style;
                                      if (style != VectorBadgeStyle.community) {
                                        catalog.enabled = true;
                                      }
                                    }),
                            ),
                          CoveCupertinoFormAction(
                            '导入本地 JSON / ZIP',
                            onPressed: catalog.busy
                                ? null
                                : () => importLocalBadges(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      CoveCupertinoFormSection(
                        title: '显示',
                        children: [
                          toggle(
                            '启用媒体徽章',
                            catalog.enabled,
                            (v) => catalog.update(() => catalog.enabled = v),
                          ),
                          toggle(
                            '在播放器中显示',
                            ui.playerBadges,
                            (v) => preferences.setPlayerUiPreferences(
                              ui.copyWith(playerBadges: v),
                            ),
                          ),
                          toggle(
                            '随播放控件显示或隐藏',
                            ui.badgesFollowControls,
                            (v) => preferences.setPlayerUiPreferences(
                              ui.copyWith(badgesFollowControls: v),
                            ),
                          ),
                          toggle(
                            '在资源卡片中显示',
                            ui.resourceBadges,
                            (v) => preferences.setPlayerUiPreferences(
                              ui.copyWith(resourceBadges: v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        '徽章包',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                      const SizedBox(height: 8),
                      if (catalog.packs.isEmpty)
                        CoveCupertinoFormSection(
                          children: [
                            CoveCupertinoFormAction(
                              '添加徽章包',
                              onPressed: catalog.busy
                                  ? null
                                  : () => add(context),
                            ),
                          ],
                        ),
                      for (final entry in catalog.packs.values)
                        _PackRow(
                          key: ValueKey(entry.url),
                          pack: entry,
                          rename: () => _rename(context, entry),
                          remove: () => _confirmDelete(
                            context,
                            catalog,
                            entry,
                            popAfter: false,
                          ),
                          open: () => Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder: (_) => BadgeSettingsPage(
                                preferences,
                                url: entry.url,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Text(
                        '效果预览',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                      const SizedBox(height: 8),
                      if (catalog.enabled &&
                          (catalog.style != VectorBadgeStyle.community ||
                              catalog.packs.values.any((p) => p.enabled)))
                        for (final sample in _samples) _sample(context, sample)
                      else
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            '选择内置风格或启用徽章包后，即可预览效果。',
                            style: CoveCupertinoTypography.metadata(context),
                          ),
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
                          if (!pack.url.startsWith('local:'))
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

class _PackRow extends StatefulWidget {
  const _PackRow({
    super.key,
    required this.pack,
    required this.rename,
    required this.remove,
    required this.open,
  });
  final BadgePack pack;
  final VoidCallback rename, remove, open;
  @override
  State<_PackRow> createState() => _PackRowState();
}

class _PackRowState extends State<_PackRow> {
  double offset = 0;
  bool dragging = false;
  @override
  Widget build(BuildContext context) {
    final pack = widget.pack;
    final catalog = BadgeCatalog.shared;
    Widget action(
      String label,
      IconData icon,
      Color color,
      VoidCallback onTap, {
      Color foreground = CupertinoColors.white,
    }) => SizedBox(
      width: 76,
      child: CupertinoButton(
        color: color,
        padding: EdgeInsets.zero,
        onPressed: catalog.busy
            ? null
            : () {
                setState(() => offset = 0);
                onTap();
              },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: foreground),
            Text(label, style: TextStyle(fontSize: 12, color: foreground)),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(20),
        child: GestureDetector(
          onHorizontalDragUpdate: (d) => setState(() {
            dragging = true;
            offset = (offset + d.delta.dx).clamp(-160, 0);
          }),
          onHorizontalDragEnd: (d) => setState(() {
            dragging = false;
            offset = d.velocity.pixelsPerSecond.dx.abs() > 250
                ? (d.velocity.pixelsPerSecond.dx < 0 ? -160 : 0)
                : (offset < -80 ? -160 : 0);
          }),
          onHorizontalDragCancel: () => setState(() {
            dragging = false;
            offset = 0;
          }),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: offset),
            duration: dragging
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, x, _) => Stack(
              children: [
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: -160 - x,
                  child: Row(
                    spacing: 4,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      action(
                        '重命名',
                        CupertinoIcons.pencil,
                        CoveCupertinoColors.controlAccent(context),
                        widget.rename,
                        foreground: prism.ColorScheme.of(context).onPrimary,
                      ),
                      action(
                        '删除',
                        CupertinoIcons.trash,
                        CupertinoColors.systemRed,
                        widget.remove,
                      ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: Offset(x, 0),
                  child: CoveCupertinoGroupedSurface(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => offset == 0
                          ? widget.open()
                          : setState(() => offset = 0),
                      onLongPress: catalog.busy || pack.url.startsWith('local:')
                          ? null
                          : () => catalog.refresh(pack.url),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Text(
                                    pack.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        CoveCupertinoTypography.settingsTitle(
                                          context,
                                        ),
                                  ),
                                  Text(
                                    pack.url,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: CoveCupertinoTypography.metadata(
                                      context,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: catalog.busy
                                  ? null
                                  : () => catalog.update(
                                      () => pack.enabled = !pack.enabled,
                                    ),
                              child: Icon(
                                pack.enabled
                                    ? CupertinoIcons.check_mark
                                    : CupertinoIcons.circle,
                                semanticLabel: pack.enabled ? '停用' : '启用',
                                color: pack.enabled
                                    ? CoveCupertinoColors.controlAccent(context)
                                    : CupertinoColors.systemGrey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
