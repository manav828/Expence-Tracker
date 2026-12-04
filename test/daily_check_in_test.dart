import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/services/daily_check_in_service.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late DailyCheckInService service;
  late List<MethodCall> calls;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    SharedPreferences.setMockInitialValues({});
    service = DailyCheckInService();
    calls = [];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      DailyCheckInService.channel,
      (call) async {
        calls.add(call);
        return call.method == 'consumeLaunch' ? true : null;
      },
    );
  });
  tearDown(() async {
    DailyCheckInService.channel.setMethodCallHandler(null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      DailyCheckInService.channel,
      null,
    );
    service.openEntry.dispose();
    service.dispose();
    debugDefaultTargetPlatformOverride = null;
  });

  test('initial signed-out launch cancels any stale native schedule', () async {
    await service.activateAccount(null);
    expect(calls.single.arguments['enabled'], isFalse);
    expect(service.enabled, isFalse);
    expect(service.minutes, 1170);
  });
  test('opt-in persists locally and restores for the same account', () async {
    await service.activateAccount('user-a');
    await service.update(enabled: true, minutes: 1185);
    expect(calls.last.arguments, {'enabled': true, 'hour': 19, 'minute': 45});
    final prefs = await SharedPreferences.getInstance();
    expect(
      jsonDecode(
        prefs.getString('${DailyCheckInService.preferencePrefix}user-a')!,
      ),
      {'enabled': true, 'minutes': 1185},
    );
    await service.activateAccount(null);
    expect(calls.last.arguments['enabled'], isFalse);
    await service.activateAccount('user-a');
    expect(service.enabled, isTrue);
    expect(service.minutes, 1185);
  });
  test(
    'new accounts do not inherit another user’s notification choice',
    () async {
      await service.activateAccount('user-a');
      await service.update(enabled: true, minutes: 1170);
      await service.activateAccount('user-b');
      expect(service.enabled, isFalse);
      expect(calls.last.arguments['enabled'], isFalse);
    },
  );
  test(
    'a rejected native schedule does not enable or save the preference',
    () async {
      await service.activateAccount('user-a');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DailyCheckInService.channel,
        (_) async => throw PlatformException(code: 'schedule_failed'),
      );
      await expectLater(
        service.update(enabled: true, minutes: 1170),
        throwsA(isA<PlatformException>()),
      );
      expect(service.enabled, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.containsKey('${DailyCheckInService.preferencePrefix}user-a'),
        isFalse,
      );
    },
  );
  test(
    'invalid times are rejected before reaching native scheduling',
    () async {
      await service.activateAccount('guest');
      calls.clear();
      await expectLater(
        service.update(enabled: true, minutes: 1440),
        throwsArgumentError,
      );
      expect(calls, isEmpty);
    },
  );
  test(
    'a notification launch queues the entry screen until app navigation is ready',
    () async {
      await service.initialize();
      expect(service.openEntry.value, isTrue);
      await service.activateAccount('user-a');
      expect(service.openEntry.value, isTrue);
      await service.activateAccount(null);
      expect(service.openEntry.value, isFalse);
    },
  );
}
