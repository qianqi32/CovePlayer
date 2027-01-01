part of 'player_page.dart';

class PlayerTimelinePanel extends StatefulWidget {
  const PlayerTimelinePanel({
    super.key,
    required this.entries,
    required this.chapters,
    required this.currentPosition,
    required this.clock,
    required this.onSelectPosition,
  });

  final List<PlayerTimelineEntry> entries;
  final List<PlayerTimelineChapter> chapters;
  final Duration Function() currentPosition;
  final String Function(Duration) clock;
  final ValueChanged<Duration> onSelectPosition;

  @override
  State<PlayerTimelinePanel> createState() => _PlayerTimelinePanelState();
}

class _PlayerTimelinePanelState extends State<PlayerTimelinePanel> {
  late final TextEditingController _searchController;
  late final ScrollController _chapterScrollController;
  late final ScrollController _entryScrollController;
  late List<PlayerTimelineEntry> _visibleEntries;
  Timer? _positionTimer;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _chapterScrollController = ScrollController();
    _entryScrollController = ScrollController();
    _visibleEntries = searchPlayerTimeline(widget.entries);
    _positionTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant PlayerTimelinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.entries, widget.entries)) {
      _visibleEntries = searchPlayerTimeline(widget.entries, query: _query);
    }
  }

  void _updateQuery(String value) {
    if (_query == value) return;
    setState(() {
      _query = value;
      _visibleEntries = searchPlayerTimeline(widget.entries, query: value);
    });
  }

  @override
  void dispose() {
    _positionTimer?.cancel();
    _searchController.dispose();
    _chapterScrollController.dispose();
    _entryScrollController.dispose();
    super.dispose();
  }

  Widget _searchField(BuildContext context) {
    final text = context.l10n;
    final androidTouch = defaultTargetPlatform == TargetPlatform.android;
    final clear = _query.isEmpty
        ? null
        : IconButton(
            tooltip: text.text('清除搜索'),
            onPressed: () {
              _searchController.clear();
              _updateQuery('');
            },
            icon: const Icon(Icons.clear_rounded),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: androidTouch
          ? TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: text.text('搜索字幕和弹幕'),
                hintStyle: const TextStyle(color: Colors.white54),
                prefixIconColor: Colors.white70,
                suffixIconColor: Colors.white70,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: clear,
                filled: true,
                fillColor: const Color(0xFF28282B),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide.none,
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _updateQuery,
            )
          : CoveTextField(
              controller: _searchController,
              placeholder: text.text('搜索字幕和弹幕'),
              prefix: const Icon(Icons.search_rounded),
              suffix: clear,
              textInputAction: TextInputAction.search,
              onChanged: _updateQuery,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final entries = _visibleEntries;
    final position = widget.currentPosition();
    final subtitle = text.format('{chapters} 个章节，{entries} 个条目', {
      'chapters': widget.chapters.length,
      'entries': widget.entries.length,
    });
    final listHeight = (MediaQuery.sizeOf(context).height * .34)
        .clamp(150.0, 340.0)
        .toDouble();
    final chapterHeight = (MediaQuery.sizeOf(context).height * .18)
        .clamp(96.0, 170.0)
        .toDouble();
    return FocusTraversalGroup(
      policy: WidgetOrderTraversalPolicy(),
      child: _PlayerOverlayPanel(
        title: text.text('时间轴'),
        subtitle: subtitle,
        children: [
          _searchField(context),
          if (widget.chapters.isNotEmpty) ...[
            _PlayerTimelineSectionTitle(
              icon: Icons.format_list_numbered_rounded,
              title: text.text('章节'),
            ),
            SizedBox(
              height: chapterHeight,
              child: ListView.builder(
                controller: _chapterScrollController,
                primary: false,
                itemCount: widget.chapters.length,
                itemBuilder: (context, index) {
                  final chapter = widget.chapters[index];
                  final active = chapter.contains(position);
                  return _PlayerTimelineListTile(
                    key: ValueKey(
                      'player-timeline-chapter-${chapter.start.inMilliseconds}',
                    ),
                    icon: Icons.bookmark_outline_rounded,
                    title: chapter.name,
                    detail: chapter.end == null
                        ? widget.clock(chapter.start)
                        : '${widget.clock(chapter.start)} - '
                              '${widget.clock(chapter.end!)}',
                    active: active,
                    autofocus: index == 0,
                    onTap: () => widget.onSelectPosition(chapter.start),
                  );
                },
              ),
            ),
          ],
          _PlayerTimelineSectionTitle(
            icon: Icons.notes_rounded,
            title: text.text('字幕和弹幕'),
          ),
          SizedBox(
            height: listHeight,
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      text.text('没有匹配的时间轴条目'),
                      style: _isCupertinoAndroidPlayer(context)
                          ? const TextStyle(color: Colors.white70)
                          : null,
                    ),
                  )
                : ListView.builder(
                    controller: _entryScrollController,
                    primary: false,
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      final active = entry.contains(position);
                      return _PlayerTimelineListTile(
                        key: ValueKey(
                          'player-timeline-entry-${entry.kind.name}-'
                          '${entry.start.inMilliseconds}-${entry.text}',
                        ),
                        icon: entry.kind == PlayerTimelineEntryKind.subtitle
                            ? Icons.subtitles_outlined
                            : Icons.chat_bubble_outline_rounded,
                        title: entry.text,
                        detail: '${entry.label}  ${widget.clock(entry.start)}',
                        active: active,
                        autofocus: widget.chapters.isEmpty && index == 0,
                        onTap: () => widget.onSelectPosition(entry.start),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTimelineSectionTitle extends StatelessWidget {
  const _PlayerTimelineSectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final darkPanel =
        defaultTargetPlatform == TargetPlatform.android ||
        style == CoveInterfaceStyle.material3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: darkPanel ? Colors.white70 : null),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              color: darkPanel ? Colors.white : null,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerTimelineListTile extends StatelessWidget {
  const _PlayerTimelineListTile({
    super.key,
    required this.icon,
    required this.title,
    required this.detail,
    required this.active,
    required this.autofocus,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool active;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final darkPanel =
        defaultTargetPlatform == TargetPlatform.android ||
        style == CoveInterfaceStyle.material3;
    final foreground = darkPanel
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;
    final secondary = darkPanel
        ? Colors.white60
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final apple = _isCupertinoAndroidPlayer(context);
    return _PlayerTimelineFocusableTile(
      title: title,
      detail: detail,
      autofocus: autofocus,
      onTap: onTap,
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        selected: active,
        selectedTileColor: apple
            ? const Color(0x1FFFFFFF)
            : darkPanel
            ? const Color(0x339FC5FF)
            : Theme.of(context).colorScheme.secondaryContainer,
        leading: Icon(
          icon,
          color: active
              ? apple
                    ? Colors.white
                    : const Color(0xFF9FC5FF)
              : darkPanel
              ? Colors.white70
              : null,
        ),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: apple
              ? CoveTextStyle.subheadline
                    .of(context)
                    .copyWith(color: foreground)
              : TextStyle(color: foreground),
        ),
        subtitle: Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: apple
              ? CoveTextStyle.footnote.of(context).copyWith(color: secondary)
              : TextStyle(color: secondary),
        ),
        onTap: onTap,
      ),
    );
  }
}

class _PlayerTimelineFocusableTile extends StatefulWidget {
  const _PlayerTimelineFocusableTile({
    required this.title,
    required this.detail,
    required this.autofocus,
    required this.onTap,
    required this.child,
  });

  final String title;
  final String detail;
  final bool autofocus;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_PlayerTimelineFocusableTile> createState() =>
      _PlayerTimelineFocusableTileState();
}

class _PlayerTimelineFocusableTileState
    extends State<_PlayerTimelineFocusableTile> {
  var _focused = false;
  var _hovered = false;

  void _keepFocusedTileVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_focused) return;
      unawaited(
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 120),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final focusColor = style == CoveInterfaceStyle.fluent
        ? const Color(0xFF4CC2FF)
        : Theme.of(context).colorScheme.primary;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      shortcuts: coveActivationShortcuts,
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      onFocusChange: (value) {
        if (mounted && _focused != value) setState(() => _focused = value);
        if (value) _keepFocusedTileVisible();
      },
      onShowFocusHighlight: (value) {
        if (!value && mounted && _focused) setState(() => _focused = false);
      },
      mouseCursor: SystemMouseCursors.click,
      child: MouseRegion(
        onEnter: (_) {
          if (mounted && !_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (mounted && _hovered) setState(() => _hovered = false);
        },
        child: Semantics(
          button: true,
          enabled: true,
          label: '${widget.title}, ${widget.detail}',
          onTap: widget.onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _focused || _hovered
                  ? focusColor.withValues(alpha: _focused ? .10 : .08)
                  : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
