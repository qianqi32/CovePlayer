part of 'trakt_calendar_page.dart';

extension _CalendarViewContent on TraktCalendarViewState {
  Widget _calendarSurface(BuildContext context) {
    final surface = CupertinoColors.secondarySystemGroupedBackground
        .resolveFrom(context);
    final visibleDates = _expanded
        ? _monthDates(_selectedDate)
        : List.generate(
            7,
            (index) => _startOfWeek(_selectedDate).add(Duration(days: index)),
          );
    return AnimatedContainer(
      duration: CoveCupertinoTokens.transitionDuration,
      curve: Curves.easeInOutCubic,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 34,
            child: Row(
              children: [
                Text(
                  _monthLabel(_selectedDate),
                  style: TextStyle(
                    color: CupertinoColors.label.resolveFrom(context),
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
                const Spacer(),
                CupertinoButton(
                  minimumSize: const Size.square(34),
                  padding: EdgeInsets.zero,
                  onPressed: _toggleCalendar,
                  child: Icon(
                    _expanded
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.chevron_down,
                    size: 21,
                    color: CupertinoColors.systemGrey.resolveFrom(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              for (final weekday in const [
                '周一',
                '周二',
                '周三',
                '周四',
                '周五',
                '周六',
                '周日',
              ])
                Expanded(
                  child: Center(
                    child: Text(
                      weekday,
                      style: TextStyle(
                        color: CupertinoColors.systemGrey2.resolveFrom(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 47,
            ),
            itemCount: visibleDates.length,
            itemBuilder: (context, index) => _dayButton(
              context,
              visibleDates[index],
              dimmed:
                  _expanded && visibleDates[index].month != _selectedDate.month,
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayButton(
    BuildContext context,
    DateTime date, {
    required bool dimmed,
  }) {
    final selected = _sameDay(date, _selectedDate);
    final available = _dateInRange(date);
    return CupertinoButton(
      minimumSize: const Size.square(44),
      padding: const EdgeInsets.all(3),
      onPressed: available ? () => _selectDate(date) : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? CupertinoColors.systemBackground.resolveFrom(context)
              : const Color(0x00000000),
          shape: BoxShape.circle,
        ),
        child: SizedBox.expand(
          child: Center(
            child: Text(
              '${date.day}',
              style: TextStyle(
                color: !available
                    ? CupertinoColors.systemGrey4.resolveFrom(context)
                    : selected
                    ? CoveCupertinoColors.selectionAccent(context)
                    : dimmed
                    ? CupertinoColors.systemGrey3.resolveFrom(context)
                    : CupertinoColors.label.resolveFrom(context),
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bangumiContent(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Bangumi 周播节目',
        style: CoveCupertinoTypography.body(context)
            .copyWith(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      Text('未核实具体分集日期的节目', style: CoveCupertinoTypography.metadata(context)),
      const SizedBox(height: 10),
      if (!_sameDay(_startOfWeek(_selectedDate), _startOfWeek(DateTime.now())))
        const Text('Bangumi 仅提供本周节目表')
      else
        FutureBuilder<Map<int, List<BangumiScheduleItem>>>(
          future: _bangumiRequest,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CupertinoActivityIndicator(radius: 12),
              );
            }
            if (snapshot.hasError) {
              return CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: _retryBangumi,
                child: const Text('Bangumi 放送表加载失败，重试'),
              );
            }
            final items = (snapshot.data?[_selectedDate.weekday] ?? const [])
                .where((item) => !_bangumiDatedSubjects.contains(item.id))
                .toList(growable: false);
            if (items.isEmpty) {
              return Text(
                (snapshot.data?[_selectedDate.weekday] ?? const []).isEmpty
                    ? '这一天没有放送节目'
                    : '这一天的分集已显示在时间线',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in items)
                  CupertinoButton(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    onPressed: () => _openBangumiSubject(item.id),
                    child: Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            );
          },
        ),
    ],
  );

  Future<void> _openBangumiSubject(int subjectId) async {
    try {
      final opened = await launchUrl(
        Uri.parse('https://bgm.tv/subject/$subjectId'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) showCoveFeedback(context, '无法打开 Bangumi 节目详情');
    } on Object {
      if (mounted) showCoveFeedback(context, '无法打开 Bangumi 节目详情');
    }
  }

  Widget _content(BuildContext context) {
    final hasServerSource =
        widget.serverShows != null &&
        widget.preferences.calendarServerSources.isNotEmpty;
    final service = widget.preferences.calendarSyncService;
    if (service != null &&
        !service.hasCredentials &&
        !hasServerSource &&
        !widget.preferences.calendarBangumiEnabled) {
      return _status(
        context,
        icon: CupertinoIcons.exclamationmark_triangle,
        message: '当前构建未配置所选同步服务',
      );
    }
    if (_storageError != null) {
      return _status(
        context,
        icon: CupertinoIcons.exclamationmark_circle,
        message: '同步服务数据读取失败',
        detail: _errorText(_storageError!),
        onRetry: _initialize,
      );
    }
    if (!_storageReady) {
      return const SizedBox(
        height: 260,
        child: Center(child: CupertinoActivityIndicator(radius: 14)),
      );
    }
    if (widget.preferences.calendarSyncService?.connected != true &&
        widget.preferences.syncCalendarSource != 'mediaServer' &&
        (!identical(service, widget.trakt) ||
            widget.preferences.calendarPublicTraktUsername.isEmpty) &&
        !hasServerSource &&
        !widget.preferences.calendarBangumiEnabled) {
      return _status(
        context,
        icon: CupertinoIcons.person_crop_circle_badge_plus,
        message: '连接所选同步服务后查看追更',
        detail: '追更列表与播出日历来自当前选择的同步服务',
        onRetry: _openTraktAccount,
        actionLabel: '连接 ${service?.displayName}',
      );
    }
    if (_calendarLoadError != null) {
      return _status(
        context,
        icon: CupertinoIcons.exclamationmark_circle,
        message: '公开 Trakt 列表加载失败',
        detail: _errorText(_calendarLoadError!),
        onRetry: refresh,
      );
    }
    if (_request == null) {
      return const SizedBox(
        height: 260,
        child: Center(child: CupertinoActivityIndicator(radius: 14)),
      );
    }
    return FutureBuilder<List<TraktCalendarEntry>>(
      future: _localizedRequest ?? _request,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 260,
            child: Center(child: CupertinoActivityIndicator(radius: 14)),
          );
        }
        if (snapshot.hasError) {
          return _status(
            context,
            icon: CupertinoIcons.exclamationmark_circle,
            message: '日历加载失败',
            detail: _errorText(snapshot.error!),
            onRetry: refresh,
          );
        }
        final dailyEntries = (snapshot.data ?? const <TraktCalendarEntry>[])
            .where((item) => _sameDay(item.episode.firstAired, _selectedDate))
            .toList(growable: false);
        final episodes = dailyEntries
            .where(
              (item) => !widget.preferences.calendarHiddenShows.containsKey(
                item.episode.showTraktId,
              ),
            )
            .where(
              (item) =>
                  !widget.preferences.calendarHideWatched || !item.isWatched,
            )
            .toList(growable: false);
        if (episodes.isEmpty) {
          return _status(
            context,
            icon: CupertinoIcons.doc_text,
            message: dailyEntries.isEmpty ? '暂无内容' : '这一天没有符合筛选的剧集',
            detail: _enrichingCalendar ? '正在核对播出日期' : _calendarWarningText,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_enrichingCalendar)
              Text(
                '正在核对播出日期',
                style: CoveCupertinoTypography.metadata(context),
              ),
            if (_calendarWarningText != null)
              Text(
                _calendarWarningText!,
                style: CoveCupertinoTypography.metadata(context),
              ),
            _timeline(context, episodes),
          ],
        );
      },
    );
  }

  Widget _timeline(BuildContext context, List<TraktCalendarEntry> episodes) {
    final groups = <String, List<TraktCalendarEntry>>{};
    for (final entry in episodes) {
      final time = entry.episode.hasExactAirTime
          ? _timeLabel(entry.episode.firstAired)
          : '时间待定 · ${entry.episode.source}';
      groups.putIfAbsent(time, () => []).add(entry);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              group.key,
              style: TextStyle(
                color: CupertinoColors.secondaryLabel.resolveFrom(context),
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0,
              ),
            ),
          ),
          for (var index = 0; index < group.value.length; index++)
            _episodeRow(
              context,
              group.value[index],
              last: index == group.value.length - 1,
            ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  String? get _calendarWarningText {
    final issues = <String>[
      if (_tmdbFailures < 0) '播出日期补充失败，请重试',
      if (_tmdbFailures > 0) 'TMDB 有 $_tmdbFailures 部剧集未能核实日期',
      if (_traktListUnavailable) '同步服务追看列表读取失败',
      if (_tvmazeFailures > 0) 'TVmaze 有 $_tvmazeFailures 部剧集未能核实日期',
      if (_bangumiFailures > 0) 'Bangumi 有 $_bangumiFailures 部番剧未能核实分集日期',
      if (_serverSourceFailures > 0) '有 $_serverSourceFailures 个服务器来源未能读取',
      if (_watchedProgressUnavailable) '观看状态读取失败，未纳入状态未知的 TMDB 分集',
      if (widget.preferences.calendarSyncService?.connected != true &&
          widget.preferences.syncCalendarSource == 'trakt' &&
          widget.preferences.calendarPublicTraktUsername.isNotEmpty &&
          widget.preferences.calendarHideWatched)
        '公开 Trakt 用户名无法判断逐集已看状态',
    ];
    return issues.isEmpty ? null : issues.join('；');
  }

  Widget _timelineMarker(BuildContext context, {required bool last}) =>
      SizedBox(
        width: 22,
        child: Column(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: CoveCupertinoColors.selectionAccent(context),
                shape: BoxShape.circle,
              ),
            ),
            if (!last)
              Expanded(
                child: Container(
                  width: 1,
                  color: CupertinoColors.separator.resolveFrom(context),
                ),
              ),
          ],
        ),
      );

  Widget _episodeRow(
    BuildContext context,
    TraktCalendarEntry entry, {
    required bool last,
  }) {
    final episode = entry.episode;
    final metadata = [
      if (episode.source == 'Bangumi')
        '第 ${episode.number} 集'
      else
        'S${episode.season.toString().padLeft(2, '0')}E${episode.number.toString().padLeft(2, '0')}',
      if (episode.title.isNotEmpty) episode.title,
      if (episode.showYear != null) '${episode.showYear}',
      if (episode.rating != null) episode.rating!.toStringAsFixed(1),
    ].join('  ·  ');
    final progress = entry.progress;
    final canFindLibraryEpisode =
        widget.playLibraryEpisode != null &&
        episode.showId != null &&
        episode.showId! > 0 &&
        episode.number > 0;
    return GestureDetector(
      onTap: episode.source == 'Bangumi' && episode.sourceItemId != null
          ? () => _openBangumiSubject(episode.sourceItemId!)
          : null,
      onLongPress: episode.showTraktId == null
          ? null
          : () => _hideShow(episode.showTraktId!, episode.showTitle),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _timelineMarker(context, last: last),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            episode.showTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CoveCupertinoTypography.body(context)
                                .copyWith(fontSize: 16),
                          ),
                        ),
                        if (entry.isNextEpisode)
                          _badge(
                            context,
                            '下一集未看',
                            CoveCupertinoColors.selectionAccent(context),
                          ),
                        if (episode.hasExactAirTime &&
                            !entry.isNextEpisode &&
                            entry.isUpcoming)
                          _badge(context, '待播', CupertinoColors.systemOrange),
                        if (episode.isPremiere)
                          _badge(context, '新剧', CupertinoColors.systemGreen),
                        if (episode.isSeasonFinale)
                          _badge(context, '季终', CupertinoColors.systemOrange),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metadata,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: CoveCupertinoTypography.metadata(context)
                          .copyWith(fontSize: 13),
                    ),
                    if (canFindLibraryEpisode)
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        sizeStyle: CupertinoButtonSize.small,
                        onPressed: _openingLibraryEpisode == null
                            ? () => _openLibraryEpisode(episode)
                            : null,
                        child: Text(
                          context.l10n.text(
                            identical(_openingLibraryEpisode, episode)
                                ? '正在查找本集…'
                                : '播放库内分集',
                          ),
                        ),
                      ),
                    if (progress != null && progress.aired > 0) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${entry.isCaughtUp ? '已追平' : '已看至'} ${progress.completed}/${progress.aired} · ${(progress.completion * 100).round()}%',
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                      const SizedBox(height: 5),
                      _progressBar(context, progress.completion),
                    ],
                    if (episode.overview.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        episode.overview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.metadata(context),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hideShow(int traktId, String title) async {
    final confirmed = CoveCupertinoLayout.usesAndroidStyle(context)
        ? await showCoveConfirmationDialog(
            context,
            title: context.l10n.text('从追剧日历隐藏'),
            message: title,
            confirmLabel: context.l10n.text('隐藏'),
            destructive: true,
          )
        : await _showHideSheet(title);
    if (confirmed != true || !mounted) return;
    try {
      await widget.preferences.hideCalendarShow(traktId, title);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存隐藏的剧集',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  Future<bool?> _showHideSheet(String title) => showCoveActionSheet<bool>(
    context: context,
    builder: (sheetContext) => CoveActionSheet(
      title: Text(title),
      actions: [
        CoveSheetAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(sheetContext, true),
          child: const Text('从追剧日历隐藏'),
        ),
      ],
      cancelButton: CoveSheetAction(
        onPressed: () => Navigator.pop(sheetContext, false),
        child: const Text('取消'),
      ),
    ),
  );

  Widget _badge(BuildContext context, String label, Color color) {
    final resolvedColor = color is CupertinoDynamicColor
        ? color.resolveFrom(context)
        : color;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: resolvedColor.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              color: resolvedColor,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }

  Widget _progressBar(BuildContext context, double value) => ClipRSuperellipse(
    borderRadius: BorderRadius.circular(2),
    child: SizedBox(
      height: 4,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: CupertinoColors.systemGrey5.resolveFrom(context)),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value,
            child: ColoredBox(
              color: CoveCupertinoColors.selectionAccent(context),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _status(
    BuildContext context, {
    required IconData icon,
    required String message,
    String? detail,
    Future<void> Function()? onRetry,
    String actionLabel = '重试',
  }) => SizedBox(
    height: 360,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 58,
            color: CupertinoColors.systemGrey.resolveFrom(context),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: CupertinoColors.label.resolveFrom(context),
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                detail,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: CoveCupertinoTypography.status(context),
              ),
            ),
          ],
          if (onRetry != null)
            CupertinoButton(onPressed: onRetry, child: Text(actionLabel)),
        ],
      ),
    ),
  );
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _startOfWeek(DateTime value) =>
    _dateOnly(value.subtract(Duration(days: value.weekday - DateTime.monday)));

bool _sameDay(DateTime left, DateTime right) =>
    left.year == right.year &&
    left.month == right.month &&
    left.day == right.day;

List<DateTime> _monthDates(DateTime selected) {
  final first = DateTime(selected.year, selected.month);
  final last = DateTime(selected.year, selected.month + 1, 0);
  final start = _startOfWeek(first);
  final end = _startOfWeek(last).add(const Duration(days: 6));
  return List.generate(
    end.difference(start).inDays + 1,
    (index) => start.add(Duration(days: index)),
  );
}

DateTime _shiftMonth(DateTime value, int offset) {
  final month = DateTime(value.year, value.month + offset);
  final lastDay = DateTime(month.year, month.month + 1, 0).day;
  return DateTime(
    month.year,
    month.month,
    value.day > lastDay ? lastDay : value.day,
  );
}

String _monthLabel(DateTime value) {
  const months = [
    '一月',
    '二月',
    '三月',
    '四月',
    '五月',
    '六月',
    '七月',
    '八月',
    '九月',
    '十月',
    '十一月',
    '十二月',
  ];
  return '${months[value.month - 1]} ${value.year}';
}

String _timeLabel(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

String _errorText(Object error) => error
    .toString()
    .replaceFirst('Exception: ', '')
    .replaceFirst('Bad state: ', '');
