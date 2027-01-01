import '../../app/cove_modal.dart';
import '../../app/cove_cupertino_design.dart';
import '../../ui/cove_cupertino_switch.dart';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/storage/app_preferences.dart';
import '../../ui/cove_player_icons.dart';

Widget playerToolIcon(
  PlayerTool tool, {
  double? size,
  Color? color,
  double speed = 1,
  bool danmakuVisible = true,
}) {
  final glyph = switch (tool) {
    PlayerTool.pip => CovePlayerGlyph.pip,
    PlayerTool.danmaku => CovePlayerGlyph.danmaku,
    PlayerTool.rotate => CovePlayerGlyph.rotate,
    PlayerTool.next => CovePlayerGlyph.next,
    PlayerTool.audio => CovePlayerGlyph.audio,
    PlayerTool.tracks => CovePlayerGlyph.subtitles,
    PlayerTool.sources => CovePlayerGlyph.sources,
    PlayerTool.engine => CovePlayerGlyph.engine,
    PlayerTool.info => CovePlayerGlyph.info,
    PlayerTool.timer => CovePlayerGlyph.timer,
    PlayerTool.skip => CovePlayerGlyph.forward,
    PlayerTool.queue => CovePlayerGlyph.queue,
    PlayerTool.speed => null,
  };
  if (glyph == null) return CovePlayerSpeed(speed, color: color);
  return CovePlayerIcon(
    glyph,
    size: size,
    color: color,
    enabled: tool != PlayerTool.danmaku || danmakuVisible,
  );
}

class PlayerToolbarEditor extends StatelessWidget {
  const PlayerToolbarEditor({super.key, required this.preferences});
  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preferences,
    builder: (context, _) {
      final settings = preferences.playerUiPreferences;
      final top = settings.topTools;
      final bottom = settings.bottomTools;
      final hidden = PlayerTool.values
          .where((tool) => !top.contains(tool) && !bottom.contains(tool))
          .toList();
      final save = preferences.setPlayerUiPreferences;
      void move(PlayerTool tool, int section, [int? index]) {
        final upper = [...top]..remove(tool);
        final lower = [...bottom]..remove(tool);
        if (section != 2) {
          final target = section == 0 ? upper : lower;
          target.insert(index ?? target.length, tool);
        }
        save(settings.copyWith(topTools: upper, bottomTools: lower));
      }

      Widget strip(List<PlayerTool> tools) => Flexible(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final tool in tools)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: settings.toolLabels && tool != PlayerTool.speed
                      ? Text(
                          tool.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        )
                      : playerToolIcon(tool, size: 17, color: Colors.white),
                ),
            ],
          ),
        ),
      );
      const sections = ['顶部工具栏', '底部工具栏', '隐藏'];
      final groups = [top, bottom, hidden];
      return CupertinoPageScaffold(
        backgroundColor: CupertinoColors.systemGroupedBackground.resolveFrom(
          context,
        ),
        navigationBar: CoveCupertinoNavigationBar(
          middle: const Text('播放器布局'),
          trailing: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: () => save(
              settings.copyWith(
                topTools: PlayerUiPreferences.defaultTop,
                bottomTools: PlayerUiPreferences.defaultBottom,
                toolLabels: false,
              ),
            ),
            child: const Text('恢复默认', style: TextStyle(fontSize: 14)),
          ),
        ),
        child: SafeArea(
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                if (MediaQuery.sizeOf(context).height > 480)
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    padding: const EdgeInsets.all(14),
                    decoration: ShapeDecoration(
                      color: const Color(0xff202431),
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const CovePlayerIcon(
                              CovePlayerGlyph.back,
                              color: Colors.white,
                              size: 17,
                            ),
                            const SizedBox(width: 12),
                            strip(top),
                            const CovePlayerIcon(
                              CovePlayerGlyph.more,
                              color: Colors.white,
                            ),
                          ],
                        ),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            CovePlayerIcon(
                              CovePlayerGlyph.unlocked,
                              color: Colors.white,
                              size: 17,
                            ),
                            CovePlayerIcon(
                              CovePlayerGlyph.aspect,
                              color: Colors.white,
                              size: 17,
                            ),
                          ],
                        ),
                        const Divider(color: Colors.white38),
                        Row(
                          children: [
                            const CovePlayerIcon(
                              CovePlayerGlyph.previous,
                              color: Colors.white,
                              size: 17,
                            ),
                            const CovePlayerIcon(
                              CovePlayerGlyph.play,
                              color: Colors.white,
                              size: 20,
                            ),
                            const CovePlayerIcon(
                              CovePlayerGlyph.next,
                              color: Colors.white,
                              size: 17,
                            ),
                            const SizedBox(width: 12),
                            strip(bottom),
                          ],
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      CupertinoListTile(
                        title: const Text('显示文字按钮'),
                        trailing: CoveCupertinoSwitch(
                          value: settings.toolLabels,
                          onChanged: (value) =>
                              save(settings.copyWith(toolLabels: value)),
                        ),
                      ),
                      const Text('触屏播放时生效。拖动调整顺序，点按按钮更换位置。不可用的功能会自动隐藏。'),
                      for (
                        var section = 0;
                        section < groups.length;
                        section++
                      ) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 20, bottom: 6),
                          child: Text(
                            sections[section],
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        Material(
                          color: CupertinoColors
                              .secondarySystemGroupedBackground
                              .resolveFrom(context),
                          borderRadius: BorderRadius.circular(14),
                          clipBehavior: Clip.antiAlias,
                          child: ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            itemCount: groups[section].length,
                            onReorderItem: (from, to) =>
                                move(groups[section][from], section, to),
                            itemBuilder: (context, index) {
                              final tool = groups[section][index];
                              return ListTile(
                                key: ValueKey(tool),
                                leading: SizedBox(
                                  width: 32,
                                  child: Center(
                                    child: playerToolIcon(tool, size: 21),
                                  ),
                                ),
                                title: Text(tool.label),
                                trailing: section == 2
                                    ? const Icon(Icons.add)
                                    : ReorderableDragStartListener(
                                        index: index,
                                        child: const Icon(Icons.drag_handle),
                                      ),
                                onTap: () async {
                                  final selected =
                                      await showCoveActionSheet<int>(
                                        context: context,
                                        builder: (sheet) => CoveActionSheet(
                                          title: Text(tool.label),
                                          actions: [
                                            for (
                                              var target = 0;
                                              target < 3;
                                              target++
                                            )
                                              if (section != target)
                                                CoveSheetAction(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        sheet,
                                                        target,
                                                      ),
                                                  child: Text(sections[target]),
                                                ),
                                          ],
                                          cancelButton: CoveSheetAction(
                                            onPressed: () =>
                                                Navigator.pop(sheet),
                                            child: const Text('取消'),
                                          ),
                                        ),
                                      );
                                  if (selected != null && context.mounted) {
                                    move(tool, selected);
                                  }
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
