part of 'apple_home_layout.dart';

class AppleHeroSkeleton extends StatelessWidget {
  const AppleHeroSkeleton({
    super.key,
    required this.background,
    this.message = '正在整理推荐内容',
  });

  final Color background;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final titleTextHeight = scaler.scale(22) * (28 / 22) * 2;
    final titleHeight = titleTextHeight > 62 ? titleTextHeight : 62.0;
    final metadataHeight = scaler.scale(11) * (16 / 11);
    final synopsisHeight = scaler.scale(12) * (18 / 12) * 2;
    final tint = AppleHomeTypography.ink(background).withValues(alpha: .07);
    Widget bar(double width, double height) => SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tint,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    );
    return CoveShimmer(
      child: Semantics(
        liveRegion: true,
        label: message,
        child: ExcludeSemantics(
          child: AppleHeroComposition(
            background: background,
            artwork: ColoredBox(color: background),
            immersivePhone: AppleHomeCanvas.usesPortraitPhoneLayout(context),
            title: SizedBox(
              height: titleHeight,
              child: Center(
                child: bar(
                  MediaQuery.sizeOf(context).width * .55,
                  scaler.scale(22),
                ),
              ),
            ),
            metadata: bar(152, metadataHeight),
            overviewContent: SizedBox(
              height: synopsisHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  bar(double.infinity, scaler.scale(11)),
                  bar(MediaQuery.sizeOf(context).width * .72, scaler.scale(11)),
                ],
              ),
            ),
            pageIndicators: bar(70, 6),
          ),
        ),
      ),
    );
  }
}

class AppleHomeRailSkeleton extends StatelessWidget {
  const AppleHomeRailSkeleton({
    super.key,
    this.landscape = true,
    this.library = false,
  });

  final bool landscape;
  final bool library;

  @override
  Widget build(BuildContext context) {
    final width = AppleHomeCanvas.railWidth(
      context,
      landscape: landscape,
      library: library,
    );
    final imageHeight = library && !CoveCupertinoLayout.isAndroidPad(context)
        ? 108.0
        : width * (landscape || library ? 9 / 16 : 1.5);
    final height =
        imageHeight + 8 + AppleHomeTypography.cardLabelHeight(context) + 12;
    final tint = Theme.of(context).colorScheme.onSurface.withValues(alpha: .06);
    return CoveShimmer(
      child: Semantics(
        label: '内容加载中',
        child: ExcludeSemantics(
          child: SizedBox(
            height: height,
            child: ListView.separated(
              padding: EdgeInsets.symmetric(
                horizontal: CoveCupertinoLayout.pageHorizontalInset(context),
              ),
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: CoveCupertinoLayout.isAndroidPad(context)
                  ? (MediaQuery.sizeOf(context).width / width).ceil()
                  : 3,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, _) => SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: imageHeight,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(width: width * .75, height: 12, color: tint),
                    const SizedBox(height: 5),
                    Container(width: width * .4, height: 10, color: tint),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
