import 'package:flutter/cupertino.dart';

import '../../ui/cove_poster_image.dart';
import '../../core/storage/app_preferences.dart';
import '../../app/cove_cupertino_design.dart';
import '../library/tmdb_api.dart';
import 'recommended_home.dart';

Iterable<CupertinoHomeDataProvider> _providers(
  CupertinoHomePageConfiguration page,
) sync* {
  if (page.carouselEnabled) yield page.carouselSource.provider;
  for (final component in page.components.where((c) => !c.hidden)) {
    if (component.view.isCategory) {
      yield* component.categories.map((entry) => entry.source.provider);
    } else {
      yield component.dataSource.provider;
    }
  }
}

bool usesOnlyTmdb(CupertinoHomePageConfiguration page) =>
    _providers(page)
        .every((provider) => provider == CupertinoHomeDataProvider.tmdb);
bool hasTmdbContent(CupertinoHomePageConfiguration page) =>
    _providers(page).contains(CupertinoHomeDataProvider.tmdb);

class CupertinoPublicHome extends StatefulWidget {
  const CupertinoPublicHome({
    super.key,
    required this.preferences,
    required this.sourceControl,
  });
  final AppPreferences preferences;
  final Widget sourceControl;
  @override
  State<CupertinoPublicHome> createState() => _CupertinoPublicHomeState();
}

class _CupertinoPublicHomeState extends State<CupertinoPublicHome> {
  late Future<void>? initial =
      widget.preferences.tmdbReadAccessToken.trim().isEmpty
      ? null
      : widget.preferences.initializeCupertinoHomePage(
          recommendedHomePage('recommended'),
        );
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const CoveCupertinoBackdrop(),
      SafeArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: CoveCupertinoLayout.pageHorizontalInset(context),
              vertical: 8,
            ),
            child: widget.sourceControl,
          ),
        ),
      ),
      Center(
        child: FutureBuilder<void>(
          future: initial,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return CupertinoButton(
                onPressed: () => setState(
                  () =>
                      initial = widget.preferences.initializeCupertinoHomePage(
                        recommendedHomePage('recommended'),
                      ),
                ),
                child: const Text('推荐页保存失败，点击重试'),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const CupertinoActivityIndicator();
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  CupertinoIcons.archivebox,
                  size: 46,
                  color: CupertinoColors.tertiaryLabel.resolveFrom(context),
                ),
                const SizedBox(height: 14),
                Text(
                  '无可用资源',
                  style: CoveCupertinoTypography.sectionTitle(context),
                ),
                const SizedBox(height: 6),
                Text(
                  '请在资源管理中添加媒体服务器',
                  style: CoveCupertinoTypography.metadata(context),
                ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class TmdbAttribution extends StatelessWidget {
  const TmdbAttribution({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
    child: Text(
      '公开资料来自 TMDB。\nThis product uses the TMDB API but is not endorsed or certified by TMDB.',
      textAlign: TextAlign.center,
      style: CoveCupertinoTypography.metadata(context).copyWith(fontSize: 11),
    ),
  );
}

class CupertinoPublicImage extends StatelessWidget {
  const CupertinoPublicImage({super.key, required this.item, this.preferences});
  final TmdbDiscoveryItem item;
  final AppPreferences? preferences;
  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: CupertinoColors.systemGrey5.resolveFrom(context),
      child: const Center(child: Icon(CupertinoIcons.film)),
    );
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(8),
      child: item.posterPath == null
          ? placeholder
          : CovePosterImage(
              imageUrl: tmdbImageUrl(
                item.posterPath,
                size: 'w342',
                preferences: preferences,
              )!,
              fit: BoxFit.cover,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
