import 'package:expense_tracker/services/gmail_mailbox.dart';
import 'package:expense_tracker/widgets/gmail_tile.dart';
import 'package:expense_tracker/widgets/gmail_consent.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mailbox summary adapts to large fonts', (tester) async {
    final box =
        GmailMailbox('a', 'owner')
          ..record('a', sms: true)
          ..pending = 3;
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SizedBox(width: 272, child: GmailSyncSummary(box)),
            ),
          ),
        ),
      );
      for (final text in [
        'SMS matched',
        'Gmail logged',
        'To review',
        '1',
        '0',
        '3',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('choose two days before authorizing Gmail', (tester) async {
    tester.view.physicalSize = const Size(360, 803);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var days = 7;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => GmailConsent.show(
                        context,
                        'demo@gmail.com',
                        onDaysChanged: (n) => days = n,
                      ),
                  child: const Text('Start'),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('No, thanks').hitTestable(), findsOneWidget);
    expect(find.text('Connect Gmail').hitTestable(), findsOneWidget);
    expect(find.byType(Scrollbar), findsNothing);
    expect(
      tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(GmailConsent),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .maxScrollExtent,
      0,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past 7 days').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past 2 days').last);
    await tester.pumpAndSettle();
    expect(days, 2);
    expect(find.text('Connect Gmail'), findsOneWidget);
  });
}
