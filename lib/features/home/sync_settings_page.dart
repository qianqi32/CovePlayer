part of 'home_page.dart';

class SyncSettingsPage extends StatefulWidget {
  const SyncSettingsPage({
    super.key,
    required this.preferences,
    this.embedded = false,
  });
  final bool embedded;
  final AppPreferences preferences;
  @override
  State<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends State<SyncSettingsPage> {
  AppPreferences get preferences => widget.preferences;
  List<Widget> _calendarTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.animation_outlined,
      title: context.l10n.text('Bangumi 本周放送'),
      subtitle: context.l10n.text('有日期的分集进入时间线，其余节目保留周播清单'),
      value: preferences.calendarBangumiEnabled,
      onChanged: preferences.setCalendarBangumiEnabled,
    ),
    CoveSettingsTile(
      icon: Icons.alternate_email_outlined,
      title: context.l10n.text('Trakt 用户名（免登录）'),
      description: context.l10n.text('未连接 Trakt 时从公开在追列表获取剧集'),
      value: preferences.calendarPublicTraktUsername.isEmpty
          ? context.l10n.text('未设置')
          : preferences.calendarPublicTraktUsername,
      onTap: () => _editCalendarPublicTraktUsername(context),
    ),
    for (final source in CalendarServerSource.values)
      CoveSettingsSwitchTile(
        icon: switch (source) {
          CalendarServerSource.continueWatching => Icons.play_circle_outline,
          CalendarServerSource.recentHistory => Icons.history_outlined,
          CalendarServerSource.favorites => Icons.favorite_border,
        },
        title: context.l10n.text(switch (source) {
          CalendarServerSource.continueWatching => '继续观看的剧集',
          CalendarServerSource.recentHistory => '最近看过的剧集',
          CalendarServerSource.favorites => '收藏的剧集',
        }),
        value: preferences.calendarServerSources.contains(source),
        onChanged: (enabled) {
          final selected = {...preferences.calendarServerSources};
          if (enabled) {
            selected.add(source);
          } else {
            selected.remove(source);
          }
          preferences.setCalendarServerSources(selected);
        },
      ),
    CoveSettingsSwitchTile(
      icon: Icons.visibility_off_outlined,
      title: '隐藏已看的剧集',
      subtitle: '按所选日历服务的分集观看记录筛选',
      value: preferences.calendarHideWatched,
      onChanged: preferences.setCalendarHideWatched,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.history_outlined,
      title: context.l10n.text('追剧日历往前显示'),
      value: preferences.calendarPastDays,
      choices: const [
        CoveSettingsChoice(value: 0, label: '0 天'),
        CoveSettingsChoice(value: 7, label: '7 天'),
        CoveSettingsChoice(value: 14, label: '14 天'),
        CoveSettingsChoice(value: 30, label: '30 天'),
        CoveSettingsChoice(value: 60, label: '60 天'),
        CoveSettingsChoice(value: 90, label: '90 天'),
      ],
      onSelected: preferences.setCalendarPastDays,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.event_available_outlined,
      title: context.l10n.text('追剧日历往后显示'),
      value: preferences.calendarFutureDays,
      choices: const [
        CoveSettingsChoice(value: 7, label: '7 天'),
        CoveSettingsChoice(value: 14, label: '14 天'),
        CoveSettingsChoice(value: 30, label: '30 天'),
        CoveSettingsChoice(value: 60, label: '60 天'),
        CoveSettingsChoice(value: 90, label: '90 天'),
      ],
      onSelected: preferences.setCalendarFutureDays,
    ),
    CoveSettingsTile(
      icon: Icons.visibility_outlined,
      title: context.l10n.text('已隐藏的剧集'),
      description: context.l10n.format('{count} 部', {
        'count': preferences.calendarHiddenShows.length,
      }),
      enabled: preferences.calendarHiddenShows.isNotEmpty,
      onTap: () async {
        final hidden = preferences.calendarHiddenShows;
        final selected = await showCoveChoiceDialog<int>(
          context,
          title: '选择要恢复显示的剧集',
          value: hidden.keys.first,
          choices: [
            for (final entry in hidden.entries)
              CoveChoiceOption(value: entry.key, label: entry.value),
          ],
        );
        if (selected == null || !context.mounted) return;
        try {
          await preferences.showCalendarShow(selected);
        } on Object {
          if (context.mounted) {
            showCoveFeedback(
              context,
              '无法恢复剧集显示',
              severity: CoveFeedbackSeverity.error,
            );
          }
        }
      },
    ),
  ];

  Future<void> _editCalendarPublicTraktUsername(BuildContext context) async {
    final input = TextEditingController(
      text: preferences.calendarPublicTraktUsername,
    );
    final value = await showCoveDialog<String>(
      context,
      builder: (dialogContext) => CoveDialog(
        title: Text(context.l10n.text('Trakt 用户名（免登录）')),
        content: SizedBox(
          width: 420,
          child: CoveTextField(
            controller: input,
            placeholder: context.l10n.text('公开 Trakt 用户名，留空则关闭'),
          ),
        ),
        actions: [
          CoveDialogAction(
            label: context.l10n.text('取消'),
            onPressed: () => Navigator.pop(dialogContext),
          ),
          CoveDialogAction(
            label: context.l10n.text('保存'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.pop(dialogContext, input.text),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null) return;
    try {
      await preferences.setCalendarPublicTraktUsername(value);
    } on FormatException catch (error) {
      if (context.mounted) {
        showCoveFeedback(
          context,
          error.message,
          severity: CoveFeedbackSeverity.error,
        );
      }
    } on Object {
      if (context.mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法保存 Trakt 用户名'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  final _names = <String, String?>{};
  final _failed = <String>{};
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _refreshAccounts();
  }

  void _refreshAccounts([String? changed]) {
    final revision = ++_revision;
    Future<void> load(String key, Future<String?> Function() fetch) async {
      if (changed != null && key != changed && _names.containsKey(key)) return;
      try {
        final name = await fetch();
        if (!mounted || revision != _revision) return;
        setState(() {
          _failed.remove(key);
          _names[key] = name;
        });
      } catch (_) {
        if (!mounted || revision != _revision) return;
        setState(() => _failed.add(key));
      }
    }

    for (final service in AnimeService.values) {
      load(service.label, () async => (await AnimeAccount.read(service))?.name);
    }
    load('Trakt', preferences.trakt.accountName);
    load('DuckLog', preferences.ducklog.accountName);
    load('Simkl', preferences.simkl.accountName);
    load('WeTrakr', preferences.wetrakr.accountName);
  }

  Widget _accountRow(
    String title,
    Widget logo,
    bool connected,
    Future<void> Function() open,
  ) {
    final name = _names[title];
    return CoveSettingsTile(
      icon: CupertinoIcons.person_crop_circle,
      leading: logo,
      title: title,
      value: connected
          ? (name == null || name.isEmpty ? '已连接' : '已连接 · $name')
          : _failed.contains(title)
          ? '读取失败'
          : !_names.containsKey(title)
          ? '读取中…'
          : '未连接',
      subtitle: connected && _failed.contains(title) ? '昵称读取失败' : null,
      onTap: () async {
        await open();
        if (!mounted) return;
        setState(() => _names.remove(title));
        _refreshAccounts(title);
      },
    );
  }

  Widget _logo(String key) => ClipRSuperellipse(
    borderRadius: BorderRadius.circular(8),
    child: Image.asset('assets/images/$key.png', width: 32, height: 32),
  );

  Future<void> _select(String scope, String source) async {
    try {
      await preferences.setSyncDataSource(scope, source);
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          '无法保存同步来源',
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
    if (mounted) setState(() {});
  }

  Widget _sourceLogo(String source, double size) {
    if (source == 'mediaServer') {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: Icon(
          CupertinoIcons.tv,
          size: size * .65,
          color: Theme.of(context).colorScheme.onPrimary,
        ),
      );
    }
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(
        size * (source == 'trakt' ? .24 : .5),
      ),
      child: SvgPicture.asset(
        source == 'trakt'
            ? 'assets/images/ratings/trakt.svg'
            : 'assets/images/ducklog.svg',
        width: size,
        height: size,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    );
  }

  Widget _sourceSection(
    String title,
    String scope,
    String value,
    String description,
  ) {
    const sources = <(String, String)>[
      ('mediaServer', '媒体服务器'),
      ('trakt', 'Trakt'),
      ('ducklog', 'DuckLog'),
    ];
    return CoveSettingsSection(
      title: title,
      description: description,
      children: [
        for (final source in sources)
          CoveSettingsTile(
            icon: CupertinoIcons.chart_bar_fill,
            leading: _sourceLogo(source.$1, 24),
            title: source.$2,
            enabled: preferences.syncServiceFor(source.$1)?.connected ?? true,
            toggled: value == source.$1,
            onTap: (preferences.syncServiceFor(source.$1)?.connected ?? true)
                ? () => _select(scope, source.$1)
                : null,
            trailing: value == source.$1
                ? const Icon(CupertinoIcons.check_mark, size: 20)
                : const SizedBox.shrink(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      preferences,
      preferences.trakt,
      preferences.ducklog,
      preferences.simkl,
      preferences.wetrakr,
    ]),
    builder: (context, _) => _buildSettings(context),
  );

  Widget _buildSettings(BuildContext context) {
    final sections = [
      CoveSettingsSection(
        title: '同步服务',
        children: [
          for (final service in [preferences.trakt, preferences.ducklog])
            _accountRow(
              service.displayName,
              _sourceLogo(service.isDuckLog ? 'ducklog' : 'trakt', 32),
              service.connected,
              () => Navigator.of(context).pushNamed<void>(
                service.isDuckLog
                    ? AppRoutes.ducklogAccount
                    : AppRoutes.traktAccount,
              ),
            ),
          _accountRow(
            'Simkl',
            _logo('simkl'),
            preferences.simkl.connected,
            () => Navigator.of(context).pushNamed<void>(AppRoutes.simklAccount),
          ),
          _accountRow(
            'WeTrakr',
            const Icon(CupertinoIcons.tv, size: 30),
            preferences.wetrakr.connected,
            () =>
                Navigator.of(context).pushNamed<void>(AppRoutes.wetrakrAccount),
          ),
          for (final service in AnimeService.values)
            _accountRow(
              service.label,
              _logo(service.name),
              _names[service.label] != null,
              () => Navigator.of(context).push(
                covePageRoute<void>(
                  preferences: preferences,
                  builder: (_) => AnimeSyncAccountPage(service),
                ),
              ),
            ),
        ],
      ),
      CoveSettingsSection(
        children: [
          CoveSettingsTile(
            icon: CupertinoIcons.calendar,
            title: '追剧日历',
            onTap: () => Navigator.of(context).push(
              covePageRoute<void>(
                preferences: preferences,
                builder: (page) => ListenableBuilder(
                  listenable: preferences,
                  builder: (_, _) => CoveSettingsPage(
                    title: '追剧日历',
                    children: [
                      CoveSettingsSection(children: _calendarTiles(page)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      _sourceSection(
        '数据来源',
        'calendar',
        preferences.syncCalendarSource,
        '追剧列表、追剧日历和关注状态从选中的服务读取。',
      ),
      _sourceSection(
        '继续观看数据源',
        'continueWatching',
        preferences.syncContinueSource,
        '外部服务读取最近 20 条暂停记录，仅展示在当前服务器能唯一匹配的影片和单集。',
      ),
      _sourceSection(
        '收藏数据源',
        'favorites',
        preferences.syncFavoritesSource,
        '外部收藏仅展示已匹配的电影和剧集。收藏操作仍作用于媒体服务器。',
      ),
      _sourceSection(
        '详情页观看记录数据源',
        'detailHistory',
        preferences.syncDetailHistorySource,
        '在影视详情页显示所选服务最近一次观看的时间。',
      ),
      const CoveSettingsSection(
        description: '播放进度和观看记录会同步到所有已连接且开启同步的服务。',
        children: [],
      ),
    ];
    if (CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino) {
      return CoveCupertinoPage(
        title: '同步',
        role: CoveCupertinoPageRole.standard,
        children: sections,
      );
    }
    if (widget.embedded) return Column(children: sections);
    return Scaffold(
      appBar: AppBar(title: const Text('同步')),
      body: ListView(padding: const EdgeInsets.all(16), children: sections),
    );
  }
}
