part of 'media_detail_page.dart';

extension _MediaDetailArtworkRails on _DetailContentState {
  Widget _cupertinoPeopleSection(BuildContext context, MediaDetail detail) {
    final people = detail.people
        .where((person) => person.name.trim().isNotEmpty)
        .toList(growable: false);
    final textScale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '演职人员'),
        const SizedBox(height: 12),
        SizedBox(
          height: 84 + 46 * textScale.clamp(1.0, 1.8),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: people.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final person = people[index];
              final image = !person.hasId || person.primaryImageTag == null
                  ? null
                  : MediaImageRequest.primaryForId(
                      server,
                      itemId: person.id!,
                      primaryImageTag: person.primaryImageTag,
                      imageBaseUrl: person.imageBaseUrl,
                      role: MediaImageRole.poster,
                      quality: AppDisplayLayoutScope.imageQualityOf(context),
                      maxHeight: 240,
                    );
              final subtitle = person.role?.trim().isNotEmpty == true
                  ? person.role!.trim()
                  : _creditTypeLabel(context, person.type);
              return SizedBox(
                width: 82,
                child: cupertino.CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: onOpenPerson == null || !person.hasId
                      ? null
                      : () => onOpenPerson!(person),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 78,
                        height: 78,
                        child: ClipOval(
                          child: image == null
                              ? ColoredBox(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  child: Icon(
                                    cupertino.CupertinoIcons.person_fill,
                                    size: 28,
                                    color: CoveCupertinoColors.secondaryText(
                                      context,
                                    ),
                                  ),
                                )
                              : _cupertinoRemoteImage(context, image),
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: CoveTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(
                              fontWeight: FontWeight.w700,
                              color: CoveCupertinoColors.primaryText(context),
                            ),
                      ),
                      if (subtitle != null && subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: CoveTextStyle.caption2
                              .of(context)
                              .copyWith(
                                color: CoveCupertinoColors.secondaryText(
                                  context,
                                ),
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _cupertinoArtworkSection(BuildContext context, MediaDetail detail) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final backdropTag = detail.backdropImageTag?.trim();
    final parentBackdropId = detail.parentBackdropItemId?.trim();
    final parentBackdropTag = detail.parentBackdropImageTag?.trim();
    final backdrop = backdropTag?.isNotEmpty == true
        ? MediaImageRequest.backdrop(
            server,
            detail,
            role: MediaImageRole.detailHero,
            quality: quality,
          )
        : parentBackdropId?.isNotEmpty == true &&
              parentBackdropTag?.isNotEmpty == true
        ? MediaImageRequest.backdropForId(
            server,
            itemId: parentBackdropId!,
            backdropImageTag: parentBackdropTag!,
            imageBaseUrl: detail.imageBaseUrl,
            role: MediaImageRole.detailHero,
            quality: quality,
          )
        : null;
    final primaryTag = detail.primaryImageTag?.trim();
    final seriesId = detail.seriesId?.trim();
    final seriesPrimaryTag = detail.seriesPrimaryImageTag?.trim();
    final poster = primaryTag?.isNotEmpty == true
        ? MediaImageRequest.primary(
            server,
            detail,
            role: MediaImageRole.poster,
            quality: quality,
          )
        : seriesId?.isNotEmpty == true && seriesPrimaryTag?.isNotEmpty == true
        ? MediaImageRequest.primaryForId(
            server,
            itemId: seriesId!,
            primaryImageTag: seriesPrimaryTag,
            imageBaseUrl: detail.imageBaseUrl,
            role: MediaImageRole.poster,
            quality: quality,
          )
        : null;
    if (backdrop == null && poster == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '艺术图'),
        const SizedBox(height: 12),
        SizedBox(
          height: (MediaQuery.sizeOf(context).width * .46).clamp(160.0, 240.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (backdrop != null)
                Expanded(
                  flex: 5,
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(14),
                    child: _cupertinoRemoteImage(context, backdrop),
                  ),
                ),
              if (poster != null) ...[
                if (backdrop != null) const SizedBox(width: 12),
                Expanded(
                  flex: backdrop == null ? 5 : 2,
                  child: ClipRSuperellipse(
                    borderRadius: BorderRadius.circular(14),
                    child: _cupertinoRemoteImage(context, poster),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _cupertinoRailPlaceholder(BuildContext context, String title) =>
      Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cupertinoDetailSectionTitle(context, title),
            const SizedBox(height: 12),
            SizedBox(
              height: _DetailContentState._railHeight,
              child: CoveShimmer(
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount:
                      (MediaQuery.sizeOf(context).width /
                              CoveCupertinoTokens.posterCardWidth)
                          .ceil(),
                  separatorBuilder: (_, _) => const SizedBox(
                    width: CoveCupertinoTokens.posterCardSpacing,
                  ),
                  itemBuilder: (_, _) => const SizedBox(
                    width: CoveCupertinoTokens.posterCardWidth,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 48),
                      child: ColoredBox(color: Color(0x30787880)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _cupertinoRailSection(
    BuildContext context, {
    required String title,
    required List<MediaItem> items,
    required ValueChanged<MediaItem> onOpen,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _cupertinoDetailSectionTitle(context, title),
      const SizedBox(height: 12),
      SizedBox(
        height: _DetailContentState._railHeight,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: items.length,
          separatorBuilder: (_, _) =>
              const SizedBox(width: CoveCupertinoTokens.posterCardSpacing),
          itemBuilder: (context, index) => _cupertinoMediaCard(
            context,
            items[index],
            onTap: () => onOpen(items[index]),
          ),
        ),
      ),
    ],
  );

  Widget _cupertinoMediaCard(
    BuildContext context,
    MediaItem item, {
    required VoidCallback? onTap,
    bool landscape = false,
    double? cardWidth,
    bool compact = false,
    double? compactImageWidth,
    bool selected = false,
    bool? playedOverride,
  }) {
    final quality = AppDisplayLayoutScope.imageQualityOf(context);
    final candidates = landscape && item.type == 'Episode'
        ? MediaImageRequest.episodeCandidates(
            server,
            item,
            quality: quality,
            fallbackSeries: contextDetail ?? detail,
          )
        : [
            MediaImageRequest.bestAvailable(
              server,
              item,
              landscape: landscape,
              role: landscape ? MediaImageRole.episode : MediaImageRole.poster,
              quality: quality,
            ),
          ];
    final width =
        cardWidth ??
        (landscape
            ? CoveCupertinoTokens.landscapeCardWidth
            : CoveCupertinoTokens.posterCardWidth);
    final imageWidth = compact ? (compactImageWidth ?? 112.0) : width;
    final imageHeight = landscape
        ? imageWidth / CoveCupertinoTokens.landscapeAspectRatio
        : imageWidth / CoveCupertinoTokens.posterAspectRatio;
    final imageInner = ClipRSuperellipse(
      borderRadius: BorderRadius.circular(selected ? 14 : 16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _CupertinoFallbackRemoteImage(candidates: candidates),
          if (item.type == 'Episode' && (playedOverride ?? item.isPlayed))
            Positioned(
              top: 7,
              right: 7,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xE634C759),
                  shape: BoxShape.circle,
                ),
                child: const SizedBox.square(
                  dimension: 20,
                  child: Icon(
                    cupertino.CupertinoIcons.check_mark,
                    size: 12.5,
                    color: cupertino.CupertinoColors.white,
                  ),
                ),
              ),
            ),
          if (item.hasResume)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 32,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xB3000000)],
                  ),
                ),
              ),
            ),
          if ((item.resumeTicks ?? 0) > 0 && (item.runtimeTicks ?? 0) > 0)
            Positioned(
              left: 8,
              right: 8,
              bottom: 7,
              child: ClipRSuperellipse(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  value: (item.resumeTicks! / item.runtimeTicks!).clamp(
                    0.0,
                    1.0,
                  ),
                  color: cupertino.CupertinoColors.white,
                  backgroundColor: const Color(0x59FFFFFF),
                ),
              ),
            ),
        ],
      ),
    );
    final artwork = SizedBox(
      width: imageWidth,
      height: imageHeight,
      child: selected
          ? DecoratedBox(
              decoration: ShapeDecoration(
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: CoveCupertinoColors.primaryText(context),
                    width: 2,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2.5),
                child: imageInner,
              ),
            )
          : imageInner,
    );
    final epNumStr = item.indexNumber?.toString().padLeft(2, '0');
    final information = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.type == 'Episode' && epNumStr != null
              ? 'E$epNumStr · ${item.name}'
              : item.name,
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.subheadline
              .of(context, emphasized: true)
              .copyWith(
                fontWeight: FontWeight.w700,
                color: CoveCupertinoColors.primaryText(context),
              ),
        ),
        if (landscape) ...[
          const SizedBox(height: 3),
          Text(
            [
              ?_episodeDurationLabel(item),
              if (item.premiereDate?.isNotEmpty == true)
                item.premiereDate!.split('T').first
              else if (item.year != null)
                '${item.year}',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.caption1
                .of(context)
                .copyWith(
                  color: CoveCupertinoColors.secondaryText(context),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          if (item.overview?.trim().isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                item.overview!.trim(),
                maxLines: compact ? 2 : 2,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.footnote
                    .of(context)
                    .copyWith(
                      height: 1.38,
                      color: CoveCupertinoColors.secondaryText(context),
                    ),
              ),
            ),
        ],
      ],
    );
    final card = SizedBox(
      width: width,
      child: CovePressable(
        enabled: onTap != null,
        child: cupertino.CupertinoButton(
          padding: EdgeInsets.zero,
          alignment: Alignment.topLeft,
          onPressed: onTap,
          child: compact
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    artwork,
                    const SizedBox(width: 12),
                    Expanded(child: information),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [artwork, const SizedBox(height: 8), information],
                ),
        ),
      ),
    );
    if (onTap == null) return card;
    return CupertinoMediaMenu(
      server: server,
      item: item,
      played: playedOverride ?? _cupertinoPlayedOverrides[item.id],
      favorite: _cupertinoFavoriteOverrides[item.id],
      onFavorite: (value) => _setCupertinoFavorite(item, value),
      onPlayed: (value) => _setCupertinoPlayed(item, value),
      child: card,
    );
  }

  Widget _cupertinoLinksSection(
    BuildContext context,
    List<MediaDetailLinkItem> links,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primaryText = CoveCupertinoColors.primaryText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cupertinoDetailSectionTitle(context, '链接'),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < links.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => unawaited(
                      launchUrl(
                        links[i].uri,
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    child: Ink(
                      decoration: ShapeDecoration(
                        color: dark
                            ? Colors.black.withValues(alpha: 0.22)
                            : Colors.black.withValues(alpha: 0.05),
                        shape: const RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.all(Radius.circular(1000)),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        child: Text(
                          links[i].label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: primaryText.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
