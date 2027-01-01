part of 'home_page.dart';

Widget _settingsSectionForPlatform(BuildContext context, Widget section) {
  if (CoveDesignSystemScope.of(context) != CoveInterfaceStyle.cupertino ||
      isWindowsDesktop) {
    return section;
  }
  return cupertinoSettingsSectionDensity(section);
}

Widget _certificateTile(BuildContext context) => CoveSettingsTile(
  icon: Icons.security,
  title: '已信任的自签证书',
  onTap: () => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const TrustedCertificatesPage()),
  ),
);

extension _SettingsTabExperiments on _SettingsTabState {
  List<Widget> _experimentTiles(BuildContext context) => [
    _certificateTile(context),
    CoveSettingsSwitchTile(
      icon: Icons.verified_user_outlined,
      title: 'MPV 忽略 SSL 证书错误',
      subtitle: certificateNotice,
      value: preferences.ignoreInvalidCertificates,
      onChanged: preferences.setIgnoreInvalidCertificates,
    ),
    ...androidPlaybackPlatformSettings(context, preferences),
  ];
}

class _ImageCacheTile extends StatefulWidget {
  const _ImageCacheTile();

  @override
  State<_ImageCacheTile> createState() => _ImageCacheTileState();
}

class _ImageCacheTileState extends State<_ImageCacheTile> {
  late Future<int> _cacheSize = CoveImageCacheManager.instance.cacheSizeBytes();

