import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/scheduler.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../app/cove_cupertino_scope.dart';
import '../app/device_capabilities.dart';
import '../core/diagnostics/runtime_diagnostic_log.dart';
import '../core/storage/app_preferences.dart';

enum AppleMaterialPath {
  solid,
  frosted,
  frostedLiquidFallback,
  opticalCompositor,
}

abstract final class AppleMaterialDiagnostics {
  // Build-only trial controls: no user preference keys or source versions change.
  static const trial = String.fromEnvironment('COVE_APPLE_MATERIAL_TRIAL');
  static const traceFrames = bool.fromEnvironment('COVE_APPLE_PERF_TRACE');
  static final ValueNotifier<Map<String, AppleMaterialPath>> paths =
      ValueNotifier(const <String, AppleMaterialPath>{});
  // 独立于日志分类/增强开关的有界当前快照，不含服务器或媒体身份。
  static final ValueNotifier<Map<String, Map<String, Object?>>> snapshots =
      ValueNotifier(const <String, Map<String, Object?>>{});
  static final Map<String, String> _published = {};
  static bool _tracing = false;
  static int _window = 0;
  // 普通 Release 也可临时取证，不持久化或替用户改材质偏好。
  static final ValueNotifier<bool> frameTracing = ValueNotifier(traceFrames);
  static Timer? _traceExpiry;

  static void setFrameTracing(bool enabled) {
    _traceExpiry?.cancel();
    frameTracing.value = enabled;
    if (enabled) {
      _traceExpiry = Timer(const Duration(minutes: 15), () {
        frameTracing.value = false;
      });
    }
  }

