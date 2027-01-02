import 'package:flutter/cupertino.dart';

import '../../core/storage/app_preferences.dart';
import '../library/tmdb_api.dart';

extension CalendarSources on CupertinoHomeComponentConfiguration {
  List<CupertinoHomeDataSourceConfiguration> get calendarDays {
    if (!view.isCategory ||
        categories.isEmpty ||
        !categories.every(
          (c) =>
              c.source.provider == CupertinoHomeDataProvider.tmdb &&
              c.source.tmdbQuery == CupertinoHomeTmdbQuery.animationDay,
        )) {
      return const [];
    }
    final today = tmdbToday().weekday;
    int offset(CupertinoHomeDataSourceConfiguration s) =>
        (tmdbWeekday(s.filterId) - today) % 7;
    return categories.map((c) => c.source).toList()
      ..sort((a, b) => offset(a).compareTo(offset(b)));
  }
}

class TmdbCalendarRail extends StatelessWidget {
  const TmdbCalendarRail({
    super.key,
    required this.days,
    required this.selected,
    required this.onChanged,
  });
  final List<CupertinoHomeDataSourceConfiguration> days;
  final CupertinoHomeDataSourceConfiguration selected;
  final ValueChanged<CupertinoHomeDataSourceConfiguration> onChanged;

  @override
  Widget build(BuildContext context) {
    final today = tmdbToday().weekday;
    String label(int day) {
      final week = '周${'一二三四五六日'[day - 1]}';
      return switch ((day - today) % 7) {
        0 => '今天（$week）',
        1 => '明天',
        _ => week,
      };
    }

    final accent = CupertinoTheme.of(context).primaryColor;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        spacing: 6,
        children: [
          for (final day in days)
            Semantics(
              selected: selected == day,
              child: CupertinoButton(
                minimumSize: const Size(48, 34),
                borderRadius: BorderRadius.circular(18),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                color: day == selected
                    ? accent.withValues(alpha: .16)
                    : CupertinoColors.tertiarySystemFill.resolveFrom(context),
                onPressed: () {
                  if (day != selected) onChanged(day);
                },
                child: Text(
                  label(tmdbWeekday(day.filterId)),
                  style: TextStyle(
                    fontSize: 14,
                    color: day == selected
                        ? accent
                        : CupertinoColors.label.resolveFrom(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
