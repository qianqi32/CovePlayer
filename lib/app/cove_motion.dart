import 'package:prism_ui/prism_ui.dart' as prism;

import 'dart:math' as math;

import 'package:flutter/cupertino.dart'
    show CupertinoPageTransitionsBuilder, CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;

import '../core/storage/app_preferences.dart';
import '../features/player/cove_disc_launch_transition.dart';

/// Makes the persisted motion choices available to routes, navigation, and
/// modal components without coupling those widgets to [AppPreferences].
class CoveMotionScope extends InheritedWidget {
  const CoveMotionScope({
    super.key,
    required this.preference,
    required this.pageTransition,
    required super.child,
  });

  final AppMotionPreference preference;
  final AppPageTransition pageTransition;

  static AppMotionPreference preferenceOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveMotionScope>()
          ?.preference ??
      AppMotionPreference.standard;

  static AppPageTransition pageTransitionOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<CoveMotionScope>()
          ?.pageTransition ??
      AppPageTransition.system;

  @override
  bool updateShouldNotify(CoveMotionScope oldWidget) =>
      preference != oldWidget.preference ||
      pageTransition != oldWidget.pageTransition;
}

abstract final class CoveMotion {
  static const feedbackCurve = Cubic(.23, 1, .32, 1);
  static const sheetCurve = Cubic(.32, .72, 0, 1);
  static const press = Duration(milliseconds: 90);
  static const release = Duration(milliseconds: 180);
  static const image = Duration(milliseconds: 120);
  static const content = Duration(milliseconds: 160);
  static const menuExit = Duration(milliseconds: 140);
  static const sheet = Duration(milliseconds: 280);
  static const page = Duration(milliseconds: 300);

  static bool spatial(BuildContext context) =>
      shouldAnimate(context) &&
      CoveMotionScope.preferenceOf(context) != AppMotionPreference.reduced;

  static bool shouldAnimate(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) != true;

  static Duration duration(
    BuildContext context, {
    required Duration standard,
    required Duration reduced,
  }) {
    if (!shouldAnimate(context)) return Duration.zero;
    return switch (CoveMotionScope.preferenceOf(context)) {
      AppMotionPreference.reduced => reduced,
      AppMotionPreference.system || AppMotionPreference.standard => standard,
    };
  }

  static Duration routeDuration(
    AppMotionPreference preference,
    AppPageTransition transition,
  ) {
    if (transition == AppPageTransition.none) return Duration.zero;
    return switch (preference) {
      AppMotionPreference.reduced => const Duration(milliseconds: 160),
      AppMotionPreference.system || AppMotionPreference.standard => page,
    };
  }
}

abstract final class CoveHaptics {
  static final _clock = Stopwatch()..start();
  static int _last = -100;

  static void _emit(Future<void> Function() feedback) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    final now = _clock.elapsedMilliseconds;
    if (now - _last < 60) return;
    _last = now;
    feedback();
  }

  static void selection() => _emit(HapticFeedback.selectionClick);
  static void light() => _emit(HapticFeedback.lightImpact);
  static void medium() => _emit(HapticFeedback.mediumImpact);
}

/// 仅监听指针，不抢占子按钮、长按菜单或父滚动视图的手势。
class CovePressable extends StatefulWidget {
  const CovePressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = .97,
  });
  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<CovePressable> createState() => _CovePressableState();
}

class _CovePressableState extends State<CovePressable> {
  PointerDownEvent? _down;

  void _release(PointerEvent event) {
    if (_down?.pointer == event.pointer) setState(() => _down = null);
  }

  @override
  void didUpdateWidget(CovePressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _down = null;
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _down != null;
    final animate = CoveMotion.spatial(context);
    return Listener(
      onPointerDown: (event) {
        if (widget.enabled && animate && _down == null && event.buttons == 1) {
          setState(() => _down = event);
        }
      },
      onPointerMove: (event) {
        final down = _down;
        if (down != null &&
            (event.position - down.position).distance > kTouchSlop) {
          _release(event);
        }
      },
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        scale: pressed && animate ? widget.scale : 1,
        duration: !animate
            ? Duration.zero
            : pressed
            ? CoveMotion.press
            : CoveMotion.release,
        curve: pressed ? Curves.easeOut : CoveMotion.feedbackCurve,
        child: widget.child,
      ),
    );
  }
}

