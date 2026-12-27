import 'dart:io';

import 'package:expense_tracker/services/usage_metrics.dart';
import 'package:expense_tracker/widgets/usage_consent_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Recorder implements MetricsSink {
  final events = <UsageEvent>[];
  final choices = <bool>[];
  bool fail = false;
  @override
  Future<void> consent(bool allow) async {
    choices.add(allow);
    if (fail && allow) throw StateError('Offline');
  }

  @override
  Future<void> send(UsageEvent event) async {
    expect(choices.last, isTrue);
    events.add(event);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Recorder sink;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sink = Recorder();
    await UsageMetrics.initialize(testSink: sink);
  });

  testWidgets('Consent requires explicit confirmation and can be withdrawn', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: UsageConsentTile())),
    );
    UsageMetrics.tab(0);
    expect(sink.events, isEmpty);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep off'));
    await tester.pumpAndSettle();
    expect(sink.choices, [false]);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow analytics'));
    await tester.pumpAndSettle();
    UsageMetrics.tab(0);
    expect(sink.events, [UsageEvent.home]);
    await UsageMetrics.initialize(testSink: sink);
    await tester.pumpAndSettle();
    expect(UsageMetrics.enabled.value, isTrue);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await UsageMetrics.initialize(testSink: sink);
    UsageMetrics.record(UsageEvent.expenseCreated);
    expect(sink.events, [UsageEvent.home]);
    expect(sink.choices.last, isFalse);
    expect(UsageMetrics.enabled.value, isFalse);
  });

  test(
    'A failed activation cannot enable uploads or persist permission',
    () async {
      sink.fail = true;
      expect(await UsageMetrics.choose(true), isFalse);
      sink.fail = false;
      await UsageMetrics.initialize(testSink: sink);
      UsageMetrics.tab(0);
      expect(sink.events, isEmpty);
      expect(sink.choices.last, isFalse);
    },
  );

  test(
    'Only fixed screen labels and parameterless actions are accepted',
    () async {
      await UsageMetrics.choose(true);
      UsageMetrics.tab(40);
      UsageMetrics.report('dynamic-route?account=example');
      expect(sink.events, isEmpty);
      for (final event in UsageEvent.values) {
        expect(event.label, matches(RegExp(r'^[a-z_]{1,40}$')));
        UsageMetrics.record(event);
      }
      expect(sink.events, UsageEvent.values);
      expect(
        sink.events.map((e) => e.label).toSet().length,
        sink.events.length,
      );
    },
  );

  test('Native collection is disabled before Flutter runs', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final name in [
      'firebase_analytics_collection_enabled',
      'google_analytics_default_allow_analytics_storage',
      'google_analytics_default_allow_ad_storage',
      'google_analytics_default_allow_ad_user_data',
      'google_analytics_default_allow_ad_personalization_signals',
      'google_analytics_adid_collection_enabled',
    ]) {
      expect(
        manifest,
        contains('android:name="$name" android:value="false"'),
      );
    }
    expect(
      File('ios/Runner/Info.plist').readAsStringSync(),
      matches(
        RegExp(r'FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED</key>\s*<true/>'),
      ),
    );
  });
}