  static void publishHomeScroll({
    required String behavior,
    required String backgroundStyle,
    required bool collapsed,
    required double pixels,
    required String trigger,
  }) {
    final fields = <String, Object?>{
      'bottom_bar_behavior': behavior,
      'background_style': backgroundStyle,
      'collapsed_requested': collapsed,
      'visible_shape': behavior == 'alwaysVisible' || !collapsed
          ? 'expanded'
          : behavior == 'hide'
          ? 'hidden'
          : 'two_orbs',
      'scroll_pixels': pixels,
      'trigger': trigger,
    };
    snapshots.value = Map.unmodifiable({
      ...snapshots.value,
      'home-scroll': Map<String, Object?>.unmodifiable(fields),
    });
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.platform,
      event: 'apple_home_scroll',
      fields: fields,
    );
  }

  static void publish(
    String role,
    AppleMaterialPath path,
    String reason,
    Rect? rect, {
    required String requestedMaterial,
    required double pixelRatio,
    required bool shaderAssetsReady,
    required bool shaderAssetsFailed,
    required bool shaderFilterSupported,
    required bool premiumRenderNodePresent,
  }) {
    final signature =
        '$path|$reason|$rect|$pixelRatio|$requestedMaterial|'
        '$shaderAssetsReady|$shaderAssetsFailed|$premiumRenderNodePresent';
    if (_published[role] == signature) return;
    _published[role] = signature;
    paths.value = Map.unmodifiable({...paths.value, role: path});
    final optical = path == AppleMaterialPath.opticalCompositor;
    final fields = <String, Object?>{
      'role': role,
      'path': path.name,
      'reason': reason,
      'trial': trial.isEmpty ? 'none' : trial,
      'requested_material': requestedMaterial,
      'active_backend': optical
          ? (premiumRenderNodePresent
                ? 'premium_renderer_present'
                : 'premium_widget_pending')
          : path == AppleMaterialPath.solid
          ? 'solid'
          : 'backdrop_blur',
      'premium_branch_selected': optical,
      'premium_render_node_present': premiumRenderNodePresent,
      'shader_filter_supported': shaderFilterSupported,
      'shader_assets_loaded': shaderAssetsReady,
      'shader_assets_failed': shaderAssetsFailed,
      'source': optical ? 'prism_shared_capture' : 'none',
      'rect_logical': rect == null
          ? 'unavailable'
          : '${rect.left.toStringAsFixed(1)},${rect.top.toStringAsFixed(1)},'
                '${rect.width.toStringAsFixed(1)},${rect.height.toStringAsFixed(1)}',
      'pixel_ratio': pixelRatio,
      'coordinate_space': 'flutter_view_global_logical',
      'dart_capture_count': optical ? 'managed_by_host' : 0,
      'dart_capture_generation': 'not_applicable',
      'engine_generation': optical ? 'unknown_not_exposed' : 'not_applicable',
      'child_order': optical ? 'above_backdrop' : 'normal',
      'optical_effect_verified': false,
      'acceptance': 'not_validated',
    };
    snapshots.value = Map.unmodifiable({
      ...snapshots.value,
      role: Map<String, Object?>.unmodifiable(fields),
    });
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.platform,
      event: 'apple_material_path',
      fields: fields,
    );
  }

  /// Explicitly instrumented 10-second windows begin on a real scroll start.
  /// The exported values are observations, never an automatic performance pass.
  static void beginScrollWindow(BuildContext context) {
    if (!frameTracing.value || _tracing) return;
    _tracing = true;
    final window = ++_window;
    final view = View.of(context);
    final hz = view.display.refreshRate;
    final rates = <double>{hz};
    final observedPaths = <String>{};
    final budget = hz > 0 ? 1000 / hz : null;
    final path = paths.value['navigation-dock']?.name ?? 'unknown';
    observedPaths.add(path);
    final frames = <ui.FrameTiming>[];
    void receive(List<ui.FrameTiming> values) {
      rates.add(view.display.refreshRate);
      observedPaths.add(paths.value['navigation-dock']?.name ?? 'unknown');
      if (frames.length < 4096) {
        frames.addAll(values.take(4096 - frames.length));
      }
    }

    SchedulerBinding.instance.addTimingsCallback(receive);
    RuntimeDiagnosticLog.instance.record(
      level: RuntimeDiagnosticLevel.info,
      category: RuntimeDiagnosticCategory.platform,
      event: 'apple_frame_window_start',
      fields: {'window': window, 'path': path, 'refresh_hz': hz, 'seconds': 10},
    );
    Timer(const Duration(seconds: 10), () {
      SchedulerBinding.instance.removeTimingsCallback(receive);
      _tracing = false;
      rates.add(view.display.refreshRate);
      observedPaths.add(paths.value['navigation-dock']?.name ?? 'unknown');
      final stableRate = rates.length == 1 && hz > 0;
      final builds =
          frames.map((f) => f.buildDuration.inMicroseconds / 1000).toList()
            ..sort();
      final rasters =
          frames.map((f) => f.rasterDuration.inMicroseconds / 1000).toList()
            ..sort();
      double? percentile(List<double> values, double p) => values.isEmpty
          ? null
          : values[((values.length * p).ceil() - 1).clamp(
              0,
              values.length - 1,
            )];
      RuntimeDiagnosticLog.instance.record(
        level: RuntimeDiagnosticLevel.info,
        category: RuntimeDiagnosticCategory.platform,
        event: 'apple_frame_window',
        fields: {
          'window': window,
          'path': path,
          'path_end': paths.value['navigation-dock']?.name ?? 'unknown',
          'mixed_material': observedPaths.length > 1,
          'frames': frames.length,
          'frame_limit_reached': frames.length >= 4096,
          'refresh_hz': hz,
          'refresh_hz_samples': rates.join(','),
          'refresh_rate_changed': !stableRate,
          'refresh_rate_source': 'flutter_display_callback_samples',
          'renderer': 'unknown_not_exposed',
          'physical_width': view.physicalSize.width,
          'physical_height': view.physicalSize.height,
          'pixel_ratio': view.devicePixelRatio,
          'budget_ms': stableRate ? budget : null,
          'budget_status': stableRate
              ? 'sampled_rate_requires_device_confirmation'
              : 'unstable_or_unknown_rate',
          'build_p50_ms': percentile(builds, .50),
          'build_p95_ms': percentile(builds, .95),
          'build_p99_ms': percentile(builds, .99),
          'raster_p50_ms': percentile(rasters, .50),
          'raster_p95_ms': percentile(rasters, .95),
          'raster_p99_ms': percentile(rasters, .99),
          'build_over_budget': !stableRate || budget == null
              ? null
              : builds.where((v) => v > budget).length,
          'raster_over_budget': !stableRate || budget == null
              ? null
              : rasters.where((v) => v > budget).length,
          'baseline_comparison': 'not_evaluated',
        },
      );
    });
  }
}

class AppleMaterialSurface extends StatefulWidget {
  const AppleMaterialSurface({
    super.key,
    required this.role,
    required this.child,
    required this.borderRadius,
    required this.fillColor,
    this.opticalTint,
    required this.borderColor,
    this.forceSolid = false,
    this.allowLiquid = true,
    this.elevated = false,
    this.allowLargeCorners = false,
    this.blur = 12,
    this.brightness,
  });

