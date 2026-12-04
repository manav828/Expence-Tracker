import 'dart:ui';
import 'app_palette.dart';
import 'package:flutter/material.dart';

/// A shared, finite motion vocabulary. Data changes immediately; motion never
/// holds up input, requests, or the next action.
abstract final class AppMotion {
  static const feedback = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 240);
  static const page = Duration(milliseconds: 300);
  static const curve = Curves.easeOutCubic;

  static bool reduced(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    return media?.disableAnimations == true ||
        media?.accessibleNavigation == true;
  }

  static Duration duration(BuildContext context, [Duration value = standard]) =>
      reduced(context) ? Duration.zero : value;
}

/// Shows only one screen at a time, preserving semantics and avoiding duplicate
/// form/provider trees during a quick sequence of tab changes.
class AppPageTransition extends StatefulWidget {
  const AppPageTransition({
    super.key,
    required this.identity,
    required this.child,
  });
  final Object identity;
  final Widget child;
  @override
  State<AppPageTransition> createState() => _AppPageTransitionState();
}

class _AppPageTransitionState extends State<AppPageTransition>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.page,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.curve,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant AppPageTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.identity != widget.identity) {
      if (AppMotion.reduced(context)) {
        _controller.value = 1;
      } else {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder:
          (_, child) => Opacity(
            opacity: .65 + .35 * _curve.value,
            child: Transform.translate(
              offset: Offset(0, 8 * (1 - _curve.value)),
              child: child,
            ),
          ),
    );
  }
}

/// Native controls keep their own focus, keyboard and tap behaviour.
class AppPress extends StatefulWidget {
  const AppPress({super.key, required this.child});
  final Widget child;
  @override
  State<AppPress> createState() => _AppPressState();
}

class _AppPressState extends State<AppPress> {
  bool _pressed = false;
  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _pressed && !AppMotion.reduced(context) ? .97 : 1,
      duration: AppMotion.duration(context, AppMotion.feedback),
      curve: AppMotion.curve,
      child: widget.child,
    ),
  );
}

/// Localised translucency for navigation. Information cards stay opaque.
class AppGlass extends StatelessWidget {
  const AppGlass({super.key, required this.child, this.radius = 28});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child:
        MediaQuery.highContrastOf(context)
            ? ColoredBox(color: AppPalette.of(context).surface, child: child)
            : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: child,
            ),
  );
}

/// A brief reveal for newly inserted content, with no delays or looping ticker.
class AppReveal extends StatelessWidget {
  const AppReveal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.standard,
      curve: AppMotion.curve,
      child: child,
      builder:
          (_, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, 10 * (1 - value)),
              child: child,
            ),
          ),
    );
  }
}
