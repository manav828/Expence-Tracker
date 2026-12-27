import 'package:expense_tracker/services/app_permission_service.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/services/gmail_alerts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/widgets/gmail_consent.dart';
import 'package:expense_tracker/widgets/gmail_tile.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';

void main() {
  testWidgets('Gmail status stays below controls on narrow screens', (tester) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      for (final status in const [
        GmailCheckStatus(connecting: true),
        GmailCheckStatus(),
        GmailCheckStatus(complete: true),
      ]) {
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Scaffold(body: SizedBox(width: 260, child: Column(children: [
            const Text('Check now'),
            status,
          ]))),
        ));
        final text = find.descendant(
          of: find.byType(GmailCheckStatus), matching: find.byType(Text),
        );
        expect(tester.getTopLeft(text).dy -
            tester.getBottomLeft(find.text('Check now')).dy, greaterThanOrEqualTo(16));
        expect(tester.takeException(), isNull);
      }
    }
  });

  test(
    'only an explicit decline or a connected account stops offers',
    () async {
      SharedPreferences.setMockInitialValues({
        'gmail.offered.a': true,
        'gmail.enabled.a': false,
      });
      expect(await GmailAlerts.shouldOffer('a'), isTrue);
      await GmailAlerts.recordChoice('a', null);
      expect(await GmailAlerts.shouldOffer('a'), isTrue);
      await GmailAlerts.recordChoice('a', false);
      expect(await GmailAlerts.shouldOffer('a'), isFalse);
      expect(await GmailAlerts.shouldOffer('b'), isTrue);
      await GmailAlerts.recordChoice('a', true);
      expect(await GmailAlerts.shouldOffer('a'), isTrue);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('gmail.enabled.a', true);
      expect(await GmailAlerts.shouldOffer('a'), isFalse);
    },
  );
  test('SMS follows an explicit Gmail decline once per account', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await GmailAlerts.shouldOfferSms('a'), isFalse);
    await GmailAlerts.recordChoice('a', null);
    expect(await GmailAlerts.shouldOfferSms('a'), isFalse);
    await GmailAlerts.recordChoice('a', false);
    expect(await GmailAlerts.shouldOfferSms('a'), isTrue);
    expect(await GmailAlerts.shouldOfferSms('b'), isFalse);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gmail.enabled.a', true);
    expect(await GmailAlerts.shouldOfferSms('a'), isFalse);
    await prefs.setBool('gmail.enabled.a', false);
    await prefs.setBool('sms.offered.a', true);
    expect(await GmailAlerts.shouldOfferSms('a'), isFalse);
  });
  for (final dark in [true, false]) {
    testWidgets('SMS disclosure precedes Android permission in dark=$dark', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'gmail.declined.a': true});
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
      var requests = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'checkPermissionStatus') return 0;
        if (call.method == 'requestPermissions') {
          requests++;
          return {(call.arguments as List).single: 1};
        }
        throw UnsupportedError(call.method);
      });
      bool? granted;
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : ThemeData.light(),
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () async {
                      granted =
                          await AppPermissionService.requestSmsPermissionWithDisclosure(
                            context,
                            launchOwner: 'a',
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
      expect(
        find.textContaining('even when the app is closed'),
        findsOneWidget,
      );
      expect(find.textContaining('sync to the cloud'), findsOneWidget);
      expect(requests, 0);
      final action = find.text(dark ? 'No, thanks' : 'Enable bank SMS');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(requests, dark ? 0 : 1);
      expect(granted, !dark);
      expect(await GmailAlerts.shouldOfferSms('a'), isFalse);
      expect(tester.takeException(), isNull);
    });
  }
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
      final action = find.text(dark ? 'No, thanks' : 'Connect Gmail');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(choice, !dark);
      expect(tester.takeException(), isNull);
    });
  }
}
