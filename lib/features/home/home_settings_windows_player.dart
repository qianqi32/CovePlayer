part of 'home_page.dart';

extension _WindowsPlayerSettings on _SettingsTabState {
  List<Widget> _windowsEngineSections(BuildContext context) {
    final engine = preferences.playerEngine == PlayerEnginePreference.exoPlayer
        ? PlayerEnginePreference.automatic
        : preferences.playerEngine;
    final mdk = engine == PlayerEnginePreference.mdk;
    return [
      _EngineSection(engine, false, preferences.setPlayerEngine),
      CoveSettingsSection(
        title: mdk ? 'MDK 内核参数' : 'MPV 内核参数',
        children: [
          if (mdk)
            CoveSettingsChoiceTile<SeekMode>(
              icon: Icons.forward,
              title: 'MDK 定位方式',
              value: preferences.seekMode,
              choices: _seekModeChoices(context),
              onSelected: preferences.setSeekMode,
            )
          else ...[
            CoveSettingsSliderTile(
              icon: Icons.volume_up_outlined,
              title: '音量增强',
              value: preferences.playerUiPreferences.volumeGainDb.toDouble(),
              min: 0,
              max: 12,
              divisions: 12,
              valueLabel: '+${preferences.playerUiPreferences.volumeGainDb} dB',
              onChanged: (value) => preferences.setPlayerUiPreferences(
                preferences.playerUiPreferences.copyWith(
                  volumeGainDb: value.round(),
                ),
              ),
            ),
            ..._mpvTiles(context, grouped: true),
          ],
        ],
      ),
    ];
  }

  List<Widget> _windowsPlaybackOptions(BuildContext context) {
    final ui = preferences.playerUiPreferences;
    return [
      CoveSettingsChoiceTile<PlaybackFallbackEngine>(
        icon: Icons.swap_horiz,
        title: '自动切换内核',
        value: preferences.playbackFallbackEngine,
        choices: [
          for (final engine in PlaybackFallbackEngine.values)
            CoveSettingsChoice(
              value: engine,
              label: engine == PlaybackFallbackEngine.off
                  ? '关闭'
                  : engine.name.toUpperCase(),
            ),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(playbackFallbackEngine: value),
        ),
      ),
      CoveSettingsChoiceTile<EpisodePanelStyle>(
        icon: Icons.playlist_play,
        title: '选集展示方式',
        value: preferences.episodePanelStyle ?? EpisodePanelStyle.side,
        choices: const [
          CoveSettingsChoice(value: EpisodePanelStyle.bottom, label: '底部弹出'),
          CoveSettingsChoice(value: EpisodePanelStyle.side, label: '右侧滑出'),
        ],
        onSelected: (value) => preferences.setPlayerUiPreferences(
          ui.copyWith(episodePanelStyle: value),
        ),
      ),
      _customButtonsTile(context),
    ];
  }
}
