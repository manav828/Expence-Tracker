import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/services/daily_check_in_service.dart';
import 'package:expense_tracker/widgets/daily_check_in_tile.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'check-in stays off after denial and schedules only after consent',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      SharedPreferences.setMockInitialValues({});
      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      final calls = <MethodCall>[];
      var grant = false;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DailyCheckInService.channel,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        permissions,
        (_) async => {Permission.notification.value: grant ? 1 : 0},
      );
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          DailyCheckInService.channel,
          null,
        );
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          permissions,
          null,
        );
      });
      await tester.runAsync(
        () => DailyCheckInService.instance.activateAccount('settings-user'),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(body: DailyCheckInTile()),
        ),
      );
      await tester.tap(find.text('Evening check-in'));
      await tester.pumpAndSettle();
      expect(find.text('A little time for your money'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byType(Switch));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(DailyCheckInService.instance.enabled, isFalse);
      expect(calls.where((c) => c.arguments['enabled'] == true), isEmpty);
      grant = true;
      await tester.runAsync(() async {
        await tester.tap(find.byType(Switch));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(DailyCheckInService.instance.enabled, isTrue);
      expect(calls.last.arguments, {'enabled': true, 'hour': 19, 'minute': 30});
      await tester.runAsync(() async {
        await tester.tap(find.byType(Switch));
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(calls.last.arguments['enabled'], isFalse);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
