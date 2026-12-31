part of 'home_page.dart';

extension _SettingsTabPlayerDirectory on _SettingsTabState {
  List<Widget> _playerDirectorySections(BuildContext context) => [
    _startupSection(),
    if (isWindowsDesktop) ..._windowsEngineSections(context),
    CoveSettingsSection(
      children: [
        if (!isWindowsDesktop) _playerEngineTile(context),
        if (isWindowsDesktop) ..._windowsPlaybackOptions(context),
        ..._playbackBehaviorTiles(context),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.picture,
          icon: Icons.aspect_ratio_outlined,
          title: '画面与方向',
        ),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.tracks,
          icon: Icons.subtitles_outlined,
          title: '音频与字幕',
        ),
        _playerDirectoryTile(
          context,
          destination: _SettingsDestination.streaming,
          icon: Icons.network_check_outlined,
          title: '网络与缓冲',
        ),
        if (!isWindowsDesktop)
          _playerDirectoryTile(
            context,
            destination: _SettingsDestination.mpv,
            icon: Icons.movie_filter_outlined,
            title: 'MPV 播放器设置',
          ),
        if (!isWindowsDesktop)
          _playerDirectoryTile(
            context,
            destination: _SettingsDestination.exoPlayer,
            icon: Icons.smart_display_outlined,
            title: 'ExoPlayer 播放器设置',
          ),
      ],
    ),
  ];

  Widget _startupSection() {
    final mpv =
        isWindowsDesktop ||
        preferences.playerEngine == PlayerEnginePreference.mpv;
    final enabled =
        preferences.playerEngine != PlayerEnginePreference.mdk &&
        (mpv
            ? preferences.mpvStreamingCacheSize != StreamingCacheSize.off
            : preferences.exoStreamingCacheSize != StreamingCacheSize.off &&
                  !preferences.exoClearCacheAfterPlayback);
    return CoveSettingsSection(
      title: '起播与预加载',
      children: [
        CoveSettingsChoiceTile<int>(
          icon: Icons.multiple_stop,
          title: '多线程并发加速（实验）',
          subtitle: '仅 MPV 远程直链，临时分段使用在线缓存额度',
          value: preferences.playerUiPreferences.rangeWorkers,
          choices: const [
            CoveSettingsChoice(value: 0, label: '关闭'),
            CoveSettingsChoice(value: 2, label: '2 路'),
            CoveSettingsChoice(value: 3, label: '3 路'),
            CoveSettingsChoice(value: 4, label: '4 路'),
          ],
          onSelected: (n) => preferences.setPlayerUiPreferences(
            preferences.playerUiPreferences.copyWith(rangeWorkers: n),
          ),
        ),
        CoveSettingsChoiceTile<StartupSpeedProfile>(
          icon: Icons.speed,
          title: '起播策略',
          value: preferences.startupSpeedProfile,
          choices: const [
            CoveSettingsChoice(value: StartupSpeedProfile.fast, label: '极速'),
            CoveSettingsChoice(value: StartupSpeedProfile.smart, label: '智能'),
            CoveSettingsChoice(value: StartupSpeedProfile.stable, label: '稳定'),
          ],
          onSelected: preferences.setStartupSpeedProfile,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.bolt,
          title: '详情页播放预热',
          subtitle: '提前协商播放信息，减少点击后的等待时间',
          value: preferences.detailPrewarmEnabled,
          onChanged: preferences.setDetailPrewarmEnabled,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.wifi,
          title: '详情页首段预读（仅 Wi-Fi）',
          subtitle: '仅 Wi-Fi 生效，部分严格 302/网盘服可能计入播放请求，按需开启',
          enabled: enabled,
          value: enabled && preferences.detailHeadPrefetchEnabled,
          onChanged: preferences.setDetailHeadPrefetchEnabled,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.skip_next_outlined,
          title: '下一集智能预读',
          subtitle: enabled ? '按网速和内存分配预算，当前播放优先' : '需要 MPV 或 Media3 并保留在线磁盘缓存',
          enabled: enabled,
          value:
              enabled &&
              (mpv
                  ? preferences.mpvPreloadNextEpisode
                  : preferences.exoPreloadNextEpisode),
          onChanged: mpv
              ? preferences.setMpvPreloadNextEpisode
              : preferences.setExoPreloadNextEpisode,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.network_check,
          title: '仅在 Wi-Fi 下预读',
          subtitle: '仅控制下一集。关闭后可能消耗移动流量，仍遵守磁盘缓存网络限制',
          enabled: enabled,
          value: preferences.nextPreloadWifiOnly,
          onChanged: preferences.setNextPreloadWifiOnly,
        ),
      ],
    );
  }

  Widget _playerEngineTile(BuildContext context) {
    return CoveSettingsChoiceTile<PlayerEnginePreference>(
      icon: Icons.play_circle_outline,
      title: context.l10n.text('播放器内核'),
      value: preferences.playerEngine,
      choices: [
        CoveSettingsChoice(
          value: PlayerEnginePreference.automatic,
          label: context.l10n.text('自动（推荐）'),
        ),
        if (!isWindowsDesktop)
          const CoveSettingsChoice(
            value: PlayerEnginePreference.exoPlayer,
            label: 'ExoPlayer',
          ),
        CoveSettingsChoice(
          value: PlayerEnginePreference.mpv,
          label: context.l10n.text('MPV（实验性）'),
        ),
        if (!kIsWeb)
          const CoveSettingsChoice(
            value: PlayerEnginePreference.mdk,
            label: 'MDK',
          ),
      ],
      onSelected: preferences.setPlayerEngine,
    );
  }

  Widget _playerDirectoryTile(
    BuildContext context, {
    required _SettingsDestination destination,
    required IconData icon,
    required String title,
  }) {
    final tile = CoveSettingsTile(
      icon: icon,
      title: context.l10n.text(title),
      onTap: () => _openDestination(context, destination),
    );
    if (!isWindowsDesktop) return tile;
    return _wrapWindowsHighlightTarget(context, destination, tile);
  }
}
