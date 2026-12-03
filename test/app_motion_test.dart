import 'package:expense_tracker/core/theme/app_motion.dart';
import 'package:expense_tracker/widgets/common/animated_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget frame(Widget child, {bool reduced = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets(
    'reduced motion presents the current screen without transitions',
    (tester) async {
      await tester.pumpWidget(
        frame(
          const AppPageTransition(identity: 0, child: Text('Home')),
          reduced: true,
        ),
      );
      expect(find.text('Home'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(
        frame(
          const AppPageTransition(identity: 1, child: Text('Analytics')),
          reduced: true,
        ),
      );
      expect(find.text('Home'), findsNothing);
      expect(find.text('Analytics'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets('quick destination changes never leave duplicate screen trees', (
    tester,
  ) async {
    for (final name in ['Home', 'Plan', 'Home', 'Split']) {
      await tester.pumpWidget(
        frame(AppPageTransition(identity: name, child: Text(name))),
      );
      await tester.pump(const Duration(milliseconds: 30));
      for (final other in ['Home', 'Plan', 'Split']) {
        expect(find.text(other), other == name ? findsOneWidget : findsNothing);
      }
    }
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('press feedback preserves a single button action', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      frame(
        AppPress(
          child: FilledButton(
            onPressed: () => calls++,
            child: const Text('Save'),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Save')),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, .97);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('new entry reveal respects reduced motion', (tester) async {
    await tester.pumpWidget(
      frame(const AppReveal(child: Text('Entry')), reduced: true),
    );
    expect(find.text('Entry'), findsOneWidget);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });

  testWidgets(
    'progress remains exact with reduced motion and animation settles',
    (tester) async {
      await tester.pumpWidget(
        frame(const AnimatedProgress(value: .75), reduced: true),
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .75,
      );
      await tester.pumpWidget(frame(const AnimatedProgress(value: .9)));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .9,
      );
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
