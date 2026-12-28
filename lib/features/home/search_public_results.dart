part of 'cupertino_search_page.dart';

class _CupertinoPublicMediaResults extends StatelessWidget {
  const _CupertinoPublicMediaResults({
    required this.items,
    required this.session,
    required this.tmdbToken,
    this.preferences,
  });

  final List<TmdbDiscoveryItem> items;
  final SessionController session;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => _useAndroidSearchPosters(context)
      ? _SearchPosterGrid(
          itemCount: items.length,
          itemBuilder: (context, index, width) => _publicSearchPoster(
            context,
            items[index],
            session,
            tmdbToken,
            preferences,
            width,
          ),
        )
      : Column(
          children: [
            for (var index = 0; index < items.length; index++) ...[
              if (index > 0)
                Container(
                  height: .5,
                  color: CoveCupertinoColors.hairline(context),
                ),
              CoveCupertinoSearchMediaRow(
                image: _publicLandscapeImage(
                  context,
                  items[index],
                  preferences,
                ),
                title: items[index].title,
                metadata: _publicMediaMetadata(items[index]),
                rating: items[index].rating,
                onTap: () => Navigator.of(context).push(
                  coveCupertinoPageRoute<void>(
                    context,
                    builder: (_) => CupertinoPublicDetail(
                      item: items[index],
                      session: session,
                      tmdbToken: tmdbToken,
                      preferences: preferences,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
}

class _CupertinoPublicPersonCard extends StatelessWidget {
  const _CupertinoPublicPersonCard({
    required this.person,
    required this.onTap,
    this.preferences,
  });

  final TmdbPersonSearchItem person;
  final AppPreferences? preferences;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    child: CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Column(
        children: [
          _CupertinoPersonImage(
            person: person,
            size: 78,
            preferences: preferences,
          ),
          const SizedBox(height: 7),
          Text(
            person.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.footnote
                .of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
          if (person.knownFor.isNotEmpty)
            Text(
              '${context.l10n.text('作品')} · ${person.knownFor.first}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CoveTextStyle.caption1
                  .of(context)
                  .copyWith(color: CoveCupertinoColors.secondaryText(context)),
            ),
        ],
      ),
    ),
  );
}

class _CupertinoPersonImage extends StatelessWidget {
  const _CupertinoPersonImage({
    required this.person,
    required this.size,
    this.preferences,
  });

  final TmdbPersonSearchItem person;
  final double size;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.person_fill,
          size: size * .36,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final url = tmdbImageUrl(
      person.profilePath,
      size: 'w185',
      preferences: preferences,
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : CovePosterImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class _CupertinoPublicPeopleGrid extends StatelessWidget {
  const _CupertinoPublicPeopleGrid({
    required this.people,
    required this.tmdbToken,
    this.preferences,
  });

  final List<TmdbPersonSearchItem> people;
  final String tmdbToken;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 12.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final scale =
          textScaler.scale(CoveTextStyle.footnote.size) /
          CoveTextStyle.footnote.size;
      final columns = ((constraints.maxWidth + spacing) / (96 * scale))
          .floor()
          .clamp(scale > 1 ? 2 : 3, 7)
          .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final imageSize = width.clamp(72, 112).toDouble();
      final height =
          imageSize +
          7 +
          textScaler.scale(CoveTextStyle.footnote.size) *
              CoveTextStyle.footnote.leading /
              CoveTextStyle.footnote.size +
          (people.any((person) => person.knownFor.isNotEmpty)
              ? textScaler.scale(CoveTextStyle.caption1.size) *
                    CoveTextStyle.caption1.leading /
                    CoveTextStyle.caption1.size
              : 0) +
          8;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: people.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final person = people[index];
          return _CupertinoPublicPersonGridCard(
            person: person,
            preferences: preferences,
            width: width,
            onTap: () => Navigator.of(context).push(
              coveCupertinoPageRoute<void>(
                context,
                builder: (_) => CupertinoPublicPersonDetail(
                  person: person,
                  tmdbToken: tmdbToken,
                  preferences: preferences,
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _CupertinoPublicPersonGridCard extends StatelessWidget {
  const _CupertinoPublicPersonGridCard({
    required this.person,
    required this.width,
    required this.onTap,
    this.preferences,
  });

  final TmdbPersonSearchItem person;
  final AppPreferences? preferences;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CupertinoButton(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    onPressed: onTap,
    child: Column(
      children: [
        _CupertinoPersonImage(
          person: person,
          size: width.clamp(72, 112),
          preferences: preferences,
        ),
        const SizedBox(height: 7),
        Text(
          person.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: CoveTextStyle.footnote
              .of(context, emphasized: true)
              .copyWith(color: CoveCupertinoColors.primaryText(context)),
        ),
        if (person.knownFor.isNotEmpty)
          Text(
            '${context.l10n.text('作品')} · ${person.knownFor.first}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: CoveTextStyle.caption1
                .of(context)
                .copyWith(color: CoveCupertinoColors.secondaryText(context)),
          ),
      ],
    ),
  );
}

class CupertinoPublicPersonDetail extends StatefulWidget {
  const CupertinoPublicPersonDetail({
    super.key,
    required this.person,
    this.tmdbToken = '',
    this.preferences,
    this.creditRole,
  });

  final TmdbPersonSearchItem person;
  final String tmdbToken;
  final AppPreferences? preferences;

  /// The person's role in the specific work that opened this page, if known.
  final String? creditRole;

  @override
  State<CupertinoPublicPersonDetail> createState() =>
      _CupertinoPublicPersonDetailState();
}

class _CupertinoPublicPersonDetailState
    extends State<CupertinoPublicPersonDetail> {
  late final TmdbClient _client = TmdbClient(
    token: widget.tmdbToken,
    preferences: widget.preferences,
  );
  late Future<TmdbPersonDetail?>? _detail = _loadDetail();
  var _showFullBiography = false;

  Future<TmdbPersonDetail?>? _loadDetail() => _client.isConfigured
      ? _client.person(
          MediaPerson(
            name: widget.person.name,
            providerIds: {'Tmdb': '${widget.person.id}'},
          ),
        )
      : null;

  void _retryDetail() => setState(() => _detail = _loadDetail());

  @override
  void dispose() {
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CoveCupertinoPage(
    title: '演员资料',
    role: CoveCupertinoPageRole.standard,
    children: [
      FutureBuilder<TmdbPersonDetail?>(
        future: _detail,
        builder: (context, snapshot) {
          final value = snapshot.data;
          final biography = value?.biography?.trim() ?? '';
          final metadata = <String>[
            if (value?.knownForDepartment?.trim().isNotEmpty == true)
              value!.knownForDepartment!.trim(),
            if (value?.birthday?.trim().isNotEmpty == true)
              value!.birthday!.trim(),
            if (value?.placeOfBirth?.trim().isNotEmpty == true)
              value!.placeOfBirth!.trim(),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 96,
                      child: _image(context, value?.profilePath),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            value?.name.trim().isNotEmpty == true
                                ? value!.name
                                : widget.person.name,
                            style: CoveCupertinoTypography.rootTitle(context),
                          ),
                          if (widget.creditRole?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 7),
                            Text(
                              '${context.l10n.text('饰')} ${widget.creditRole!.trim()}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                          if (metadata.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Text(
                              metadata.join(' · '),
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                          if (widget.person.knownFor.isNotEmpty) ...[
                            const SizedBox(height: 7),
                            Text(
                              '${context.l10n.text('代表作品')} · '
                              '${widget.person.knownFor.join('、')}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: CoveCupertinoTypography.metadata(context),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_detail == null)
                const CoveCupertinoStatus(message: 'TMDB 未配置，无法加载作品资料')
              else if (snapshot.connectionState != ConnectionState.done)
                const CoveCupertinoSearchStatusCard(
                  title: '正在加载演员资料',
                  subtitle: '',
                  loading: true,
                )
              else if (snapshot.hasError)
                CoveCupertinoStatus(message: '无法加载演员资料', onRetry: _retryDetail)
              else if (value == null)
                const CoveCupertinoStatus(message: '暂无详细演员资料')
              else ...[
                if (biography.isNotEmpty) ...[
                  Text(
                    biography,
                    maxLines: _showFullBiography || biography.length <= 200
                        ? null
                        : 5,
                    overflow: _showFullBiography || biography.length <= 200
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: CoveCupertinoTypography.status(context)
                        .copyWith(height: 1.5),
                  ),
                  if (biography.length > 200)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: CupertinoButton(
                        minimumSize: const Size(44, 40),
                        padding: EdgeInsets.zero,
                        onPressed: () => setState(
                          () => _showFullBiography = !_showFullBiography,
                        ),
                        child: Text(
                          context.l10n.text(_showFullBiography ? '收起' : '展开'),
                          style: CoveCupertinoTypography.body(context),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
                CoveCupertinoSearchSectionHeader(
                  leading: Icon(
                    CupertinoIcons.film,
                    size: 19,
                    color: CupertinoColors.secondaryLabel.resolveFrom(context),
                  ),
                  title: context.l10n.text('影视作品'),
                  count: value.credits.length,
                ),
                if (value.credits.isEmpty)
                  const CoveCupertinoStatus(message: '暂无影视作品')
                else
                  _CupertinoCreditGrid(
                    credits: value.credits,
                    preferences: widget.preferences,
                  ),
              ],
            ],
          );
        },
      ),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () async {
            final opened = await launchUrl(
              Uri.https('www.themoviedb.org', '/person/${widget.person.id}'),
              mode: LaunchMode.externalApplication,
            );
            if (!opened && context.mounted) {
              await showCoveDialog<void>(
                context,
                builder: (context) => material.AlertDialog(
                  title: const Text('无法打开外部链接'),
                  actions: [
                    material.FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('好'),
                    ),
                  ],
                ),
              );
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l10n.text('在 TMDB 查看')),
              const SizedBox(width: 5),
              const Icon(CupertinoIcons.arrow_up_right, size: 14),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _image(BuildContext context, String? detailPath) {
    final path = widget.person.profilePath?.trim().isNotEmpty == true
        ? widget.person.profilePath
        : detailPath;
    final url = tmdbImageUrl(path, preferences: widget.preferences);
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.person_fill,
          size: 38,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    return ClipOval(
      child: url == null
          ? placeholder
          : CovePosterImage(
              imageUrl: url,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}

class _CupertinoCreditGrid extends StatelessWidget {
  const _CupertinoCreditGrid({required this.credits, this.preferences});

  final List<TmdbCredit> credits;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const spacing = CoveCupertinoTokens.posterCardSpacing;
      final textScaler = MediaQuery.textScalerOf(context);
      const titleStyle = CoveTextStyle.subheadline;
      const metadataStyle = CoveTextStyle.caption1;
      final scale = textScaler.scale(titleStyle.size) / titleStyle.size;
      final columns =
          ((constraints.maxWidth + spacing) /
                  (CoveCupertinoTokens.posterCardWidth * scale))
              .floor()
              .clamp(scale > 1 ? 2 : 3, 7)
              .toInt();
      final width = (constraints.maxWidth - (columns - 1) * spacing) / columns;
      final captionHeight =
          7 +
          textScaler.scale(titleStyle.size) *
              titleStyle.leading /
              titleStyle.size *
              2 +
          3 +
          textScaler.scale(metadataStyle.size) *
              metadataStyle.leading /
              metadataStyle.size +
          12;
      final height =
          width / CoveCupertinoTokens.posterAspectRatio + captionHeight;
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: credits.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: spacing,
          mainAxisSpacing: 16,
          childAspectRatio: width / height,
        ),
        itemBuilder: (context, index) {
          final credit = credits[index];
          return _CupertinoCreditCard(credit: credit, preferences: preferences);
        },
      );
    },
  );
}

class _CupertinoCreditCard extends StatelessWidget {
  const _CupertinoCreditCard({required this.credit, this.preferences});

  final TmdbCredit credit;
  final AppPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    final url = tmdbImageUrl(
      credit.posterPath,
      size: 'w342',
      preferences: preferences,
    );
    final placeholder = ColoredBox(
      color: CupertinoColors.tertiarySystemGroupedBackground.resolveFrom(
        context,
      ),
      child: Center(
        child: Icon(
          CupertinoIcons.film,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ),
    );
    final metadata = <String>[
      if (credit.releaseDate?.trim().isNotEmpty == true)
        credit.releaseDate!.split('-').first,
      if (credit.character?.trim().isNotEmpty == true) credit.character!.trim(),
    ].join(' · ');
    return CupertinoButton(
      minimumSize: Size.zero,
      padding: EdgeInsets.zero,
      onPressed: () =>
          launchUrl(credit.url, mode: LaunchMode.externalApplication),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: CoveCupertinoTokens.posterAspectRatio,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(
                CoveCupertinoTokens.posterRadius,
              ),
              child: url == null
                  ? placeholder
                  : CovePosterImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => placeholder,
                      errorWidget: (_, _, _) => placeholder,
                    ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            credit.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.subheadline
                .of(context, emphasized: true)
                .copyWith(color: CoveCupertinoColors.primaryText(context)),
          ),
          if (metadata.isNotEmpty)
            Text(
              metadata,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CoveTextStyle.caption1
                  .of(context)
                  .copyWith(color: CoveCupertinoColors.secondaryText(context)),
            ),
        ],
      ),
    );
  }
}