  Future<void> _clear() async {
    final l10n = context.l10n;
    final clear = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(l10n.text('清除图片缓存')),
        content: Text(l10n.text('已缓存的封面和背景图会在下次浏览时重新下载。')),
        actions: [
          CoveDialogAction(
            label: l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CoveDialogAction(
            label: l10n.text('清除'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (clear != true) return;
    await CoveImageCacheManager.instance.emptyCache();
    if (!mounted) return;
    final cacheSize = CoveImageCacheManager.instance.cacheSizeBytes();
    setState(() {
      _cacheSize = cacheSize;
    });
    showCoveFeedback(context, l10n.text('图片缓存已清除'));
  }

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return FutureBuilder<int>(
      future: _cacheSize,
      builder: (context, snapshot) => CoveSettingsTile(
        icon: Icons.photo_library_outlined,
        title: context.l10n.text(isCupertino ? '图片缓存' : '清除图片缓存'),
        subtitle: snapshot.hasData
            ? _cacheSizeLabel(snapshot.data!)
            : context.l10n.text('正在统计…'),
        trailing: isCupertino
            ? Text(
                context.l10n.text('清理'),
                style: CoveCupertinoTypography.settingsTitle(context).copyWith(
                  fontWeight: FontWeight.w500,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              )
            : null,
        onTap: _clear,
      ),
    );
  }
}

class _MediaDataCacheTile extends StatefulWidget {
  const _MediaDataCacheTile();

  @override
  State<_MediaDataCacheTile> createState() => _MediaDataCacheTileState();
}

class _MediaDataCacheTileState extends State<_MediaDataCacheTile> {
  late Future<int> _cacheSize = MediaSnapshotStore().cacheSizeBytes();

  Future<void> _clear() async {
    final l10n = context.l10n;
    final clear = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(l10n.text('清除媒体数据缓存')),
        content: Text(l10n.text('已缓存的首页、媒体库和详情数据会在下次浏览时重新获取。')),
        actions: [
          CoveDialogAction(
            label: l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CoveDialogAction(
            label: l10n.text('清除'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (clear != true) return;
    await MediaSnapshotStore().clear();
    if (!mounted) return;
    final cacheSize = MediaSnapshotStore().cacheSizeBytes();
    setState(() {
      _cacheSize = cacheSize;
    });
    showCoveFeedback(context, l10n.text('媒体数据缓存已清除'));
  }

  @override
  Widget build(BuildContext context) {
    final isCupertino =
        CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
    return FutureBuilder<int>(
      future: _cacheSize,
      builder: (context, snapshot) => CoveSettingsTile(
        icon: Icons.delete_sweep_outlined,
        title: context.l10n.text(isCupertino ? '媒体数据缓存' : '清除媒体数据缓存'),
        subtitle: snapshot.hasData
            ? _cacheSizeLabel(snapshot.data!)
            : context.l10n.text('正在统计…'),
        trailing: isCupertino
            ? Text(
                context.l10n.text('清理'),
                style: CoveCupertinoTypography.settingsTitle(context).copyWith(
                  fontWeight: FontWeight.w500,
                  color: CupertinoColors.systemRed.resolveFrom(context),
                ),
              )
            : null,
        onTap: _clear,
      ),
    );
  }
}

class _CacheSummarySection extends StatefulWidget {
  const _CacheSummarySection();

  @override
  State<_CacheSummarySection> createState() => _CacheSummarySectionState();
}

class _CacheSummarySectionState extends State<_CacheSummarySection> {
  late final _categories =
      <(String, Future<int?> Function(), Future<void> Function())>[
        (
          '图片缓存',
          CoveImageCacheManager.instance.cacheSizeBytes,
          CoveImageCacheManager.instance.emptyCache,
        ),
        (
          '媒体数据缓存',
          MediaSnapshotStore().cacheSizeBytes,
          MediaSnapshotStore().clear,
        ),
        for (final cache in PlaybackFileCache.values)
          if (cache != PlaybackFileCache.apkUpdates ||
              (!kIsWeb && defaultTargetPlatform == TargetPlatform.android))
            (cache.label, cache.usage, cache.clear),
        ('AI 翻译', TranslationCache.usage, TranslationCache.clear),
        ('MPV 在线缓存', MpvOnlineCache.usage, MpvOnlineCache.clear),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          (
            'Media3 在线缓存',
            () => Media3Video.control.invokeMethod<int>('streamingCacheUsage'),
            Media3Video.clearStreamingCache,
          ),
      ];
  late var _sizes = _loadSizes();
  bool _busy = false;

  Future<List<int?>> _loadSizes() => Future.wait(
    _categories.map((category) async {
      try {
        return await category.$2();
      } on Object {
        return null;
      }
    }),
  );

  Future<void> _clear([int? index]) async {
    if (_busy) return;
    final label = index == null ? '一键清理缓存' : '清理${_categories[index].$1}';
    final l10n = context.l10n;
    final clear = await showCoveDialog<bool>(
      context,
      builder: (context) => CoveDialog(
        title: Text(l10n.text(label)),
        content: Text(
          index == null
              ? '清理全部分类，包括已翻译的字幕。离线下载和观看记录将保留。'
              : '清理后再次使用时需要重新生成或获取。',
        ),
        actions: [
          CoveDialogAction(
            label: l10n.text('取消'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CoveDialogAction(
            label: l10n.text('清理'),
            tone: CoveButtonTone.filled,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (clear != true || !mounted) return;
    setState(() => _busy = true);
    final failed = <String>[];
    for (final category in index == null ? _categories : [_categories[index]]) {
      try {
        await category.$3();
      } on Object {
        failed.add(category.$1);
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sizes = _loadSizes();
    });
    if (failed.isEmpty) {
      showCoveFeedback(context, '缓存已清理');
    } else {
      showCoveFeedback(
        context,
        '${failed.join('、')}清理失败，请关闭播放器后重试',
        severity: CoveFeedbackSeverity.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final destructive = CupertinoColors.systemRed.resolveFrom(context);
    return FutureBuilder<List<int?>>(
      future: _sizes,
      builder: (context, snapshot) => CoveSettingsSection(
        title: '分类清理',
        children: [
          CoveSettingsTile(
            icon: Icons.pie_chart_outline_rounded,
            title: context.l10n.text('缓存大小'),
            trailing: Text(
              !snapshot.hasData
                  ? '正在统计…'
                  : snapshot.data!.contains(null)
                  ? '部分不可用'
                  : _cacheSizeLabel(
                      snapshot.data!.cast<int>().reduce((a, b) => a + b),
                    ),
              style: CoveCupertinoTypography.settingsValue(context),
            ),
          ),
          for (var i = 0; i < _categories.length; i++)
            CoveSettingsTile(
              icon: Icons.storage_outlined,
              title: _categories[i].$1,
              trailing: Text(
                !snapshot.hasData
                    ? '…'
                    : snapshot.data![i] == null
                    ? '读取失败'
                    : _cacheSizeLabel(snapshot.data![i]!),
              ),
              onTap: _busy ? null : () => _clear(i),
            ),
          Semantics(
            button: true,
            label: context.l10n.text('一键清理'),
            child: InkWell(
              onTap: _busy ? null : () => _clear(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(
                    context.l10n.text('一键清理'),
                    style: CoveCupertinoTypography.settingsTitle(
                      context,
                    ).copyWith(fontWeight: FontWeight.w600, color: destructive),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsDetailPage extends StatelessWidget {
  const _SettingsDetailPage({required this.title, required this.tiles});

  final String title;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => CoveSettingsPage(
    title: title,
    children: [
      _settingsSectionForPlatform(
        context,
        CoveSettingsSection(children: tiles),
      ),
    ],
  );
}

class _CenteredSettingsContent extends StatelessWidget {
  const _CenteredSettingsContent({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

enum _SettingsDestination {
  appearance,
  layout,
  library,
  player,
  playback,
  picture,
  interaction,
  tracks,
  danmaku,
  streaming,
  mpv,
  exoPlayer,
  experiments,
  data,
  backup,
  sync,
  diagnostics,
  about,
}

const _wideSettingsDestinations = <_SettingsDestination>[
  _SettingsDestination.appearance,
  _SettingsDestination.library,
  _SettingsDestination.backup,
  _SettingsDestination.sync,
  _SettingsDestination.interaction,
  _SettingsDestination.player,
  _SettingsDestination.streaming,
  _SettingsDestination.danmaku,
  _SettingsDestination.experiments,
  _SettingsDestination.about,
];

String _settingsDestinationTitle(_SettingsDestination destination) =>
    switch (destination) {
      _SettingsDestination.appearance => '主题',
      _SettingsDestination.layout => '展示',
      _SettingsDestination.library => '媒体库',
      _SettingsDestination.player => '播放器',
      _SettingsDestination.playback => '播放行为',
      _SettingsDestination.picture => '画面方向',
      _SettingsDestination.interaction => '交互',
      _SettingsDestination.tracks => '音频、字幕',
      _SettingsDestination.danmaku => '弹幕',
      _SettingsDestination.streaming => '网络',
      _SettingsDestination.mpv => 'MPV 设置',
      _SettingsDestination.exoPlayer => 'ExoPlayer 设置',
      _SettingsDestination.experiments => '实验性',
      _SettingsDestination.data => '数据',
      _SettingsDestination.backup => '备份',
      _SettingsDestination.sync => '同步',
      _SettingsDestination.diagnostics => '日志',
      _SettingsDestination.about => '关于',
    };

String _settingsSearchPath(
  CoveLocalizations l10n,
  _SettingsDestination destination,
) {
  final rootGroup = switch (destination) {
    _SettingsDestination.appearance ||
    _SettingsDestination.layout ||
    _SettingsDestination.library ||
    _SettingsDestination.experiments => '常规设置',
    _SettingsDestination.player ||
    _SettingsDestination.playback ||
    _SettingsDestination.picture ||
    _SettingsDestination.interaction ||
    _SettingsDestination.tracks ||
    _SettingsDestination.danmaku ||
    _SettingsDestination.streaming ||
    _SettingsDestination.mpv ||
    _SettingsDestination.exoPlayer => '播放设置',
    _SettingsDestination.data ||
    _SettingsDestination.backup ||
    _SettingsDestination.sync => '数据',
    _SettingsDestination.diagnostics => '数据 · 关于',
    _SettingsDestination.about => '其他 · 关于',
  };
  return '${l10n.text(rootGroup)} › ${l10n.text(_settingsDestinationTitle(destination))}';
}

String _windowsSettingsSearchPath(
  CoveLocalizations l10n,
  _SettingsDestination destination,
) {
  final rootGroup = switch (destination) {
    _SettingsDestination.appearance || _SettingsDestination.layout => '外观与布局',
    _SettingsDestination.library || _SettingsDestination.data => '媒体库',
    _SettingsDestination.backup || _SettingsDestination.sync => '备份与同步',
    _SettingsDestination.interaction => '交互与快捷键',
    _SettingsDestination.tracks || _SettingsDestination.danmaku => '弹幕与字幕',
    _SettingsDestination.player ||
    _SettingsDestination.playback ||
    _SettingsDestination.picture ||
    _SettingsDestination.streaming ||
    _SettingsDestination.mpv ||
    _SettingsDestination.exoPlayer ||
    _SettingsDestination.experiments => '播放器',
    _SettingsDestination.diagnostics || _SettingsDestination.about => '关于',
  };
  return '${l10n.text(rootGroup)} › ${l10n.text(_settingsDestinationTitle(destination))}';
}

IconData _settingsDestinationIcon(_SettingsDestination destination) =>
    switch (destination) {
      _SettingsDestination.appearance => Icons.palette_outlined,
      _SettingsDestination.layout => Icons.format_size_outlined,
      _SettingsDestination.library => Icons.photo_library_outlined,
      _SettingsDestination.player => Icons.play_circle_outline,
      _SettingsDestination.playback => Icons.play_circle_outline,
      _SettingsDestination.picture => Icons.aspect_ratio_outlined,
      _SettingsDestination.interaction => Icons.touch_app_outlined,
      _SettingsDestination.tracks => Icons.subtitles_outlined,
      _SettingsDestination.danmaku => Icons.comment_outlined,
      _SettingsDestination.streaming => Icons.network_check_outlined,
      _SettingsDestination.mpv => Icons.movie_filter_outlined,
      _SettingsDestination.exoPlayer => Icons.smart_display_outlined,
      _SettingsDestination.experiments => Icons.science_outlined,
      _SettingsDestination.data => Icons.backup_outlined,
      _SettingsDestination.backup => Icons.backup_outlined,
      _SettingsDestination.sync => Icons.sync_alt_outlined,
      _SettingsDestination.diagnostics => Icons.troubleshoot_outlined,
      _SettingsDestination.about => Icons.info_outline,
    };

bool _isFirstInGroup(_SettingsDestination destination) =>
    destination == _SettingsDestination.interaction ||
    destination == _SettingsDestination.about;

String _settingsGroupLabel(_SettingsDestination destination) =>
    switch (destination) {
      _SettingsDestination.interaction => '播放器',
      _SettingsDestination.about => '关于',
      _ => '',
    };

class _SettingsMasterItem extends StatelessWidget {
  const _SettingsMasterItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _SettingsDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = context.l10n.text(_settingsDestinationTitle(destination));
    final foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;
    final secondary = selected
        ? scheme.onSecondaryContainer.withValues(alpha: .76)
        : scheme.onSurfaceVariant;
    final item = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: CoveInteractiveSurface(
        onTap: onTap,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(
              children: [
                Icon(_settingsDestinationIcon(destination), color: secondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: foreground,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return item;
  }
}

List<_SettingsSearchEntry> _matchingSettings(
  BuildContext context,
  String needle,
) {
  final isCupertino =
      CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino;
  return [
        if (isWindowsDesktop) ..._windowsSearchEntries,
        ..._settingsSearchEntries,
      ]
      .where(
        (setting) =>
            (!isWindowsDesktop || setting.supportedOnWindows) &&
            (!setting.androidOnly ||
                (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)) &&
            (!setting.cupertinoOnly || isCupertino) &&
            (!setting.materialOnly || !isCupertino) &&
            setting.matches(context.l10n, needle),
      )
      .toList();
}
