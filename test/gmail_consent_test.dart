import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/widgets/gmail_consent.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';

void main() {
  for (final dark in [true, false]) {
    testWidgets('Gmail disclosure and choice in dark=$dark', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool? choice;
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : ThemeData.light(),
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () async {
                      choice = await GmailConsent.show(
                        context,
                        'review@example.com',
                      );
                    },
                    child: const Text('Open'),
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('whole mailbox'), findsOneWidget);
      expect(choice, isNull);
      final action = find.text(dark ? 'Not now' : 'Connect Gmail');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(choice, !dark);
      expect(tester.takeException(), isNull);
    });
  }
}
