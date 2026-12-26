import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Theme;

import '../../app/cove_cupertino_design.dart';
import '../servers/server.dart';
import '../library/media_item.dart';
import '../player/watch_stats.dart';
import 'cupertino_home_components.dart';

class WatchCalendar extends StatefulWidget {
  const WatchCalendar({super.key, required this.servers, required this.onOpen});
  final List<Server> servers;
  final void Function(Server, MediaItem) onOpen;
  @override
  State<WatchCalendar> createState() => _WatchCalendarState();
}

class _WatchCalendarState extends State<WatchCalendar> {
  DateTime day = DateTime.now();
  int range = 1;
  late Set<String> _serverIds;
  late Future<List<WatchDayEntry>> records;
  late final StreamSubscription<String> _changes;

  @override
  void initState() {
    super.initState();
    _serverIds = widget.servers.map((s) => s.id).toSet();
    records = WatchDayEntry.load(_serverIds);
    _changes = WatchRecorder.changes.listen((id) {
      if (_serverIds.contains(id)) {
        setState(() {
          records = WatchDayEntry.load(_serverIds);
        });
      }
    });
  }

  @override
  void didUpdateWidget(WatchCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = widget.servers.map((s) => s.id).toSet();
    if (!setEquals(ids, _serverIds)) {
      _serverIds = ids;
      records = WatchDayEntry.load(ids);
    }
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  String time(int ms) {
    final d = Duration(milliseconds: ms);
    return d.inHours > 0
        ? '${d.inHours}小时 ${d.inMinutes % 60}分'
        : d.inMinutes > 0
        ? '${d.inMinutes}分钟'
        : '${d.inSeconds}秒';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: records,
    builder: (context, snapshot) {
      if (snapshot.hasError) return const Text('本地观影统计读取失败');
      if (!snapshot.hasData) return const CupertinoActivityIndicator();
      final servers = {for (final s in widget.servers) s.id: s};
      final entries = snapshot.data!.where(
        (e) => servers.containsKey(e.server),
      );
      final today = DateTime.now();
      final start = DateTime(day.year, day.month);
      final tint = Theme.of(context).colorScheme.primary;
      final totals = <String, int>{};
      final movies = <Object>{}, series = <Object>{}, episodes = <Object>{};
      int total = 0;
      for (final e in entries) {
        totals.update(e.day, (v) => v + e.ms, ifAbsent: () => e.ms);
        if (range == 0 && e.day != watchDay(today) ||
            range == 1 && !e.day.startsWith(watchDay(today).substring(0, 7))) {
          continue;
        }
        total += e.ms;
        if (e.item.type == 'Movie') movies.add((e.server, e.item.id));
        if (e.item.type == 'Episode') {
          series.add((
            e.server,
            e.item.seriesId ?? e.item.seriesName ?? e.item.id,
          ));
          episodes.add((e.server, e.item.id));
        }
      }
      final bars = [
        for (var i = 6; i >= 0; i--)
          totals[watchDay(DateTime(today.year, today.month, today.day - i))] ??
              0,
      ];
      final peak = bars.fold(1, (v, e) => e > v ? e : v);
      final details = entries.where((e) => e.day == watchDay(day));
      return CoveCupertinoGroupedSurface(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '观影回顾',
                style: CoveCupertinoTypography.sectionTitle(context),
              ),
              const SizedBox(height: 12),
              prism.SegmentedControl<int>(
                value: range,
                segments: const [(0, '今日'), (1, '本月'), (2, '全部')],
                onChanged: (value) => setState(() => range = value),
              ),
              const SizedBox(height: 16),
              Text(
                time(total),
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('电影 ${movies.length} 部'),
                  Text('剧集 ${series.length} 部'),
                  Text('观看 ${episodes.length} 集'),
                ],
              ),
              const SizedBox(height: 20),
              const Text('最近 7 天'),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, v) in bars.indexed)
                    Expanded(
                      child: Column(
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              time(v),
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                          Container(
                            width: 14,
                            height: 2 + 50 * v / peak,
                            decoration: BoxDecoration(
                              color: tint.withValues(alpha: v == 0 ? .12 : 1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          Text(
                            '${DateTime(today.year, today.month, today.day - 6 + i).day}日',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              Row(
                children: [
                  for (final sign in [-1, 1]) ...[
                    if (sign == 1)
                      Expanded(
                        child: Center(
                          child: Text('${day.year} 年 ${day.month} 月'),
                        ),
                      ),
                    CupertinoButton(
                      onPressed: () => setState(
                        () => day = DateTime(day.year, day.month + sign),
                      ),
                      child: Icon(
                        sign < 0
                            ? CupertinoIcons.chevron_left
                            : CupertinoIcons.chevron_right,
                      ),
                    ),
                  ],
                ],
              ),
              GridView.count(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 7,
                children: [
                  for (final w in '一二三四五六日'.split('')) Center(child: Text(w)),
                  for (var i = 1; i < start.weekday; i++)
                    const SizedBox.shrink(),
                  for (
                    var d = 1;
                    d <= DateTime(day.year, day.month + 1, 0).day;
                    d++
                  )
                    Builder(
                      builder: (context) {
                        final date = DateTime(day.year, day.month, d);
                        final ms = totals[watchDay(date)] ?? 0;
                        return CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: () => setState(() => day = date),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: tint.withValues(
                                alpha: d == day.day
                                    ? 1
                                    : ms == 0
                                    ? 0
                                    : .12 + .45 * (ms / 7200000).clamp(0, 1),
                              ),
                            ),
                            child: Center(
                              child: Text(
                                '$d',
                                style: TextStyle(
                                  color: d == day.day
                                      ? CupertinoColors.white
                                      : CupertinoColors.label.resolveFrom(
                                          context,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              Text(
                '${day.month} 月 ${day.day} 日 · ${time(totals[watchDay(day)] ?? 0)}',
              ),
              for (final e in details)
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  onPressed: () => widget.onOpen(servers[e.server]!, e.item),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        height: 64,
                        child: CoveCupertinoMediaImage(
                          server: servers[e.server]!,
                          item: e.item,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${time(e.ms)} · ${e.duration > 0 ? "${(100 * e.position / e.duration).clamp(0, 100).round()}%" : time(e.position)}',
                              style: TextStyle(
                                fontSize: 13,
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
