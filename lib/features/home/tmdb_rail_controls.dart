import 'package:flutter/cupertino.dart';

import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';

class TmdbRailControls extends StatelessWidget {
  const TmdbRailControls({
    super.key,
    required this.source,
    required this.onChanged,
    required this.onMore,
    this.weeklyQuery = CupertinoHomeTmdbQuery.weeklyTrend,
  });
  final CupertinoHomeDataSourceConfiguration source;
  final ValueChanged<CupertinoHomeDataSourceConfiguration> onChanged;
  final VoidCallback onMore;
  final CupertinoHomeTmdbQuery weeklyQuery;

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
            onChanged(
              source.copyWith(
                tmdbQuery: day
                    ? CupertinoHomeTmdbQuery.dailyTrend
                    : weeklyQuery,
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
