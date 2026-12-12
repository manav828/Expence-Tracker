import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/reminder_provider.dart';
import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/providers/trip_photo_provider.dart';
import 'package:expense_tracker/providers/family_app_scope.dart';
import 'package:expense_tracker/services/family_finance.dart';
import 'package:expense_tracker/screens/main_screen.dart';
import 'package:expense_tracker/screens/dashboard_screen.dart';
import 'package:expense_tracker/widgets/add_expense_sheet.dart';

class SampleScopeService extends ChangeNotifier implements FamilyFinance {
  bool denyMember = false;
  final List<String> rpcActions = <String>[];
  @override
  String? selected = 'household';
  @override
  String get uid => 'owner';
  @override
  FamilyMap get home => {'id': 'household', 'joined': true, 'readOnly': true};
  @override
  List<FamilyMap> get homes => [home];
  @override
  bool get joined => true;
  @override
  bool get contributing => false;
  @override
  Future<void> discover() async {}
  @override
  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) async {
    rpcActions.add(action);
    final now = DateTime.now();
    final day = FamilyFinance.date(DateTime(now.year, now.month, 2));
    final month = FamilyFinance.date(DateTime(now.year, now.month));
    final summary = {
      'members': [
        {'id': 'priya', 'name': 'Priya', 'active': true, 'managed': false},
      ],
      'me': 'owner',
      'owner': true,
      'manager': true,
      'seats': 2,
      'incomeMembers': 0,
      'received': 0,
      'sent': 0,
      'spent': 380000,
      'income': 0,
      'updated': now.toUtc().toIso8601String(),
      'budgets': [
        {
          'scope': 'category',
          'target': 'Groceries',
          'paise': 500000,
          'used': 300000,
        },
      ],
    };
    if (action == 'summary') return summary;
    if (action == 'individual_members')
      return [
        {'id': 'owner', 'name': 'You', 'mine': true, 'enabled': false},
        {'id': 'priya', 'name': 'Priya', 'mine': false, 'enabled': true},
      ];
    if (action == 'groups' || action == 'bills') return <FamilyMap>[];
    if (action == 'individual_period' && denyMember)
      throw StateError('Member view unavailable');
    if (action == 'individual_period' && p['member'] == 'arun') {
      return {
        'summary': summary,
        'daily': [
          {
            'day': day,
            'kind': 'income',
            'category': 'Salary',
            'paise': 50000,
            'quantity': 1,
          },
        ],
        'private': [],
        'ledger': [
          {
            'id': '2b3ba930-5472-4561-823a-13f2b178ce18',
            'author': 'arun',
            'member': 'arun',
            'day': day,
            'kind': 'income',
            'category': 'Salary',
            'paise': 50000,
            'version': 1,
          },
        ],
      };
    }
    if (action == 'period' || action == 'individual_period')
      return {
        'summary': summary,
        'daily': [
          {
            'day': day,
            'kind': 'expense',
            'category': 'Groceries',
            'paise': 300000,
            'quantity': 1,
          },
        ],
        'private': [
          if (action == 'period')
            {'month': month, 'kind': 'expense', 'paise': 80000},
        ],
        'ledger': [
          {
            'id': '1b3ba930-5472-4561-823a-13f2b178ce18',
            'author': 'priya',
            'member': 'priya',
            'day': day,
            'kind': 'expense',
            'category': 'Groceries',
            'paise': 300000,
            'version': 1,
            'source_split': false,
          },
        ],
      };
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class ResumeLedger extends ExpenseProvider {
  ResumeLedger() : super(autoFetch: false);
  int resumes = 0;
  @override
  Future<void> syncLocalOnResume() async {
    resumes++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'storage_mode_has_chosen_v1': true,
    }),
  );
  test('Family resume processes personal changes before refreshing shared data', () async {
    final service = SampleScopeService();
    final personal = ResumeLedger();
    final scope = FamilyAppScope(service: service)..personalExpenses = personal;
    addTearDown(personal.dispose);
    addTearDown(scope.dispose);
    await scope.select(true);
    service.rpcActions.clear();
    await scope.expenses.syncLocalOnResume();
    expect(personal.resumes, 1);
    expect(service.rpcActions, contains('period'));
  });

  test(
    'multiple shared members combine expense and income without private totals',
    () async {
      final scope = FamilyAppScope(service: SampleScopeService());
      await scope.select(true);
      await scope.selectMembers({'priya', 'arun'});
      expect(scope.writable, isFalse);
      expect(scope.expenses.expensesThisMonth, 3000);
      expect(
        scope.expenses.analysisExpenses.where((e) => e.isIncome).single.amount,
        500,
      );
      expect(scope.expenses.expenses.map((e) => (e as FamilyEntry).memberId), [
        'arun',
        'priya',
      ]);
      scope.dispose();
    },
  );
  test(
    'individual view is read only, excludes private aggregates and clears on revoked access',
    () async {
      final service = SampleScopeService();
      final scope = FamilyAppScope(service: service);
      await scope.select(true);
      expect(scope.expenses.expensesThisMonth, 3800);
      await scope.selectMember('priya');
      expect(scope.writable, isFalse);
      expect(scope.expenses.expensesThisMonth, 3000);
      expect(
        scope.expenses.canEditExpense(scope.expenses.expenses.single),
        isFalse,
      );
      expect(() => scope.requireWrite(), throwsStateError);
      service.denyMember = true;
      await scope.refresh();
      expect(scope.expenses.expenses, isEmpty);
      expect(scope.expenses.expensesThisMonth, 0);
      expect(scope.error, isNotNull);
      await scope.selectMember(null);
      expect(scope.expenses.expensesThisMonth, 3800);
      scope.dispose();
    },
  );
  test(
    'private monthly spending is included only for complete months',
    () async {
      final scope = FamilyAppScope(service: SampleScopeService());
      await scope.select(true);
      final now = DateTime.now();
      final all = scope.expenses.analysisForRange(
        DateTime(now.year, now.month),
        DateTime(
          now.year,
          now.month + 1,
        ).subtract(const Duration(milliseconds: 1)),
      );
      expect(all.fold<double>(0, (n, e) => n + e.amount), 3800);
      final partial = scope.expenses.analysisForRange(
        DateTime(now.year, now.month, 2),
        DateTime(now.year, now.month, 3),
      );
      expect(partial.fold<double>(0, (n, e) => n + e.amount), 3000);
      expect(
        scope.expenses.getDailyTotalsForMonth(now.year, now.month)[1],
        isNull,
      );
      expect(scope.expenses.expenses.length, 1);
      final transfer = FamilyEntry(
        {
          'id': '1b3ba930-5472-4561-823a-13f2b178ce19',
          'author': 'owner',
          'member': 'owner',
          'recipient': 'priya',
          'day': FamilyFinance.date(now),
          'kind': 'transfer',
          'paise': 1500000,
          'version': 1,
        },
        {'priya': 'Priya'},
        2,
      );
      expect(transfer.isExpense, isFalse);
      expect(transfer.isIncome, isFalse);
      expect(transfer.isTransfer, isTrue);
      expect(scope.expenses.canEditExpense(transfer), isFalse);
      expect(
        scope.expenses.canEditExpense(scope.expenses.expenses.single),
        isFalse,
      );
      scope.dispose();
    },
  );
  testWidgets(
    'Home switch changes every tab and entry sheets inherit the family scope',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now().millisecondsSinceEpoch;
      final personal = ExpenseProvider(autoFetch: false)
        ..setExpensesForTesting([
          Expense(
            id: 1,
            amount: 100,
            category: 'Groceries',
            paymentMethod: 'Cash',
            expenseDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        ]);
      final scope = FamilyAppScope(service: SampleScopeService());
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ExpenseProvider>.value(value: personal),
            ChangeNotifierProvider(
              create: (_) => BudgetProvider(autoFetch: false),
            ),
            ChangeNotifierProvider(create: (_) => ReminderProvider()),
            ChangeNotifierProvider(create: (_) => SplitProvider()),
            ChangeNotifierProvider(create: (_) => TripPhotoProvider()),
          ],
          child: MaterialApp(home: MainScreen(familyScope: scope)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Family').first);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(
        tester
            .element(find.byType(DashboardScreen))
            .read<ExpenseProvider>()
            .isFamilyScope,
        isTrue,
      );
      expect(find.textContaining('3,800'), findsWidgets);
      unawaited(
        AddExpenseSheet.showForNewEntry(
          tester.element(find.byType(DashboardScreen)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .element(find.byType(AddExpenseSheet))
            .read<ExpenseProvider>()
            .isFamilyScope,
        isTrue,
      );
      Navigator.of(
        tester.element(find.byType(AddExpenseSheet)),
      ).popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Analytics').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('3,800'), findsWidgets);
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Groceries'), findsWidgets);
      await tester.tap(find.text('Analytics').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entire family').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Priya').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(scope.selectedMember, 'priya');
      expect(scope.writable, isFalse);
      expect(find.textContaining('3,000'), findsWidgets);
      await tester.tap(find.text('Plan').last);
      await tester.pumpAndSettle();
      expect(scope.selectedMember, isNull);
      expect(find.textContaining('Groceries'), findsWidgets);
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Personal').first);
      await tester.pumpAndSettle();
      expect(
        tester.element(find.byType(DashboardScreen)).read<ExpenseProvider>(),
        same(personal),
      );
      expect(personal.totalExpenses, 100);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'Expense carries single-source familyHidden & splitPaymentId across SQLite and Supabase maps',
    () {
      final exp = Expense(
        id: 7,
        userId: 'u1',
        amount: 450.5,
        category: 'Groceries',
        paymentMethod: 'UPI',
        expenseDate: 1733800000000,
        createdAt: 1733800000000,
        updatedAt: 1733800000000,
        familyHidden: true,
        splitPaymentId: 'split-9',
      );
      final cloudMap = exp.toMap();
      expect(cloudMap['family_hidden'], isTrue);
      expect(cloudMap['split_payment_id'], 'split-9');

      final sqliteMap = exp.toMap(forSqlite: true);
      expect(sqliteMap['family_hidden'], 1);
      expect(sqliteMap['split_payment_id'], 'split-9');

      expect(Expense.fromMap(cloudMap).familyHidden, isTrue);
      expect(Expense.fromMap(sqliteMap).familyHidden, isTrue);
      expect(Expense.fromMap(sqliteMap).splitPaymentId, 'split-9');
    },
  );

  test(
    'FamilyExpenses reads normalized sourceKind without issuing duplicate save RPCs',
    () async {
      final service = SampleScopeService();
      final personal = ExpenseProvider(autoFetch: false);
      final scope = FamilyAppScope(service: service)
        ..personalExpenses = personal;
      await scope.select(true);

      final entry = FamilyEntry(
        {
          'id': '1b3ba930-5472-4561-823a-13f2b178ce20',
          'author': 'owner',
          'member': 'owner',
          'day': FamilyFinance.date(DateTime.now()),
          'kind': 'expense',
          'paise': 25000,
          'category': 'Food',
          'version': 1,
          'source_split': false,
          'source_kind': 'personal',
          'personal_created_at': 1733800000123,
        },
        {'owner': 'You'},
        10,
      );
      expect(entry.sourceKind, 'personal');
      expect(entry.personalCreatedAt, 1733800000123);
      expect(entry.createdAt, 1733800000123);
      expect(service.rpcActions.contains('save'), isFalse);
      scope.dispose();
    },
  );
}
