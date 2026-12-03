import 'package:expense_tracker/screens/family_home.dart';
import 'package:expense_tracker/services/family_finance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _ExpiredFamily extends ChangeNotifier implements FamilyFinance {
  @override
  String get uid => 'priya';
  @override
  String? selected = 'family';
  @override
  FamilyMap get home => {'id': selected, 'joined': true, 'readOnly': true};
  @override
  List<FamilyMap> get homes => [home];
  @override
  bool get joined => true;
  @override
  bool get contributing => false;
  @override
  int get pending => 0;
  @override
  bool get conflict => false;
  @override
  Future<void> discover() async {}
  @override
  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) async {
    expect(action, 'summary');
    return {
      'members': [
        {'id': 'priya', 'name': 'Priya', 'active': true},
      ],
      'me': 'priya',
      'manager': false,
      'owner': false,
      'incomeMembers': 0,
      'seats': 1,
      'received': 1500000,
      'sent': 0,
      'spent': 380000,
      'income': 0,
      'updated': '2026-11-07T10:00:00Z',
      'categories': [
        {'label': 'Groceries', 'amount': 300000},
        {'label': 'Private spending', 'amount': 80000},
      ],
      'budgets': [],
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('family selector retains the supplied dashboard layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FamilyHome(
            personal: const Text('My ledger'),
            finance: _ExpiredFamily(),
          ),
        ),
      ),
    );
    expect(find.text('My ledger'), findsOneWidget);
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.text('My ledger'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Family'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
