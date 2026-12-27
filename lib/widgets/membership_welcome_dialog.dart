import 'dart:math' as math;

import 'package:flutter/material.dart';

class MembershipWelcomeDialog extends StatelessWidget {
  const MembershipWelcomeDialog({super.key, this.accessThrough});

  final String? accessThrough;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showMotion = !MediaQuery.disableAnimationsOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _CelebrationArt(showMotion: showMotion),
              const SizedBox(height: 18),
              Text(
                'Your free month is active',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Try Personal for one month. No card, no auto-renewal.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (accessThrough case final date?) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Access through $date',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Included in your free month',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const _TrialBenefit(
                icon: Icons.calendar_month_outlined,
                title: 'Spending calendar',
                description: 'See what you spent each day.',
              ),
              const _TrialBenefit(
                icon: Icons.sms_outlined,
                title: 'Auto-log expenses from bank SMS',
                description: 'Skip typing amounts. On Android, turn on SMS access to log supported bank alerts automatically.',
              ),
              const _TrialBenefit(
                icon: Icons.notifications_active_outlined,
                title: 'Unlimited recurring reminders',
                description: 'Keep bills and due dates in one place.',
              ),
              const _TrialBenefit(
                icon: Icons.photo_library_outlined,
                title: '2 GB per Split group you create',
                description: 'Share trip and group photos together.',
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Explore Personal'),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Go to Home'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrialBenefit extends StatelessWidget {
  const _TrialBenefit({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                icon,
                size: 18,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                Text(description, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CelebrationArt extends StatelessWidget {
  const _CelebrationArt({required this.showMotion});
  final bool showMotion;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final art = Image.asset(
      'assets/illustrations/membership-welcome.webp',
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: .85,
            colors: [colors.primaryContainer, colors.surface],
          ),
        ),
        child: SizedBox(
          width: double.infinity,
          height: 174,
          child:
              !showMotion
                  ? art
                  : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 1450),
                    child: art,
                    builder: (_, progress, child) {
                      final entrance = Curves.easeOutBack.transform(
                        (progress * 2.1).clamp(0.0, 1.0),
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform.translate(
                            offset: Offset(0, 12 * (1 - entrance)),
                            child: Transform.scale(
                              scale: .78 + .22 * entrance,
                              child: child,
                            ),
                          ),
                          IgnorePointer(
                            child: CustomPaint(painter: _Confetti(progress)),
                          ),
                        ],
                      );
                    },
                  ),
        ),
      ),
    );
  }
}

class _Confetti extends CustomPainter {
  const _Confetti(this.progress);
  final double progress;
  static const colors = [
    Color(0xFF91A85D),
    Color(0xFFC6D99B),
    Color(0xfff2b955),
    Color(0xfffaf2c6),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0 || progress == 1) return;
    final spread = Curves.easeOutCubic.transform(progress);
    final fade = 1 - const Interval(.58, 1).transform(progress);
    final paint = Paint();
    for (var i = 0; i < 32; i++) {
      final angle = (i * 2.399963) % (2 * math.pi);
      final distance = (.4 + (i % 5) * .12) * spread;
      final point = Offset(
        size.width * (.5 + math.cos(angle) * distance * .47),
        size.height *
            (.57 +
                math.sin(angle) * distance * .52 +
                .14 * progress * progress),
      );
      paint.color = colors[i % colors.length].withValues(alpha: fade);
      canvas.save();
      canvas.translate(point.dx, point.dy);
      canvas.rotate(angle + progress * (i.isEven ? 2 : -2));
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 2.2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-2, -4, 4, 8),
            const Radius.circular(1),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti oldDelegate) => oldDelegate.progress != progress;
}
