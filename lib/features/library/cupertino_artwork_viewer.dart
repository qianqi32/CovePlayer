import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../core/cache/cove_image_cache_manager.dart';
import '../../player/platform_channel_contract.dart';
import '../../ui/cove_poster_image.dart';

class ArtworkViewerEntry {
  const ArtworkViewerEntry({
    required this.uri,
    required this.suggestedFileName,
    this.previewUri,
    this.cacheKey,
    this.headers = const {},
  });
  final Uri uri;
  final Uri? previewUri;
  final Map<String, String> headers;
  final String? cacheKey;
  final String suggestedFileName;
}

void openArtworkViewer(
  BuildContext context,
  List<ArtworkViewerEntry> images,
  int index,
) {
  Navigator.of(context, rootNavigator: true).push(
    CupertinoPageRoute<void>(
      builder: (_) =>
          CoveArtworkViewerPage(images: images, initialIndex: index),
    ),
  );
}

Future<String?> saveArtworkBytes(Uint8List bytes, String name) async {
  final (extension, mime) = switch (bytes) {
    [0xff, 0xd8, 0xff, ...] => ('jpg', 'image/jpeg'),
    [137, 80, 78, 71, 13, 10, 26, 10, ...] => ('png', 'image/png'),
    [82, 73, 70, 70, _, _, _, _, 87, 69, 66, 80, ...] => ('webp', 'image/webp'),
    _ => throw const FormatException('Unsupported image'),
  };
  final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
  final filename = '$safe.$extension';
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    final result = await const MethodChannel(CovePlatformChannels.media3Control)
        .invokeMapMethod<String, dynamic>('saveGalleryImage', {
          'bytes': bytes,
          'fileName': filename,
          'mimeType': mime,
        });
    if (result == null) return null;
    return result['uri'] as String;
  }
  final location = await getSaveLocation(
    suggestedName: filename,
    acceptedTypeGroups: [
      XTypeGroup(label: extension, extensions: [extension]),
    ],
  );
  if (location == null) return null;
  await XFile.fromData(
    bytes,
    mimeType: mime,
    name: filename,
  ).saveTo(location.path);
  return location.path;
}

class CoveArtworkViewerPage extends StatefulWidget {
  const CoveArtworkViewerPage({
    super.key,
    required this.images,
    required this.initialIndex,
  });
  final List<ArtworkViewerEntry> images;
  final int initialIndex;
  @override
  State<CoveArtworkViewerPage> createState() => _ArtworkViewerState();
}

class _ArtworkViewerState extends State<CoveArtworkViewerPage> {
  late int index = widget.initialIndex;
  late final controller = PageController(initialPage: index);
  bool visible = true, saving = false, zoomed = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final entry = widget.images[index];
      final file = await CoveImageCacheManager.instance.getSingleFile(
        entry.uri.toString(),
        key: entry.cacheKey,
        headers: entry.headers,
      );
      final path = await saveArtworkBytes(
        await file.readAsBytes(),
        entry.suggestedFileName,
      );
      if (!mounted || path == null) return;
      showCoveFeedback(
        context,
        path.startsWith('content://media/')
            ? context.l10n.text('已保存到相册')
            : path.startsWith('content:')
            ? context.l10n.text('图片已保存')
            : context.l10n.format('已保存到 {path}', {'path': path}),
      );
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('图片保存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget button(IconData icon, String label, VoidCallback? tap) =>
      CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: tap,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Color(0x66000000),
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: tap == null
                ? const CupertinoActivityIndicator(color: CupertinoColors.white)
                : Icon(
                    icon,
                    semanticLabel: context.l10n.text(label),
                    size: 21,
                    color: CupertinoColors.white,
                  ),
          ),
        ),
      );
  @override
  Widget build(BuildContext context) {
    final count = widget.images.length;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: CupertinoPageScaffold(
        backgroundColor: CupertinoColors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              controller: controller,
              physics: zoomed ? const NeverScrollableScrollPhysics() : null,
              itemCount: count,
              onPageChanged: (i) => setState(() {
                index = i;
                zoomed = false;
              }),
              itemBuilder: (_, i) => _ArtworkZoom(
                entry: widget.images[i],
                toggle: () => setState(() => visible = !visible),
                onZoom: (value) {
                  if (index == i && zoomed != value) {
                    setState(() => zoomed = value);
                  }
                },
              ),
            ),
            IgnorePointer(
              ignoring: !visible,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: visible ? 1 : 0,
                child: SafeArea(
                  minimum: const EdgeInsets.all(14),
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topLeft,
                        child: button(
                          CupertinoIcons.back,
                          '返回',
                          () => Navigator.pop(context),
                        ),
                      ),
                      if (!kIsWeb &&
                          defaultTargetPlatform != TargetPlatform.iOS)
                        Align(
                          alignment: Alignment.topRight,
                          child: button(
                            CupertinoIcons.arrow_down_to_line,
                            '保存图片',
                            saving ? null : save,
                          ),
                        ),
                      if (count > 1)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: _indicator(count),
                        ),
                      if (defaultTargetPlatform == TargetPlatform.windows) ...[
                        if (index > 0)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: button(
                              CupertinoIcons.chevron_left,
                              '上一张',
                              () => controller.previousPage(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              ),
                            ),
                          ),
                        if (index + 1 < count)
                          Align(
                            alignment: Alignment.centerRight,
                            child: button(
                              CupertinoIcons.chevron_right,
                              '下一张',
                              () => controller.nextPage(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOut,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _indicator(int count) {
    if (count > 9) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            color: const Color(0x66000000),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Text(
              '${index + 1} / $count',
              style: const TextStyle(
                color: CupertinoColors.white,
                fontSize: 13,
              ),
            ),
          ),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
            width: index == i ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index
                  ? CupertinoColors.white
                  : const Color(0x66FFFFFF),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
      ],
    );
  }
}

class _ArtworkZoom extends StatefulWidget {
  const _ArtworkZoom({
    required this.entry,
    required this.toggle,
    required this.onZoom,
  });
  final ArtworkViewerEntry entry;
  final VoidCallback toggle;
  final ValueChanged<bool> onZoom;
  @override
  State<_ArtworkZoom> createState() => _ArtworkZoomState();
}

class _ArtworkZoomState extends State<_ArtworkZoom> {
  late final transform = TransformationController()..addListener(changed);
  void changed() => widget.onZoom(transform.value.getMaxScaleOnAxis() > 1.001);
  Offset point = Offset.zero;
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.toggle,
      onDoubleTapDown: (d) => point = d.localPosition,
      onDoubleTap: () {
        transform.value = transform.value.isIdentity()
            ? (Matrix4.identity()
                ..translateByDouble(-point.dx, -point.dy, 0, 1)
                ..scaleByDouble(2, 2, 1, 1))
            : Matrix4.identity();
      },
      child: InteractiveViewer(
        transformationController: transform,
        maxScale: 4,
        child: CovePosterImage(
          imageUrl: entry.uri.toString(),
          cacheManager: CoveImageCacheManager.instance,
          cacheKey: entry.cacheKey,
          httpHeaders: entry.headers,
          fit: BoxFit.contain,
          errorWidget: (_, _, _) =>
              entry.previewUri == null || entry.previewUri == entry.uri
              ? const Icon(CupertinoIcons.photo, color: CupertinoColors.white)
              : CovePosterImage(
                  imageUrl: entry.previewUri.toString(),
                  cacheManager: CoveImageCacheManager.instance,
                  httpHeaders: entry.headers,
                  fit: BoxFit.contain,
                ),
        ),
      ),
    );
  }
}
