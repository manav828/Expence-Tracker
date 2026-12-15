import 'package:expense_tracker/services/play_membership.dart';
import 'package:expense_tracker/widgets/play_account_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Deletion is an explicit request that can be cancelled', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DeleteAccountTile())),
    );
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.text('Draft email'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Draft email'), findsNothing);
  });

  test(
    'Android displays Play prices and fails closed if unavailable',
    () async {
      final binding =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      binding.setMockMethodCallHandler(PlayMembership.channel, (call) async {
        expect(call.method, 'offers');
        return {'family_yearly_1': '₹748'};
      });
      addTearDown(
        () => binding.setMockMethodCallHandler(PlayMembership.channel, null),
      );
      expect((await PlayMembership.catalog())['family_yearly_1'], '₹748');
      binding.setMockMethodCallHandler(PlayMembership.channel, null);
      expect(await PlayMembership.catalog(), isEmpty);
    },
  );
}
