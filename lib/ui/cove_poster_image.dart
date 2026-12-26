import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../app/cove_motion.dart';
import '../app/device_capabilities.dart';

/// 只限制内存解码尺寸，保留磁盘原图、鉴权头和业务缓存键。
class CovePosterImage extends StatelessWidget {
  const CovePosterImage({
    super.key,
    required this.imageUrl,
    this.httpHeaders,
    this.cacheKey,
    this.cacheManager,
    this.width,
    this.height,
    this.fit,
    this.alignment = Alignment.center,
    this.filterQuality = FilterQuality.low,
    this.placeholder,
    this.errorWidget,
    this.imageBuilder,
    this.fadeInDuration = CoveMotion.image,
    this.fadeOutDuration = Duration.zero,
    this.memCacheWidth,
  });

  static ScrollCacheExtent get railCacheExtent => ScrollCacheExtent.viewport(
    DeviceCapabilities.prefersReducedEffects ? .3 : 1,
  );

  final String imageUrl;
  final Map<String, String>? httpHeaders;
  final String? cacheKey;
  final BaseCacheManager? cacheManager;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Alignment alignment;
  final FilterQuality filterQuality;
  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;
  final ImageWidgetBuilder? imageBuilder;
  final Duration fadeInDuration;
  final Duration fadeOutDuration;
  final int? memCacheWidth;

  static Widget _placeholder(BuildContext context, String url) =>
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x20787880), Color(0x0c787880)],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final logical = constraints.constrainWidth(width ?? double.infinity);
      final ratio = MediaQuery.devicePixelRatioOf(context);
      final limit = DeviceCapabilities.prefersReducedEffects ? 1280 : 2560;
      // 宽度分桶，避免窗口微调、分屏拖动时为相邻像素重复解码。
      int pixels(double value) =>
          ((value * ratio / 32).ceil() * 32).clamp(32, limit);
      final decodeWidth =
          memCacheWidth ?? (logical.isFinite ? pixels(logical) : null);
      final logicalHeight = constraints.constrainHeight(
        height ?? double.infinity,
      );
      final decodeHeight = decodeWidth == null && logicalHeight.isFinite
          ? pixels(logicalHeight)
          : null;
      final builder = imageBuilder;
      return CachedNetworkImage(
        imageUrl: imageUrl,
        httpHeaders: httpHeaders,
        cacheKey: cacheKey,
        cacheManager: cacheManager,
        width: width,
        height: height,
        fit: fit,
        alignment: alignment,
        memCacheWidth: decodeWidth,
        memCacheHeight: decodeHeight,
        filterQuality: filterQuality,
        fadeInCurve: CoveMotion.feedbackCurve,
        fadeInDuration: CoveMotion.duration(
          context,
          standard: fadeInDuration,
          reduced: Duration.zero,
        ),
        fadeOutDuration: CoveMotion.duration(
          context,
          standard: fadeOutDuration,
          reduced: Duration.zero,
        ),
        placeholder: placeholder ?? _placeholder,
        errorWidget: errorWidget,
        // CachedNetworkImage 回调传出原始 provider，使用相同尺寸才能复用首帧。
        imageBuilder: builder == null
            ? null
            : (context, provider) => builder(
                context,
                ResizeImage.resizeIfNeeded(decodeWidth, decodeHeight, provider),
              ),
      );
    },
  );
}
