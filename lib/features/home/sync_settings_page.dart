part of 'home_page.dart';

class SyncSettingsPage extends StatefulWidget {
  const SyncSettingsPage({super.key, required this.preferences});
  final AppPreferences preferences;
  @override
  State<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends State<SyncSettingsPage> {
  AppPreferences get preferences => widget.preferences;
  Future<void> _account(TraktService service) async {
    await Navigator.of(context).pushNamed<void>(
      identical(service, preferences.ducklog)
          ? AppRoutes.ducklogAccount
          : AppRoutes.traktAccount,
    );
    if (mounted) setState(() {});
  }

  Future<void> _select(String scope, String source) async {
    try {
      await preferences.setSyncDataSource(scope, source);
    } on Object {
      if (mounted) showCoveFeedback(context, '无法保存同步来源', severity: CoveFeedbackSeverity.error);
    }
    if (mounted) setState(() {});
  }

  Widget _sourceLogo(String source, double size) {
    if (source == 'mediaServer') {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: CupertinoColors.label.resolveFrom(context),
        child: Icon(
          CupertinoIcons.tv,
          size: size * .65,
          color: CupertinoColors.systemBackground.resolveFrom(context),
        ),
      );
    }
    return ClipOval(
      child: SvgPicture.asset(
        source == 'trakt'
            ? 'assets/images/ratings/trakt.svg'
            : 'assets/images/ducklog.svg',
        width: size,
        height: size,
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
    listenable: Listenable.merge([preferences.trakt, preferences.ducklog]),
    builder: (context, _) => _buildSettings(context),
  );

  Widget _buildSettings(BuildContext context) {
    final sections = [
      CoveSettingsSection(
        children: [
          for (final service in [preferences.trakt, preferences.ducklog])
            CoveSettingsTile(
              icon: CupertinoIcons.chart_bar_fill,
              leading: _sourceLogo(
                identical(service, preferences.ducklog) ? 'ducklog' : 'trakt',
                40,
              ),
              title: service.displayName,
              subtitle: service.syncError ?? (service.connected ? '已连接' : '未连接'),
              onTap: () => _account(service),
              trailing: Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: CupertinoColors.tertiaryLabel.resolveFrom(context),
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
    return Scaffold(
      appBar: AppBar(title: const Text('同步')),
      body: ListView(padding: const EdgeInsets.all(16), children: sections),
    );
  }
}
