import 'package:flutter/cupertino.dart';

import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';

class TmdbRailControls extends StatelessWidget {
  const TmdbRailControls({
    super.key,
    required this.source,
    required this.onChanged,
    required this.onMore,
    this.original,
  });
  final CupertinoHomeDataSourceConfiguration source;
  final ValueChanged<CupertinoHomeDataSourceConfiguration> onChanged;
  final VoidCallback onMore;
  final CupertinoHomeDataSourceConfiguration? original;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (source.tmdbQuery.trend)
        CupertinoSlidingSegmentedControl<bool>(
          groupValue: source.tmdbQuery == CupertinoHomeTmdbQuery.dailyTrend,
          children: const {
            true: Text('今日', style: TextStyle(fontSize: 13)),
            false: Text('本周', style: TextStyle(fontSize: 13)),
          },
          onValueChanged: (day) {
            if (day == null) return;
            final base = original ?? source;
            if (base.tmdbQuery == CupertinoHomeTmdbQuery.trending) {
              onChanged(
                day
                    ? base.copyWith(
                        tmdbQuery: CupertinoHomeTmdbQuery.dailyTrend,
                        tmdbMediaType: CupertinoHomeTmdbMediaType.all,
                      )
                    : base,
              );
              return;
            }
            onChanged(
              source.copyWith(
                tmdbQuery: day
                    ? CupertinoHomeTmdbQuery.dailyTrend
                    : CupertinoHomeTmdbQuery.weeklyTrend,
              ),
            );
          },
        ),
      CupertinoButton(
        padding: const EdgeInsets.only(left: 10),
        minimumSize: const Size(44, 34),
        onPressed: onMore,
        child: const Row(
          children: [
            Text('更多', style: TextStyle(fontSize: 14)),
            Icon(CupertinoIcons.chevron_right, size: 15),
          ],
        ),
      ),
    ],
  );
}
