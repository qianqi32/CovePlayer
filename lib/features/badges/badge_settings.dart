import 'package:prism_ui/prism_ui.dart' as prism;

import '../../ui/cove_cupertino_switch.dart';

import 'package:flutter/cupertino.dart';

import '../../app/cove_cupertino_design.dart';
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
        Widget group(List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: CoveCupertinoGroupedSurface(
            child: Column(
              children: [
                for (final (index, child) in children.indexed) ...[
                  if (index != 0)
                    Container(
                      height: .5,
                      margin: const EdgeInsets.only(left: 16),
                      color: CoveCupertinoColors.hairline(context),
                    ),
                  child,
                ],
              ],
            ),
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
                    group([
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              '徽章实时预览',
                              style: CoveCupertinoTypography.settingsTitle(
                                context,
                              ),
                            ),
                            const SizedBox(height: 12),
                            MediaBadgeStrip(
                              source: const PlaybackMediaSource(
                                id: 'badge-preview',
                                label: '4K Dolby Vision HDR10+ HEVC 10bit Dolby Atmos 7.1 WEB-DL 中字 MKV',
                                fileName: 'Example.2160p.DV.HDR10+.HEVC.Atmos.7.1.WEB-DL.chs.mkv',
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
                                        catalog.packs.values.any(
                                          (p) => p.enabled,
                                        )
                                    ? '当前规则未匹配示例片源'
                                    : '启用并选择徽章包后即可预览效果',
                                style: CoveCupertinoTypography.metadata(
                                  context,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                    if (catalog.error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          catalog.error!,
                          style: TextStyle(
                            color: CupertinoColors.systemRed.resolveFrom(
                              context,
                            ),
                          ),
                        ),
                      ),
                    if (pack == null) ...[
                      group([
                        toggle(
                          '启用媒体徽章',
                          catalog.enabled,
                          (v) => catalog.update(() => catalog.enabled = v),
                        ),
                      ]),
                      group([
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
                      ]),
                      if (catalog.enabled && catalog.packs.isEmpty)
                        group([
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text('尚未添加徽章包。请选择推荐包或添加自己的订阅。'),
                                const SizedBox(height: 14),
                                CupertinoButton.filled(
                                  onPressed: catalog.busy
                                      ? null
                                      : () => catalog.refresh(
                                          BadgeCatalog.defaultUrl,
                                        ),
                                  child: const Text('一键添加 EplayerX 推荐包'),
                                ),
                                CupertinoButton(
                                  onPressed: catalog.busy
                                      ? null
                                      : () => add(context),
                                  child: const Text('粘贴自定义 URL'),
                                ),
                              ],
                            ),
                          ),
                        ])
                      else if (catalog.packs.isNotEmpty)
                        group([
                          for (final entry in catalog.packs.values)
                            CupertinoListTile(
                              title: Text(entry.name),
                              subtitle: Text(
                                '${entry.groups.length} 组 · ${entry.count} 条规则',
                              ),
                              leading: Icon(
                                entry.enabled
                                    ? CupertinoIcons.check_mark_circled_solid
                                    : CupertinoIcons.circle,
                              ),
                              trailing: const CupertinoListTileChevron(),
                              onTap: () => Navigator.of(context).push(
                                CupertinoPageRoute<void>(
                                  builder: (_) => BadgeSettingsPage(
                                    preferences,
                                    url: entry.url,
                                  ),
                                ),
                              ),
                            ),
                          if (!catalog.packs.containsKey(
                            BadgeCatalog.defaultUrl,
                          ))
                            CupertinoButton(
                              onPressed: catalog.busy
                                  ? null
                                  : () => catalog.refresh(
                                      BadgeCatalog.defaultUrl,
                                    ),
                              child: const Text('添加 EplayerX 推荐包'),
                            ),
                          CupertinoButton(
                            onPressed: catalog.busy
                                ? null
                                : () => BadgeSettingsPage.add(context),
                            child: const Text('添加订阅'),
                          ),
                        ]),
                    ] else ...[
                      group([
                        toggle(
                          '启用此包',
                          pack.enabled,
                          (v) => catalog.update(() => pack.enabled = v),
                        ),
                        CupertinoButton(
                          onPressed: catalog.busy
                              ? null
                              : () => catalog.refresh(pack.url),
                          child: const Text('刷新订阅'),
                        ),
                      ]),
                      group([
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
                      ]),
                      CupertinoButton(
                        onPressed: catalog.busy
                            ? null
                            : () async {
                                await catalog.update(
                                  () => catalog.packs.remove(pack.url),
                                );
                                if (context.mounted && catalog.error == null) {
                                  Navigator.pop(context);
                                }
                              },
                        child: Text(
                          '删除订阅',
                          style: TextStyle(
                            color: CupertinoColors.systemRed.resolveFrom(
                              context,
                            ),
                          ),
                        ),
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
