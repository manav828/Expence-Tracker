import 'package:flutter/material.dart';
import '../../core/theme/app_motion.dart';

/// Labels and semantics always expose the real value, even while the visual
/// track interpolates. The animation has no effect on finance calculations.
class AnimatedProgress extends StatelessWidget {
  const AnimatedProgress({
    super.key,
    required this.value,
    this.backgroundColor,
    this.valueColor,
    this.minHeight,
  });
  final double? value;
  final Color? backgroundColor;
  final Animation<Color?>? valueColor;
  final double? minHeight;
  @override
  Widget build(BuildContext context) {
    if (value == null || AppMotion.reduced(context)) {
      return LinearProgressIndicator(
        value: value,
        backgroundColor: backgroundColor,
        valueColor: valueColor,
        minHeight: minHeight,
      );
    }
    return Semantics(
      value: '${(value! * 100).round()}%',
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value!.clamp(0, 1)),
          duration: AppMotion.page,
          curve: AppMotion.curve,
          builder:
              (_, current, __) => LinearProgressIndicator(
                value: current,
                backgroundColor: backgroundColor,
                valueColor: valueColor,
                minHeight: minHeight,
              ),
        ),
      ),
    );
  }
}
