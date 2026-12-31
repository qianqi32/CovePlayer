import 'package:flutter/material.dart';

import '../../app/cove_design_system.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../servers/session_controller.dart';

List<Widget> externalSearchTiles(
  BuildContext context,
  AppPreferences prefs,
  SessionController session,
) {
  final ui = prefs.playerUiPreferences;
  final ids = ui.externalSearchServerIds;
  return [
    CoveSettingsTile(
      icon: Icons.dns_outlined,
      title: '跨服找源范围',
      subtitle: '按优先级查询参与聚合的非私密服务器',
      value: ids.isEmpty ? '全部' : '${ids.length} 个',
      onTap: () async {
        final servers = {
          for (final s in session.servers)
            if (!s.isPrivate && s.includeInAggregation) s.id: s,
        };
        final order = {
          ...ids.where(servers.containsKey),
          ...servers.keys,
        }.toList();
        final selected = ids.isEmpty ? order.toSet() : ids.toSet();
        final result = await showCoveDialog<List<String>>(
          context,
          builder: (ctx) => StatefulBuilder(
            builder: (context, update) => CoveDialog(
              title: const Text('跨服找源范围'),
              content: SizedBox(
                width: 420,
                height: 320,
                child: order.isEmpty
                    ? const Center(child: Text('暂无参与聚合的服务器'))
                    : ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        itemCount: order.length,
                        onReorderItem: (from, to) => update(
                          () => order.insert(to, order.removeAt(from)),
                        ),
                        itemBuilder: (context, i) {
                          final id = order[i];
                          return CheckboxListTile(
                            key: ValueKey(id),
                            value: selected.contains(id),
                            title: Text(servers[id]!.displayName),
                            secondary: ReorderableDragStartListener(
                              index: i,
                              child: const Icon(Icons.drag_handle),
                            ),
                            onChanged: (v) => update(() {
                              if (v == true) {
                                selected.add(id);
                              } else {
                                selected.remove(id);
                              }
                            }),
                          );
                        },
                      ),
              ),
              actions: [
                CoveDialogAction(
                  label: '全部服务器',
                  onPressed: () => Navigator.pop(ctx, <String>[]),
                ),
                CoveDialogAction(
                  label: '取消',
                  onPressed: () => Navigator.pop(ctx),
                ),
                if (order.any(selected.contains))
                  CoveDialogAction(
                    label: '保存',
                    onPressed: () => Navigator.pop(
                      ctx,
                      order.where(selected.contains).toList(),
                    ),
                  ),
              ],
            ),
          ),
        );
        if (result != null) {
          await prefs.setPlayerUiPreferences(
            prefs.playerUiPreferences.copyWith(externalSearchServerIds: result),
          );
        }
      },
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.manage_search,
      title: '最大搜源服务器数',
      value: ui.externalSearchMaxServers,
      choices: [
        for (final n in [0, 2, 3, 5, 8])
          CoveSettingsChoice(value: n, label: n == 0 ? '不限' : '$n'),
      ],
      onSelected: (n) => prefs.setPlayerUiPreferences(
        prefs.playerUiPreferences.copyWith(externalSearchMaxServers: n),
      ),
    ),
  ];
}
