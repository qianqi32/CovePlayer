part of 'home_page.dart';

extension _HomeSettingsLibrary on _SettingsTabState {
  List<Widget> _mediaLibrarySections(BuildContext context) => [
    CoveSettingsSection(
      children: [
        CoveSettingsSwitchTile(
          icon: Icons.history_rounded,
          title: context.l10n.text('启动时自动打开上次的服务器首页'),
          value: preferences.autoOpenLastLibraryOnStartup,
          onChanged: preferences.setAutoOpenLastLibraryOnStartup,
        ),
        ..._libraryDisplayTiles(context),
        ..._mediaDisplayTiles(context),
        ..._mediaDataCacheTiles(context),
        if (!isWindowsDesktop) ..._dataTiles(context),
      ],
    ),
    const _CacheSummarySection(),
  ];

  Widget _badgeSettingsTile(BuildContext context) => CoveSettingsTile(
    icon: CupertinoIcons.tag,
    title: '媒体徽章',
    onTap: () => Navigator.of(context).push(
      covePageRoute<void>(
        preferences: preferences,
        builder: (_) => BadgeSettingsPage(preferences),
      ),
    ),
  );

  List<Widget> _libraryDisplayTiles(BuildContext context) => [
    _badgeSettingsTile(context),
    CoveSettingsSwitchTile(
      icon: Icons.view_carousel_outlined,
      title: context.l10n.text('首页轮播图'),
      value: preferences.showFeaturedCarousel,
      onChanged: preferences.setShowFeaturedCarousel,
    ),
    CoveSettingsTile(
      icon: Icons.filter_alt_outlined,
      title: context.l10n.text('轮播排除项'),
      subtitle: preferences.carouselExclusionRules.isEmpty
          ? context.l10n.text('未排除服务器媒体')
          : context.l10n.text('仅作用于服务器媒体轮播'),
      onTap: () => _editCarouselExclusionRules(context),
    ),
    CoveSettingsSwitchTile(
      icon: Icons.live_tv_outlined,
      title: context.l10n.text('显示未观看集数角标'),
      value: preferences.showSeriesEpisodeCounts,
      onChanged: preferences.setShowSeriesEpisodeCounts,
    ),
    ...libraryPreferenceTiles(preferences),
    CoveSettingsSwitchTile(
      icon: Icons.star_outline_rounded,
      title: context.l10n.text('显示评分角标'),
      value: preferences.showPosterRatings,
      onChanged: preferences.setShowPosterRatings,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.photo_library_outlined,
      title: context.l10n.text('详情页艺术图'),
      value: preferences.showDetailArtwork,
      onChanged: preferences.setShowDetailArtwork,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.manage_search_outlined,
      title: context.l10n.text('保存搜索历史'),
      value: preferences.searchHistoryEnabled,
      onChanged: preferences.setSearchHistoryEnabled,
    ),
    CoveSettingsSwitchTile(
      icon: Icons.video_settings_outlined,
      title: context.l10n.text('搜索结果显示媒体技术标签'),
      value: preferences.showSearchTechnicalTags,
      onChanged: preferences.setShowSearchTechnicalTags,
    ),
    CoveSettingsChoiceTile<int>(
      icon: Icons.view_stream_outlined,
      title: context.l10n.text('聚合页最大行数'),
      value: preferences.aggregateMaxRows,
      choices: [
        CoveSettingsChoice(value: 0, label: context.l10n.text('不限制')),
        for (final value in const [1, 2, 3, 5])
          CoveSettingsChoice(
            value: value,
            label: context.l10n.format('{count} 行', {'count': value}),
          ),
      ],
      onSelected: preferences.setAggregateMaxRows,
    ),
    if (!isWindowsDesktop) _scaleTile(),
    CoveSettingsChoiceTile<PosterSize>(
      icon: Icons.photo_size_select_large_outlined,
      title: context.l10n.text('海报大小'),
      value: preferences.posterSize,
      choices: [
        for (final value in PosterSize.values)
          CoveSettingsChoice(
            value: value,
            label: context.l10n.text(switch (value) {
              PosterSize.small => '小',
              PosterSize.standard => '标准',
              PosterSize.large => '大',
            }),
          ),
      ],
      onSelected: preferences.setPosterSize,
    ),
    CoveSettingsChoiceTile<ListDensity>(
      icon: Icons.density_medium_outlined,
      title: context.l10n.text('列表密度'),
      value: preferences.listDensity,
      choices: [
        for (final value in ListDensity.values)
          CoveSettingsChoice(
            value: value,
            label: context.l10n.text(switch (value) {
              ListDensity.compact => '紧凑',
              ListDensity.standard => '标准',
              ListDensity.comfortable => '宽松',
            }),
          ),
      ],
      onSelected: preferences.setListDensity,
    ),
  ];

