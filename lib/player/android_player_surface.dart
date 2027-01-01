import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// 直接合成播放器的 SurfaceView，避免切核后虚拟显示器的异步尺寸回调
/// 继续访问已释放的 SurfaceProducer。
class AndroidPlayerSurface extends StatelessWidget {
  const AndroidPlayerSurface({
    super.key,
    required this.viewType,
    this.creationParams,
    this.onPlatformViewCreated,
  });

  final String viewType;
  final Map<String, Object?>? creationParams;
  final ValueChanged<int>? onPlatformViewCreated;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    return PlatformViewLink(
      viewType: viewType,
      surfaceFactory: (context, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
        gestureRecognizers: const {},
      ),
      onCreatePlatformView: (params) {
        final controller = PlatformViewsService.initExpensiveAndroidView(
          id: params.id,
          viewType: params.viewType,
          layoutDirection: direction,
          creationParams: creationParams,
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => params.onFocusChanged(true),
        );
        controller.addOnPlatformViewCreatedListener(
          params.onPlatformViewCreated,
        );
        final onCreated = onPlatformViewCreated;
        if (onCreated != null) {
          controller.addOnPlatformViewCreatedListener(onCreated);
        }
        controller.create();
        return controller;
      },
    );
  }
}
