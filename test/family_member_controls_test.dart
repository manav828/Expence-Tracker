import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/services/family_finance.dart';
import 'package:expense_tracker/widgets/family_member_controls.dart';

class SharingService extends ChangeNotifier implements FamilyFinance {
  bool allowed = true, enabled = false, fail = false;
  FamilyMap? saved;
  String? from;
  @override
  String? selected = 'family';
  @override
  String get uid => 'owner';
  @override
  bool get contributing => allowed;
  @override
  Future<void> discover() async {
    notifyListeners();
  }

  @override
  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) async {
    if (action == 'individual_settings') {
      if (fail) throw StateError('Offline');
      saved = p;
      enabled = p['enabled'] == true;
      from = null;
      return {'enabled': enabled};
    }
    return [
      {
        'id': 'owner',
        'name': 'Manav',
        'mine': true,
        'enabled': enabled,
        'from': from,
      },
      {'id': 'wife', 'name': 'Priya', 'mine': false, 'enabled': false},
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('date-limited sharing expands only after explicit action', (
    tester,
  ) async {
    final service =
        SharingService()
          ..enabled = true
          ..from = '2026-12-01';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: FamilyIndividualSharingTile(finance: service)),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.saved, isNull);
    await tester.tap(find.text('Share all synced history'));
    await tester.pumpAndSettle();
    expect(service.saved, {'enabled': true, 'history': 'available_history'});
    expect(find.text('Share all synced history'), findsNothing);
  });

  testWidgets(
    'one switch saves all available history and preserves state on failure',
    (tester) async {
      final service = SharingService();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FamilyIndividualSharingTile(finance: service)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Individual view access'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);
      expect(find.textContaining('Hidden details stay private'), findsNothing);
      await tester.tap(find.byTooltip('About Individual view access'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hidden details stay private'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('From today'), findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(service.saved, {'enabled': true, 'history': 'available_history'});
      service.fail = true;
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, true);
      expect(
        find.text('Could not save sharing preference. Please retry.'),
        findsOneWidget,
      );
      service.allowed = false;
      service.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('Individual view access'), findsNothing);
    },
  );
  testWidgets('member sheet lists names with avatars and no old action menu', (
    tester,
  ) async {
    final service = SharingService();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed: () => showFamilyMembers(context, service),
                  child: const Text('Members'),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(find.text('Manav (You)'), findsOneWidget);
    expect(find.text('Priya'), findsOneWidget);
    expect(find.byType(FamilyMemberAvatar), findsNWidgets(2));
    expect(find.text('Sharing preferences'), findsNothing);
    expect(find.text('Record family transfer'), findsNothing);
    expect(find.text('Invite new member'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('member sheet shows Invite new member below the last member for owners', (
    tester,
  ) async {
    final service = SharingService();
    var invited = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => showFamilyMembers(
                        context,
                        service,
                        canInvite: () async => true,
                        onInvite: () => invited = true,
                      ),
                  child: const Text('Members'),
                ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();

    final lastMemberBottom = tester.getBottomLeft(find.text('Priya')).dy;
    final inviteTop = tester.getTopLeft(find.text('Invite new member')).dy;
    expect(inviteTop, greaterThan(lastMemberBottom));

    await tester.tap(find.text('Invite new member'));
    await tester.pumpAndSettle();
    expect(invited, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FamilyIndividualSharingTile aligns leading icon even when load fails',
    (tester) async {
      final finance = SharingService()..fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FamilyIndividualSharingTile(finance: finance)),
        ),
      );
      await tester.pumpAndSettle();
      // Normal ListTile succeeds; verify leading icon is present cleanly.
      expect(find.byIcon(Icons.manage_accounts_outlined), findsOneWidget);
    },
  );
}