  final String role;
  final Widget child;
  final BorderRadius borderRadius;
  final Color fillColor;
  final Color? opticalTint;
  final Color borderColor;
  final bool forceSolid;
  final bool allowLiquid;
  final bool elevated;
  final bool allowLargeCorners;
  final double blur;
  final Brightness? brightness;

  @override
  State<AppleMaterialSurface> createState() => _AppleMaterialSurfaceState();
}

class _AppleMaterialSurfaceState extends State<AppleMaterialSurface> {
  Animation<double>? _entrance;
  Animation<double>? _cover;
  // 材质切换时保留面板内的焦点、滚动位置和导航栈。
  final _contentKey = GlobalKey();
  bool _moving = false;

  bool get _inTransition =>
      _entrance?.isAnimating == true || _cover?.isAnimating == true;

  void _routeStatus(AnimationStatus status) {
    final moving = _inTransition;
    if (mounted && _moving != moving) setState(() => _moving = moving);
  }

  void _observeRoute(ModalRoute<dynamic>? route) {
    // 弹窗展开时始终保留玻璃材质，只在页面间切换时降级。
    final page = route is PageRoute<dynamic> ? route : null;
    if (_entrance == page?.animation && _cover == page?.secondaryAnimation) {
      return;
    }
    _entrance?.removeStatusListener(_routeStatus);
    _cover?.removeStatusListener(_routeStatus);
    _entrance = page?.animation;
    _cover = page?.secondaryAnimation;
    _entrance?.addStatusListener(_routeStatus);
    _cover?.addStatusListener(_routeStatus);
    _moving = _inTransition;
  }

