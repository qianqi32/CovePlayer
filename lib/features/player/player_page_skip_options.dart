part of 'player_page.dart';

extension _PlayerPageSkipOptions on _PlayerControlLayer {
  Future<void> _showTouchSkipMenu(
    BuildContext anchorContext,
  ) => _withControlPanel(() async {
    final anchor = _playerMenuPosition(anchorContext);
    if (anchor == null) return;
    final choice = _isCupertinoAndroidPlayer(anchorContext)
        ? await _showCupertinoTouchSkipMenu(anchorContext, anchor)
        : await showCoveCupertinoGlassMenu<String>(
            context: anchorContext,
            position: anchor,
            constraints: BoxConstraints(
              minWidth: 150,
              maxWidth: 170,
              maxHeight: MediaQuery.sizeOf(anchorContext).height * .8,
            ),
            builder: (menuContext) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CoveCupertinoGlassMenuRow(
                    onPressed: () => Navigator.of(menuContext).pop('policies'),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '片头/片尾跳过方式',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const CoveCupertinoMenuDivider(),
                  CoveCupertinoGlassMenuRow(
                    enabled: maximum > 0 && position >= 0 && position < maximum,
                    onPressed: () =>
                        Navigator.of(menuContext).pop('introStart'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            menuContext.l10n.text('标记片头起点'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _introStartDetail(menuContext.l10n),
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  CoveCupertinoGlassMenuRow(
                    enabled:
                        manualIntroEnd != null ||
                        position > 0 && position < maximum,
                    onPressed: () => Navigator.of(menuContext).pop('introEnd'),
                    onLongPress: manualIntroEnd == null
                        ? null
                        : () => Navigator.of(menuContext).pop('clearIntro'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            menuContext.l10n.text('标记片头结束'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _introEndDetail(menuContext.l10n),
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (manualIntroDraftStart != null)
                    CoveCupertinoGlassMenuRow(
                      onPressed: () =>
                          Navigator.of(menuContext).pop('cancelIntroDraft'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          menuContext.l10n.text('取消片头起点'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  CoveCupertinoGlassMenuRow(
                    enabled:
                        manualOutroStart != null ||
                        position > 0 && position < maximum,
                    onPressed: () => Navigator.of(menuContext).pop('outro'),
                    onLongPress: manualOutroStart == null
                        ? null
                        : () => Navigator.of(menuContext).pop('clearOutro'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '标记片尾',
                            style: TextStyle(color: Colors.white, fontSize: 12),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            manualOutroStart == null
                                ? '将当前时间标记为片尾开始'
                                : '标记于 ${clock(manualOutroStart!)} · 长按清除片尾标记',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (onSeasonMarkers != null) ..._seasonActions(menuContext),
                  if (chapters.isNotEmpty) ...[
                    const CoveCupertinoMenuDivider(),
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '章节',
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ),
                    ),
                    CoveCupertinoGlassMenuRow(
                      onPressed: () =>
                          Navigator.of(menuContext).pop('chapters'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '章节 (${chapters.length})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
    if (!anchorContext.mounted) return;
    switch (choice) {
      case 'policies':
        await _showTouchSkipPolicies(anchorContext);
      case 'introStart':
        await onMarkIntroStart();
      case 'introEnd':
        await onMarkIntro();
      case 'cancelIntroDraft':
        await onCancelIntroDraft();
      case 'outro':
        await onMarkOutro();
      case 'season':
        await onSeasonMarkers?.call(false);
      case 'clearSeason':
        await onSeasonMarkers?.call(true);
      case 'clearIntro':
        await onClearIntro();
      case 'clearOutro':
        await onClearOutro();
      case 'chapters':
        await onShowChapters();
    }
  });

  List<Widget> _seasonActions(BuildContext menuContext) => [
    for (final action in [
      if (manualIntroEnd != null || manualOutroStart != null)
        ('season', '按当前时间应用到本季'),
      if (hasSeasonMarkers) ('clearSeason', '移除本季跳过规则'),
    ])
      CoveCupertinoGlassMenuRow(
        onPressed: () => Navigator.of(menuContext).pop(action.$1),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            action.$2,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      ),
  ];

  Future<String?> _showCupertinoTouchSkipMenu(
    BuildContext anchorContext,
    RelativeRect anchor,
  ) {
    final text = anchorContext.l10n;
    final viewport = MediaQuery.sizeOf(anchorContext);
    final width = _playerTouchMenuWidth(anchorContext);
    final center = (anchor.left + viewport.width - anchor.right) / 2;
    final left = (center - width / 2)
        .clamp(12.0, math.max(12.0, viewport.width - width - 12))
        .toDouble();
    final menuPosition = RelativeRect.fromLTRB(
      left,
      anchor.top,
      viewport.width - left - width,
      anchor.bottom,
    );
    String policyLabel(SegmentSkipPolicy policy) => text.text(switch (policy) {
      SegmentSkipPolicy.off => '关闭',
      SegmentSkipPolicy.showButton => '显示跳过按钮',
      SegmentSkipPolicy.automatic => '自动跳过',
    });

    return _showPlayerTouchMenu<String>(
      context: anchorContext,
      position: menuPosition,
      constraints: BoxConstraints(
        minWidth: width,
        maxWidth: width,
        maxHeight: viewport.height * .76,
      ),
      builder: (menuContext) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                text.text('跳过片头/片尾'),
                style: CoveTextStyle.footnote
                    .of(menuContext, emphasized: true)
                    .copyWith(color: Colors.white70),
              ),
            ),
            CoveCupertinoGlassMenuRow(
              onPressed: () => Navigator.of(menuContext).pop('policies'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            text.text('片头/片尾跳过方式'),
                            style: _playerTouchMenuLabel(menuContext),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${text.text('片头')} · ${policyLabel(preferences.introSkipPolicy)}\n'
                            '${text.text('片尾')} · ${policyLabel(preferences.outroSkipPolicy)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: CoveTextStyle.footnote
                                .of(menuContext)
                                .copyWith(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white60,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            const CoveCupertinoMenuDivider(inset: 16),
            _cupertinoSkipMarkerRow(
              menuContext,
              label: text.text('标记片头起点'),
              detail: _introStartDetail(text),
              enabled: maximum > 0 && position >= 0 && position < maximum,
              choice: 'introStart',
              clearChoice: null,
            ),
            _cupertinoSkipMarkerRow(
              menuContext,
              label: text.text('标记片头结束'),
              detail: _introEndDetail(text),
              enabled: manualIntroEnd != null || _positionIsMarkable,
              choice: 'introEnd',
              clearChoice: manualIntroEnd == null ? null : 'clearIntro',
            ),
            if (manualIntroDraftStart != null)
              _cupertinoSkipMarkerRow(
                menuContext,
                label: text.text('取消片头起点'),
                detail: text.text('放弃待完成的起点，保留已保存的片头标记'),
                enabled: true,
                choice: 'cancelIntroDraft',
                clearChoice: null,
              ),
            _cupertinoSkipMarkerRow(
              menuContext,
              label: text.text('标记片尾'),
              detail: manualOutroStart == null
                  ? text.text('将当前时间标记为片尾开始')
                  : '${clock(manualOutroStart!)} · ${text.text('长按清除片尾标记')}',
              enabled: manualOutroStart != null || _positionIsMarkable,
              choice: 'outro',
              clearChoice: manualOutroStart == null ? null : 'clearOutro',
            ),
            if (onSeasonMarkers != null) ..._seasonActions(menuContext),
            if (chapters.isNotEmpty) ...[
              const CoveCupertinoMenuDivider(inset: 16),
              CoveCupertinoGlassMenuRow(
                onPressed: () => Navigator.of(menuContext).pop('chapters'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    '${text.text('章节')} (${chapters.length})',
                    style: _playerTouchMenuLabel(menuContext),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _positionIsMarkable => position > 0 && position < maximum;

  String _introStartDetail(CoveLocalizations text) {
    final draft = manualIntroDraftStart;
    if (draft != null) {
      return text.format('起点 {time} · 等待标记结束', {'time': clock(draft)});
    }
    return text.text('将当前时间设为片头起点');
  }

  String _introEndDetail(CoveLocalizations text) {
    if (manualIntroDraftStart != null) return text.text('将当前时间设为片头结束');
    final end = manualIntroEnd;
    if (end == null) return text.text('未设置起点时从 00:00 开始');
    return text.format('片头 {start}–{end} · 长按清除', {
      'start': clock(manualIntroStart ?? Duration.zero),
      'end': clock(end),
    });
  }

  Widget _cupertinoSkipMarkerRow(
    BuildContext context, {
    required String label,
    required String detail,
    required bool enabled,
    required String choice,
    required String? clearChoice,
  }) => CoveCupertinoGlassMenuRow(
    enabled: enabled,
    onPressed: () => Navigator.of(context).pop(choice),
    onLongPress: clearChoice == null
        ? null
        : () => Navigator.of(context).pop(clearChoice),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _playerTouchMenuLabel(context)),
          const SizedBox(height: 4),
          Text(
            detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.footnote
                .of(context)
                .copyWith(color: Colors.white70),
          ),
        ],
      ),
    ),
  );

  Future<void> _showTouchSkipPolicies(BuildContext context) =>
      _withControlPanel(
        () => _showPlayerPanel<void>(
          context,
          builder: (panelContext) => AnimatedBuilder(
            animation: preferences,
            builder: (panelContext, _) => _PlayerOverlayPanel(
              title: panelContext.l10n.text('片头/片尾跳过方式'),
              children: [
                for (final intro in [true, false]) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        panelContext.l10n.text(intro ? '片头' : '片尾'),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  for (final policy in SegmentSkipPolicy.values)
                    _PlayerOverlayPanelAction(
                      label: panelContext.l10n.text(switch (policy) {
                        SegmentSkipPolicy.off => '关闭',
                        SegmentSkipPolicy.showButton => '显示跳过按钮',
                        SegmentSkipPolicy.automatic => '自动跳过',
                      }),
                      selected:
                          (intro
                              ? preferences.introSkipPolicy
                              : preferences.outroSkipPolicy) ==
                          policy,
                      onTap: () => unawaited(() async {
                        try {
                          if (intro) {
                            await preferences.setIntroSkipPolicy(policy);
                          } else {
                            await preferences.setOutroSkipPolicy(policy);
                          }
                        } on Object {
                          if (panelContext.mounted) {
                            showCoveFeedback(
                              panelContext,
                              panelContext.l10n.text('跳过方式保存失败'),
                              severity: CoveFeedbackSeverity.error,
                            );
                          }
                        }
                      }()),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
}