  List<Widget> _mediaDisplayTiles(BuildContext context) => [
    ..._imageDisplayTiles(context),
    ..._imageCacheTiles(context),
    const _ImageCacheTile(),
  ];

  List<Widget> _imageDisplayTiles(BuildContext context) => [
    CoveSettingsChoiceTile<ImageQuality>(
      icon: Icons.high_quality_outlined,
      title: context.l10n.text('图片质量'),
      value: preferences.imageQuality,
      choices: [
        CoveSettingsChoice(
          value: ImageQuality.dataSaver,
          label: context.l10n.text('节省流量'),
        ),
        CoveSettingsChoice(
          value: ImageQuality.standard,
          label: context.l10n.text('标准'),
        ),
        CoveSettingsChoice(
          value: ImageQuality.high,
          label: context.l10n.text('高质量'),
        ),
      ],
      onSelected: preferences.setImageQuality,
    ),
  ];

  Widget _scaleTile() => CoveSettingsChoiceTile<int>(
    icon: Icons.zoom_out_map,
    title: '界面缩放',
    value: preferences.playerUiPreferences.interfaceScale,
    choices: [
      for (final value in PlayerUiPreferences.interfaceScaleOptions)
        CoveSettingsChoice(value: value, label: '$value%'),
    ],
    onSelected: (value) => preferences.setPlayerUiPreferences(
      preferences.playerUiPreferences.copyWith(interfaceScale: value),
    ),
  );

  List<Widget> _imageCacheTiles(BuildContext context) => [
    CoveSettingsChoiceTile<ImageCacheLimit>(
      icon: Icons.storage_outlined,
      title: context.l10n.text('图片缓存上限'),
      value: preferences.imageCacheLimit,
      choices: [
        CoveSettingsChoice(value: ImageCacheLimit.mb128, label: '128 MB'),
        CoveSettingsChoice(value: ImageCacheLimit.mb256, label: '256 MB'),
        CoveSettingsChoice(value: ImageCacheLimit.mb512, label: '512 MB'),
        CoveSettingsChoice(value: ImageCacheLimit.gb1, label: '1 GB'),
      ],
      onSelected: preferences.setImageCacheLimit,
    ),
    CoveSettingsChoiceTile<CacheExpiry>(
      icon: Icons.event_repeat_outlined,
      title: context.l10n.text('图片缓存有效期'),
      value: preferences.imageCacheExpiry,
      choices: _cacheExpiryChoices(context),
      onSelected: preferences.setImageCacheExpiry,
    ),
  ];

  List<Widget> _mediaDataCacheTiles(BuildContext context) => [
    CoveSettingsSwitchTile(
      icon: Icons.dns_outlined,
      title: context.l10n.text('媒体数据缓存'),
      subtitle: context.l10n.text('缓存首页、媒体库和详情数据以加快再次打开速度'),
      value: preferences.mediaDataCacheEnabled,
      onChanged: preferences.setMediaDataCacheEnabled,
    ),
    CoveSettingsChoiceTile<CacheExpiry>(
      icon: Icons.event_repeat_outlined,
      title: context.l10n.text('数据缓存有效期'),
      value: preferences.mediaDataCacheExpiry,
      choices: _cacheExpiryChoices(context),
      onSelected: preferences.setMediaDataCacheExpiry,
    ),
  ];

  List<CoveSettingsChoice<CacheExpiry>> _cacheExpiryChoices(
    BuildContext context,
  ) => [
    CoveSettingsChoice(
      value: CacheExpiry.days7,
      label: context.l10n.text('7 天'),
    ),
    CoveSettingsChoice(
      value: CacheExpiry.days30,
      label: context.l10n.text('30 天'),
    ),
    CoveSettingsChoice(
      value: CacheExpiry.days90,
      label: context.l10n.text('90 天'),
    ),
    CoveSettingsChoice(
      value: CacheExpiry.never,
      label: context.l10n.text('永不过期'),
    ),
  ];
}
