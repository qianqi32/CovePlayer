import 'package:flutter/material.dart';

import '../../player/playback_startup_history.dart';

class StartupHistoryCard extends StatelessWidget {
  const StartupHistoryCard({super.key});
  @override
  Widget build(BuildContext context) {
    final history = PlaybackStartupHistory.shared;
    return ListenableBuilder(
      listenable: history,
      builder: (context, _) {
        final rows = history.items;
        if (rows.isEmpty) return const SizedBox.shrink();
        final peak = rows.fold<int>(
          1,
          (n, row) =>
              (row['t_total'] as int? ?? 0) > n ? row['t_total'] as int : n,
        );
        return Card(
          child: ExpansionTile(
            title: const Text('起播首帧耗时（最近 10 次）'),
            subtitle: Text(
              '最近一次  ${rows.first['engine']} · ${rows.first['t_total']} ms',
            ),
            childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${row['engine']}  ${row['t_total']} ms${row['head_cache'] == true || row['redirect_cache'] == true ? ' · 缓存命中' : ''}${row['detail_prewarm'] == true ? ' · 预载' : ''}",
                      ),
                      const SizedBox(height: 5),
                      LinearProgressIndicator(
                        value: (row['t_total'] as int? ?? 0) / peak,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        [
                          for (final e in const {
                            't_negotiate': '协商',
                            't_engine_init': '初始化',
                            't_redirect': '预解析',
                            't_http_response': '首字节',
                            't_first_frame': '首帧',
                          }.entries)
                            "${e.value} ${row[e.key] ?? '—'}",
                        ].join('  '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              TextButton(onPressed: history.clear, child: const Text('清空记录')),
            ],
          ),
        );
      },
    );
  }
}
