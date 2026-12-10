import 'package:expense_tracker/widgets/membership_welcome_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final reducedMotion in [false, true]) {
    testWidgets(
      'Trial welcome fits a narrow viewport, reduced motion: $reducedMotion',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 540);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: reducedMotion,
                    textScaler: const TextScaler.linear(1.3),
                  ),
                  child: child!,
                ),
            home: Scaffold(
              body: Builder(
                builder:
                    (context) => TextButton(
                      onPressed: () async {
                        result = await showDialog<bool>(
                          context: context,
                          builder:
                              (_) => const MembershipWelcomeDialog(
                                accessThrough: 'Sat, Jan 9',
                              ),
                        );
                      },
                      child: const Text('Open welcome'),
                    ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open welcome'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          find.byType(TweenAnimationBuilder<double>),
          reducedMotion ? findsNothing : findsOneWidget,
        );
        await tester.pumpAndSettle();
        expect(find.text('Access through Sat, Jan 9'), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('Spending calendar'), findsOneWidget);
        expect(find.text('Auto-log expenses from bank SMS'), findsOneWidget);
        expect(find.text('Unlimited recurring reminders'), findsOneWidget);
        expect(find.text('2 GB per Split group you create'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final action = find.text(
          reducedMotion ? 'Go to Home' : 'Explore Personal',
        );
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(result, !reducedMotion);
      },
    );
  }
}
