part of 'cupertino_search_components.dart';

class CoveCupertinoSearchScopeSelector extends StatelessWidget {
  const CoveCupertinoSearchScopeSelector({
    super.key,
    required this.hasMyMedia,
    required this.hasPublicContent,
    required this.selected,
    required this.onChanged,
    this.segmented = false,
  });

  final bool hasMyMedia;
  final bool hasPublicContent;
  final CoveCupertinoSearchScope selected;
  final ValueChanged<CoveCupertinoSearchScope> onChanged;
  final bool segmented;

  @override
  Widget build(BuildContext context) {
    final scopes = <CoveCupertinoSearchScope, String>{
      if (hasMyMedia)
        CoveCupertinoSearchScope.myMedia: context.l10n.text('我的媒体'),
      if (hasPublicContent)
        CoveCupertinoSearchScope.publicContent: context.l10n.text('公开内容'),
    };
    if (scopes.isEmpty) return const SizedBox.shrink();
    if (scopes.length == 1) {
      final scope = scopes.keys.single;
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          CoveCupertinoTokens.pageHorizontalInset,
          8,
          CoveCupertinoTokens.pageHorizontalInset,
          8,
        ),
        child: Row(
          children: [
            Icon(
              scope == CoveCupertinoSearchScope.myMedia
                  ? CupertinoIcons.cloud
                  : CupertinoIcons.globe,
              size: 16,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                context.l10n.format('搜索范围：{scope}', {
                  'scope': _scopeLabel(context, scope),
                }),
                style: CoveCupertinoTypography.metadata(context),
              ),
            ),
          ],
        ),
      );
    }
    if (segmented) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: CoveCupertinoTokens.pageHorizontalInset,
          vertical: 4,
        ),
        child: AppleSegmentedControl<CoveCupertinoSearchScope>(
          value: selected,
          options: scopes,
          expanded: true,
          onChanged: onChanged,
        ),
      );
    }
    return SizedBox(
      height: (MediaQuery.textScalerOf(context).scale(13) * 1.3 + 20)
          .clamp(48.0, double.infinity)
          .toDouble(),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: CoveCupertinoTokens.pageHorizontalInset,
        ),
        children: [
          Center(
            child: Text(
              context.l10n.text('搜索范围'),
              style: CoveCupertinoTypography.metadata(context),
            ),
          ),
          const SizedBox(width: 8),
          for (final scope in scopes.entries) ...[
            Semantics(
              button: true,
              selected: scope.key == selected,
              child: CupertinoButton(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                color: scope.key == selected
                    ? CupertinoColors.tertiarySystemFill.resolveFrom(context)
                    : const Color(0x00000000),
                borderRadius: BorderRadius.circular(16),
                onPressed: () {
                  if (scope.key != selected) CoveHaptics.selection();
                  onChanged(scope.key);
                },
                child: Text(
                  scope.value,
                  style: CoveTextStyle.footnote
                      .of(context)
                      .copyWith(
                        color: scope.key == selected
                            ? CoveCupertinoColors.primaryText(context)
                            : CoveCupertinoColors.secondaryText(context),
                      ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  String _scopeLabel(BuildContext context, CoveCupertinoSearchScope scope) =>
      context.l10n.text(switch (scope) {
        CoveCupertinoSearchScope.myMedia => '我的媒体',
        CoveCupertinoSearchScope.publicContent => '公开内容',
      });
}

enum CoveCupertinoSearchMediaType {
  all,
  movies,
  series,
  episodes,
  videoAudio,
  collections,
}

/// The common choices stay visible; additional real server types live in the
/// adjacent picker rather than pretending to be the selected "all" segment.
class CoveCupertinoSearchTypeSelector<T extends Object>
    extends StatelessWidget {
  const CoveCupertinoSearchTypeSelector({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.moreLabel,
    this.onMore,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final String? moreLabel;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final ink = CoveCupertinoColors.primaryText(context);
    final surface = CupertinoColors.tertiarySystemFill.resolveFrom(context);
    final secondary = CoveCupertinoColors.secondaryText(context);
    Widget chip({
      required String label,
      required bool selected,
      required VoidCallback onTap,
      IconData? trailingIcon,
    }) => CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: AnimatedContainer(
        duration: CoveCupertinoTokens.immediateDuration,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: ShapeDecoration(
          color: selected ? ink.withValues(alpha: .14) : surface,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: CoveTextStyle.footnote
                  .of(context, emphasized: selected)
                  .copyWith(color: selected ? ink : secondary),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              Icon(trailingIcon, size: 12, color: selected ? ink : secondary),
            ],
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        CoveCupertinoTokens.pageHorizontalInset,
        2,
        CoveCupertinoTokens.pageHorizontalInset,
        10,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final entry in options.entries) ...[
              chip(
                label: entry.value,
                selected: value == entry.key,
                onTap: () => onChanged(entry.key),
              ),
              const SizedBox(width: 8),
            ],
            if (onMore != null)
              Semantics(
                button: true,
                selected: moreLabel != null,
                label: context.l10n.text(moreLabel ?? '更多类型'),
                child: ExcludeSemantics(
                  child: chip(
                    label: context.l10n.text(moreLabel ?? '更多'),
                    selected: moreLabel != null,
                    trailingIcon: CupertinoIcons.chevron_down,
                    onTap: onMore!,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CoveCupertinoSearchFilters extends StatelessWidget {
  const CoveCupertinoSearchFilters({
    super.key,
    required this.hasMyMedia,
    required this.hasPublicContent,
    required this.selectedScope,
    required this.onScopeChanged,
    required this.mediaType,
    required this.onMediaTypeChanged,
    required this.showMediaType,
    this.showScope = true,
    this.onMoreMediaTypes,
  });

  final bool hasMyMedia;
  final bool hasPublicContent;
  final CoveCupertinoSearchScope selectedScope;
  final ValueChanged<CoveCupertinoSearchScope> onScopeChanged;
  final CoveCupertinoSearchMediaType mediaType;
  final ValueChanged<CoveCupertinoSearchMediaType> onMediaTypeChanged;
  final bool showMediaType;
  final bool showScope;
  final VoidCallback? onMoreMediaTypes;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (showScope)
        CoveCupertinoSearchScopeSelector(
          hasMyMedia: hasMyMedia,
          hasPublicContent: hasPublicContent,
          selected: selectedScope,
          onChanged: onScopeChanged,
        ),
      if (showMediaType)
        CoveCupertinoSearchTypeSelector<CoveCupertinoSearchMediaType>(
          value: mediaType,
          options: {
            CoveCupertinoSearchMediaType.all: context.l10n.text('全部'),
            CoveCupertinoSearchMediaType.movies: context.l10n.text('电影'),
            CoveCupertinoSearchMediaType.series: context.l10n.text('剧集'),
          },
          moreLabel: switch (mediaType) {
            CoveCupertinoSearchMediaType.episodes => '单集',
            CoveCupertinoSearchMediaType.videoAudio => '视频与音频',
            CoveCupertinoSearchMediaType.collections => '合集与音乐',
            _ => null,
          },
          onMore: onMoreMediaTypes,
          onChanged: onMediaTypeChanged,
        ),
    ],
  );
}