  AppPreferences? _preferences;
  CupertinoGlassStyle? _lastGlassStyle;
  CupertinoGlassIntensity? _lastGlassIntensity;
  Timer? _postflightTimer;
  ({
    AppleMaterialPath path,
    String reason,
    String requested,
    String role,
    double pixelRatio,
    Size screenSize,
  })?
  _diagnosticState;
  int _postflightAttempts = 0;

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      ui.ImageFilter.isShaderFilterSupported;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observeRoute(ModalRoute.of(context));
    final preferences = CoveCupertinoGeneralScope.maybeOf(context);
    if (!identical(_preferences, preferences)) {
      _preferences?.removeListener(_onPreferencesChanged);
      _preferences = preferences;
      _lastGlassStyle = preferences?.cupertinoGlassStyle;
      _lastGlassIntensity = preferences?.cupertinoGlassIntensity;
      _preferences?.addListener(_onPreferencesChanged);
    }
  }

  void _onPreferencesChanged() {
    final style = _preferences?.cupertinoGlassStyle;
    final intensity = _preferences?.cupertinoGlassIntensity;
    if (style == _lastGlassStyle && intensity == _lastGlassIntensity) return;
    _lastGlassStyle = style;
    _lastGlassIntensity = intensity;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _observeRoute(null);
    _preferences?.removeListener(_onPreferencesChanged);
    _postflightTimer?.cancel();
    super.dispose();
  }

  bool _containsPremiumNode(RenderObject root) {
    if (root.runtimeType.toString() == '_RenderLiquidGlass') return true;
    var found = false;
    root.visitChildren((child) {
      if (!found) found = _containsPremiumNode(child);
    });
    return found;
  }

  void _publishPath() {
    final diagnostic = _diagnosticState;
    if (!mounted ||
        _moving ||
        diagnostic == null ||
        diagnostic.role != widget.role) {
      return;
    }
    final path = diagnostic.path;
    final root = context.findRenderObject();
    final rect = root is RenderBox && root.attached && root.hasSize
        ? MatrixUtils.transformRect(
            root.getTransformTo(null),
            Offset.zero & root.size,
          )
        : null;
    final premiumNode =
        path == AppleMaterialPath.opticalCompositor &&
        root != null &&
        _containsPremiumNode(root);
    AppleMaterialDiagnostics.publish(
      widget.role,
      path,
      diagnostic.reason,
      rect,
      requestedMaterial: diagnostic.requested,
      pixelRatio: diagnostic.pixelRatio,
      shaderAssetsReady: prism.LiquidGlass.shaderReady,
      shaderAssetsFailed: prism.LiquidGlass.shaderFailed,
      shaderFilterSupported: _supported,
      premiumRenderNodePresent: premiumNode,
    );
    if (path == AppleMaterialPath.opticalCompositor &&
        !premiumNode &&
        _postflightAttempts < 3) {
      _postflightAttempts++;
      _postflightTimer?.cancel();
      _postflightTimer = Timer(const Duration(milliseconds: 250), _publishPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    final noGlass =
        _preferences?.cupertinoGlassStyle == CupertinoGlassStyle.none;
    final requestedLiquid =
        widget.allowLiquid &&
        _preferences?.cupertinoGlassStyle == CupertinoGlassStyle.liquid;
    final trial = widget.role == 'navigation-dock'
        ? AppleMaterialDiagnostics.trial
        : '';
    final reduceEffects =
        widget.forceSolid ||
        DeviceCapabilities.prefersReducedEffects ||
        MediaQuery.highContrastOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final optical =
        requestedLiquid &&
        _supported &&
        prism.LiquidGlassScope.of(context) &&
        !prism.LiquidGlass.shaderFailed &&
        !reduceEffects &&
        trial != 'solid' &&
        trial != 'frosted';
    final path = noGlass || reduceEffects || trial == 'solid'
        ? AppleMaterialPath.solid
        : optical
        ? AppleMaterialPath.opticalCompositor
        : trial == 'frosted' || !requestedLiquid
        ? AppleMaterialPath.frosted
        : AppleMaterialPath.frostedLiquidFallback;
    final reason = noGlass
        ? 'none_preference'
        : reduceEffects
        ? 'accessibility_or_force_solid'
        : trial == 'solid' || trial == 'frosted'
        ? 'explicit_build_trial'
        : optical
        ? 'prism_shared_capture'
        : requestedLiquid
        ? (prism.LiquidGlass.shaderFailed
              ? 'shader_load_failed'
              : 'capture_unavailable')
        : 'frosted_preference';
    // 共用角色的浮层不发布单实例快照，动画位移也不触发材质复查。
    final transient =
        _moving || (_entrance != null && !TickerMode.valuesOf(context).enabled);
    if (!transient &&
        widget.role != 'cupertino-floating' &&
        widget.role != 'cupertino-menu') {
      final requested = noGlass
          ? 'none'
          : requestedLiquid
          ? 'liquid'
          : 'frosted';
      final diagnostic = (
        path: path,
        reason: reason,
        requested: requested,
        role: widget.role,
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
        screenSize: MediaQuery.sizeOf(context),
      );
      if (_diagnosticState != diagnostic) {
        _diagnosticState = diagnostic;
        _postflightAttempts = 0;
        _postflightTimer?.cancel();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_diagnosticState == diagnostic) _publishPath();
        });
      }
    }

    final dark =
        (widget.brightness ?? Theme.of(context).brightness) == Brightness.dark;
    // 转场只替换绘制方式，保留材质偏好和无障碍设置决定的稳定路径。
    final solid = path == AppleMaterialPath.solid;
    final skipBlur = solid || transient;
    final fill = transient && !solid
        ? widget.fillColor.withValues(alpha: widget.fillColor.a.clamp(.62, .72))
        : widget.fillColor;
    final shadow = widget.elevated && !reduceEffects && !optical && !transient;
    final frosted =
        path == AppleMaterialPath.frosted ||
        path == AppleMaterialPath.frostedLiquidFallback;
    Widget surface;
    if (optical && !transient) {
      final scheme = prism.ColorScheme.of(context);
      final style = widget.role == 'cupertino-menu'
          ? prism.LiquidGlassStyle.menu(scheme)
          : prism.LiquidGlassStyle.regular(scheme);
      final tint =
          widget.opticalTint ??
          (widget.brightness != null && widget.brightness != scheme.brightness
              ? widget.fillColor.withValues(alpha: .28)
              : null);
      surface = prism.LiquidGlass(
        style: tint == null ? style : style.copyWith(tint: tint),
        borderRadius: widget.borderRadius,
        child: KeyedSubtree(key: _contentKey, child: widget.child),
      );
    } else {
      final content = DecoratedBox(
        decoration: BoxDecoration(
          color: solid ? widget.fillColor.withValues(alpha: 1) : fill,
          gradient: frosted
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: dark
                      ? const [Color(0x1FFFFFFF), Color(0x05FFFFFF)]
                      : const [Color(0x36FFFFFF), Color(0x08FFFFFF)],
                )
              : null,
        ),
        child: KeyedSubtree(key: _contentKey, child: widget.child),
      );
      surface = ClipRSuperellipse(
        borderRadius: widget.borderRadius,
        child: skipBlur
            ? content
            : BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: widget.blur,
                  sigmaY: widget.blur,
                  tileMode: TileMode.clamp,
                ),
                child: content,
              ),
      );
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(borderRadius: widget.borderRadius),
        shadows: shadow
            ? const [
                BoxShadow(
                  color: Color(0x18000000),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ]
            : const [],
      ),
      child: surface,
    );
  }
}