/// Shared implementation for [CoveRoute] and ordinary Material routes. It
/// deliberately owns the style selection so PageRouteBuilder routes do not
/// silently ignore the user's page-transition setting.
abstract final class CoveRouteTransitions {
  static Widget build({
    PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
    required AppMotionPreference preference,
    required AppPageTransition transition,
  }) {
    final animate = CoveMotion.shouldAnimate(context);
    final cupertino =
        transition == AppPageTransition.cupertino ||
        (transition == AppPageTransition.system &&
            CoveMotionScope.pageTransitionOf(context) ==
                AppPageTransition.cupertino);
    if (cupertino && (!animate || preference == AppMotionPreference.reduced)) {
      final interactive = route?.popGestureInProgress ?? false;
      return FadeTransition(
        opacity: interactive || !animate ? kAlwaysCompleteAnimation : animation,
        child: _cupertino(
          route: route,
          context: context,
          animation: interactive ? animation : kAlwaysCompleteAnimation,
          secondaryAnimation: interactive
              ? secondaryAnimation
              : kAlwaysDismissedAnimation,
          child: child,
        ),
      );
    }
    if (!animate || transition == AppPageTransition.none) {
      return child;
    }

    // Motion reduction is intentionally orthogonal to the chosen visual
    // style. It removes spatial/scale effects while preserving a short cue.
    if (preference == AppMotionPreference.reduced) {
      return _fade(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }

    if (cupertino) {
      return _cupertino(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      );
    }
    return switch (transition) {
      AppPageTransition.system => _system(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.fade => _fade(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.fadeUpwards => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(0, .08),
        fade: true,
      ),
      AppPageTransition.slideRight => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(1, 0),
      ),
      AppPageTransition.slideLeft => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(-1, 0),
      ),
      AppPageTransition.slideUp => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(0, 1),
      ),
      AppPageTransition.slideDown => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(0, -1),
      ),
      AppPageTransition.slideRightFade => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(1, 0),
        fade: true,
      ),
      AppPageTransition.slideLeftFade => _slide(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
        begin: const Offset(-1, 0),
        fade: true,
      ),
      AppPageTransition.zoom => _zoom(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.size => _size(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.cupertino => _cupertino(
        route: route,
        context: context,
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.circularReveal => _circularReveal(
        animation: animation,
        secondaryAnimation: secondaryAnimation,
        child: child,
      ),
      AppPageTransition.none => child,
    };
  }

  /// Full-screen playback should not inherit large spatial transitions that
  /// can fight with immersive mode and Android platform views.
  static Widget quietPlayer({
    required BuildContext context,
    required Animation<double> animation,
    required Widget child,
  }) {
    if (!CoveMotion.shouldAnimate(context)) return child;
    final curve = _curve(animation);
    return FadeTransition(opacity: curve, child: child);
  }

  static Widget _system({
    required PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    if (route != null) {
      return switch (Theme.of(context).platform) {
        TargetPlatform.iOS || TargetPlatform.macOS =>
          const CupertinoPageTransitionsBuilder().buildTransitions<dynamic>(
            route,
            context,
            animation,
            secondaryAnimation,
            child,
          ),
        _ => const ZoomPageTransitionsBuilder().buildTransitions<dynamic>(
          route,
          context,
          animation,
          secondaryAnimation,
          child,
        ),
      };
    }
    return _zoom(
      route: null,
      context: context,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }

  static Widget _fade({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) => _secondaryExit(
    secondaryAnimation: secondaryAnimation,
    fade: true,
    child: FadeTransition(opacity: _curve(animation), child: child),
  );

  static Widget _slide({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
    required Offset begin,
    bool fade = false,
  }) {
    final curve = _curve(animation);
    Widget incoming = SlideTransition(
      position: Tween<Offset>(begin: begin, end: Offset.zero).animate(curve),
      child: child,
    );
    if (fade) incoming = FadeTransition(opacity: curve, child: incoming);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      exit: Offset(-begin.dx * .18, -begin.dy * .18),
      fade: fade,
      child: incoming,
    );
  }

  static Widget _zoom({
    required PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    if (route != null) {
      return const ZoomPageTransitionsBuilder().buildTransitions<dynamic>(
        route,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    final curve = _curve(animation);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      fade: true,
      child: FadeTransition(
        opacity: curve,
        child: ScaleTransition(
          scale: Tween<double>(begin: .92, end: 1).animate(curve),
          child: child,
        ),
      ),
    );
  }

  static Widget _size({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    final curve = _curve(animation);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      fade: true,
      child: FadeTransition(
        opacity: curve,
        child: SizeTransition(
          sizeFactor: curve,
          axis: Axis.vertical,
          alignment: Alignment.topCenter,
          child: child,
        ),
      ),
    );
  }

  static Widget _cupertino({
    required PageRoute<dynamic>? route,
    required BuildContext context,
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    final activeRoute = route ?? ModalRoute.of(context);
    if (activeRoute is PageRoute<dynamic>) {
      return const CupertinoPageTransitionsBuilder().buildTransitions<dynamic>(
        activeRoute,
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return _slide(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
      begin: const Offset(1, 0),
    );
  }

  static Widget _circularReveal({
    required Animation<double> animation,
    required Animation<double> secondaryAnimation,
    required Widget child,
  }) {
    final curve = _curve(animation);
    return _secondaryExit(
      secondaryAnimation: secondaryAnimation,
      fade: true,
      child: AnimatedBuilder(
        animation: curve,
        child: child,
        builder: (context, revealChild) => ClipPath(
          clipper: _CoveCircularRevealClipper(curve.value),
          child: revealChild,
        ),
      ),
    );
  }

  static Widget _secondaryExit({
    required Animation<double> secondaryAnimation,
    required Widget child,
    Offset exit = Offset.zero,
    bool fade = false,
  }) {
    final curve = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeInOutCubic,
      reverseCurve: Curves.easeInOutCubic.flipped,
    );
    Widget result = child;
    if (exit != Offset.zero) {
      result = SlideTransition(
        position: Tween<Offset>(begin: Offset.zero, end: exit).animate(curve),
        child: result,
      );
    }
    if (fade) {
      result = FadeTransition(
        opacity: Tween<double>(begin: 1, end: .88).animate(curve),
        child: result,
      );
    }
    return result;
  }

  static CurvedAnimation _curve(Animation<double> animation) => CurvedAnimation(
    parent: animation,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );
}

class _CoveCircularRevealClipper extends CustomClipper<Path> {
  const _CoveCircularRevealClipper(this.progress);

  final double progress;

  @override
  Path getClip(Size size) {
    final center = size.center(Offset.zero);
    final radius =
        math.sqrt(size.width * size.width + size.height * size.height) /
        2 *
        progress;
    return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(_CoveCircularRevealClipper oldClipper) =>
      progress != oldClipper.progress;
}

class CovePageTransitionsBuilder extends PageTransitionsBuilder {
  const CovePageTransitionsBuilder(this.preference, this.transition);

  final AppMotionPreference preference;
  final AppPageTransition transition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => CoveRouteTransitions.build(
    route: route,
    context: context,
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
    preference: preference,
    transition: transition,
  );
}

PageTransitionsTheme covePageTransitionsTheme(
  AppMotionPreference preference,
  AppPageTransition transition,
) {
  final builder = CovePageTransitionsBuilder(preference, transition);
  return PageTransitionsTheme(
    builders: {for (final platform in TargetPlatform.values) platform: builder},
  );
}

/// A player route stays visually quiet so opening a full-screen playback
/// surface never inherits the broader page transition choice.
class CovePlayerRoute<T> extends PageRouteBuilder<T> {
  static Duration _fadeDuration(AppMotionPreference preference) =>
      preference == AppMotionPreference.reduced
      ? CoveMotion.routeDuration(preference, AppPageTransition.fade)
      : const Duration(milliseconds: 260);

  CovePlayerRoute({
    required WidgetBuilder builder,
    required AppMotionPreference preference,
    bool immediate = false,
    CoveDiscLaunchConfig? discLaunch,
    super.settings,
  }) : super(
         transitionDuration: immediate
             ? Duration.zero
             : discLaunch != null && preference != AppMotionPreference.reduced
             ? const Duration(milliseconds: 840)
             : _fadeDuration(preference),
         reverseTransitionDuration:
             discLaunch != null &&
                 !immediate &&
                 preference != AppMotionPreference.reduced
             ? const Duration(milliseconds: 520)
             : const Duration(milliseconds: 220),
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
         transitionsBuilder: (context, animation, secondaryAnimation, child) {
           if (discLaunch != null &&
               !immediate &&
               preference != AppMotionPreference.reduced &&
               CoveMotion.spatial(context)) {
             return CoveDiscLaunchTransition(
               animation: animation,
               config: discLaunch,
               child: child,
             );
           }
           return CoveRouteTransitions.quietPlayer(
             context: context,
             animation: animation,
             child: child,
           );
         },
       );

  @override
  bool didPop(T? result) {
    final progress = controller;
    if (progress != null &&
        progress.value < CoveDiscLaunchTransition.blackout) {
      progress.reverseDuration = const Duration(milliseconds: 220);
    }
    return super.didPop(result);
  }
}

PageRoute<T> covePageRoute<T>({
  required AppPreferences preferences,
  required WidgetBuilder builder,
  RouteSettings? settings,
}) {
  final transition = preferences.pageTransition;
  final motion = preferences.motionPreference;
  if (preferences.visualStyle == AppVisualStyle.cupertino &&
      motion != AppMotionPreference.reduced &&
      !WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations &&
      (transition == AppPageTransition.system ||
          transition == AppPageTransition.cupertino)) {
    if (settings?.name == Navigator.defaultRouteName) {
      return prism.HomeRoute<T>(settings: settings, builder: builder);
    }
    return prism.CardPageRoute<T>(settings: settings, builder: builder);
  }
  return CoveRoute<T>(
    settings: settings,
    preference: motion,
    pageTransition: transition,
    builder: builder,
  );
}

PageRoute<T> coveCupertinoPageRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  RouteSettings? settings,
}) {
  final transition = CoveMotionScope.pageTransitionOf(context);
  if (CoveMotion.spatial(context) &&
      (transition == AppPageTransition.system ||
          transition == AppPageTransition.cupertino)) {
    return prism.CardPageRoute<T>(settings: settings, builder: builder);
  }
  return CoveRoute<T>(
    builder: builder,
    settings: settings,
    preference: CoveMotionScope.preferenceOf(context),
    pageTransition: transition == AppPageTransition.system
        ? AppPageTransition.cupertino
        : transition,
  );
}

/// 非默认转场和减少动态效果沿用用户的动效设置。
class CoveRoute<T> extends CupertinoPageRoute<T> {
  CoveRoute({
    required super.builder,
    required this.preference,
    required this.pageTransition,
    super.settings,
  });

  final AppMotionPreference preference;
  final AppPageTransition pageTransition;

  @override
  Duration get transitionDuration =>
      CoveMotion.routeDuration(preference, pageTransition);

  @override
  Color? get barrierColor => null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => CoveRouteTransitions.build(
    route: this,
    context: context,
    animation: animation,
    secondaryAnimation: secondaryAnimation,
    child: child,
    preference: preference,
    transition: pageTransition,
  );
}

class CoveCardExpandRoute<T> extends CupertinoPageRoute<T> {
  CoveCardExpandRoute({
    required this.origin,
    required super.builder,
    super.settings,
  });
  final Rect origin;
  CurvedAnimation? _progress;

  @override
  void dispose() {
    _progress?.dispose();
    super.dispose();
  }

  @override
  Duration get transitionDuration => CoveMotion.page;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final size = MediaQuery.sizeOf(context);
    final anchor = size.isEmpty
        ? Alignment.center
        : Alignment(
            (origin.center.dx * 2 / size.width - 1).clamp(-1.0, 1.0),
            (origin.center.dy * 2 / size.height - 1).clamp(-1.0, 1.0),
          );
    // 侧滑期间由框架直接跟随手指，常规进出只做等比缩放和淡入淡出。
    final interactive = popGestureInProgress;
    final progress = interactive || !CoveMotion.shouldAnimate(context)
        ? kAlwaysCompleteAnimation
        : (_progress ??= CurvedAnimation(
            parent: animation,
            curve: CoveMotion.feedbackCurve,
            reverseCurve: CoveMotion.feedbackCurve.flipped,
          ));
    return FadeTransition(
      opacity: progress,
      child: ScaleTransition(
        alignment: anchor,
        scale: CoveMotion.spatial(context)
            ? progress.drive(Tween(begin: .96, end: 1.0))
            : kAlwaysCompleteAnimation,
        child: super.buildTransitions(
          context,
          interactive ? animation : kAlwaysCompleteAnimation,
          CoveMotion.spatial(context) || interactive
              ? secondaryAnimation
              : kAlwaysDismissedAnimation,
          child,
        ),
      ),
    );
  }
}

Route<void> coveCupertinoDetailRoute({
  required AppPreferences preferences,
  required WidgetBuilder builder,
  Rect? origin,
}) =>
    preferences.cupertinoDetailTransition ==
            CupertinoDetailTransition.cardExpand &&
        origin != null
    ? CoveCardExpandRoute<void>(origin: origin, builder: builder)
    : covePageRoute<void>(preferences: preferences, builder: builder);
