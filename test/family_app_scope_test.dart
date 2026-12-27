import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/payment_reminder.dart';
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
import 'package:expense_tracker/widgets/reminder_carousel_banner.dart';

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

class ContributingService extends SampleScopeService {
  @override
  bool get contributing => true;
}

class ResumeLedger extends ExpenseProvider {
  ResumeLedger() : super(autoFetch: false);
  int resumes = 0;
  Future<void> Function()? beforeSync;
  @override
  Future<void> syncLocalOnResume() async {
    await beforeSync?.call();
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
  test('Family entry and pull wait for pending writes before reading the ledger', () async {
    final service = ContributingService();
    final personal = ResumeLedger();
    final scope = FamilyAppScope(service: service)..personalExpenses = personal;
    addTearDown(personal.dispose);
    addTearDown(scope.dispose);
    personal.beforeSync = () async {
      await Future<void>.delayed(Duration.zero);
      service.rpcActions.add('sync');
    };
    await scope.select(true);
    expect(service.rpcActions, containsAllInOrder(['sync', 'period']));
    service.rpcActions.clear();
    await scope.expenses.refreshFromPull();
    expect(service.rpcActions, containsAllInOrder(['sync', 'period']));
    await scope.refresh();
    expect(personal.resumes, 2);
  });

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
      await tester.tap(find.text('Money out'));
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

  testWidgets(
    'Mobile top bar keeps ExpenCircle brand and section label sizes identical across Personal and Family tabs',
    (tester) async {
      // Mobile breakpoint (< 900) used by phone navigation tests so AnalyticsScreen also renders without test-font overflow.
      tester.view.physicalSize = const Size(760, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final personal = ExpenseProvider(autoFetch: false);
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
      expect(tester.takeException(), isNull);

      final brandFinder = find.text('ExpenCircle');
      expect(brandFinder, findsOneWidget);
      expect(
        find.ancestor(of: brandFinder, matching: find.byType(FittedBox)),
        findsNothing,
      );
      final baselineBrandSize = tester.getSize(brandFinder);
      expect(tester.widget<Text>(brandFinder).style?.fontSize, 18);

      for (final tab in ['Analytics', 'Split', 'Plan']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(brandFinder), baselineBrandSize);
        expect(
          tester.widgetList<Text>(find.text(tab)).any(
            (t) => t.style?.fontSize == 16,
          ),
          isTrue,
        );
      }

      // Switch to Family mode on Home and verify every tab keeps the same sizes
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Family').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(brandFinder), baselineBrandSize);

      for (final tab in ['Analytics', 'Split', 'Plan']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(brandFinder), baselineBrandSize);
        expect(
          tester.widgetList<Text>(find.text(tab)).any(
            (t) => t.style?.fontSize == 16,
          ),
          isTrue,
        );
        expect(
          tester.widgetList<Text>(find.text('Family')).any(
            (t) => t.style?.fontSize == 10.5,
          ),
          isTrue,
        );
      }

      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'FamilyReminders markAsPaid preserves immutable bill fields including null user_id for server validation',
    () async {
      final service = _BillLedgerScopeService();
      final scope = FamilyAppScope(service: service);
      await scope.select(true);

      final fixedBill = PaymentReminder(
        id: '11111111-1111-4111-8111-111111111111',
        title: 'Internet',
        amount: 500,
        category: 'Bills',
        paymentMethod: 'UPI',
        frequency: ReminderFrequency.monthly,
        dueDay: 10,
        nextDueDate: DateTime.now(),
      );
      await scope.reminders.addReminder(fixedBill);
      expect(service.storedBills[fixedBill.id]?['user_id'], isNull);

      final paidFixed = await scope.reminders.markAsPaid(fixedBill.id);
      expect(paidFixed, isNotNull);
      expect(paidFixed!.lastPaidDate, isNotNull);
      expect(
        paidFixed.nextDueDate.isAfter(fixedBill.nextDueDate),
        isTrue,
      );
      expect(service.lastPaidPayload?['paid_amount'], isNull);

      final zeroBill = PaymentReminder(
        id: '22222222-2222-4222-8222-222222222222',
        title: 'Electricity',
        amount: 0,
        category: 'Bills',
        paymentMethod: 'UPI',
        frequency: ReminderFrequency.oneTime,
        nextDueDate: DateTime.now(),
      );
      await scope.reminders.addReminder(zeroBill);
      final paidZero = await scope.reminders.markAsPaid(
        zeroBill.id,
        paidAmount: 325,
      );
      expect(paidZero?.isCompleted, isTrue);
      expect(service.lastPaidPayload?['paid_amount'], 325);
      scope.dispose();
    },
  );

  testWidgets(
    'ReminderCarouselBanner pays Family bill on Home and surfaces read-only member view message cleanly',
    (tester) async {
      final service = _BillLedgerScopeService();
      final scope = FamilyAppScope(service: service);
      await scope.select(true);

      final bill = PaymentReminder(
        id: '33333333-3333-4333-8333-333333333333',
        title: 'Gas Bill',
        amount: 850,
        category: 'Bills',
        paymentMethod: 'UPI',
        frequency: ReminderFrequency.monthly,
        dueDay: DateTime.now().day,
        nextDueDate: DateTime.now(),
      );
      await scope.reminders.addReminder(bill);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ExpenseProvider>.value(value: scope.expenses),
            ChangeNotifierProvider<ReminderProvider>.value(
              value: scope.reminders,
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: ReminderCarouselBanner()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mark Paid'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gas Bill'), findsOneWidget);
      expect(
        find.text('Could not mark this bill paid. Please try again.'),
        findsNothing,
      );

      // Re-seed bill and switch to member filter (read-only) to verify clean error message
      final memberBill = PaymentReminder(
        id: '44444444-4444-4444-8444-444444444444',
        title: 'Water',
        amount: 200,
        category: 'Bills',
        paymentMethod: 'UPI',
        frequency: ReminderFrequency.monthly,
        dueDay: DateTime.now().day,
        nextDueDate: DateTime.now(),
      );
      await scope.reminders.addReminder(memberBill);
      await scope.selectMember('priya');
      // Keep bill visible in UI scope for testing member-view error path
      scope.reminders.setRemindersForTesting([memberBill]);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mark Paid'));
      await tester.pumpAndSettle();
      expect(
        find.text('Family history is read only.'),
        findsOneWidget,
      );
      scope.dispose();
    },
  );

  testWidgets(
    'Pull-to-refresh on Home finishes cleanly in Personal and Family modes with toggle rendered',
    (tester) async {
      tester.view.physicalSize = const Size(760, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final personal = ExpenseProvider(autoFetch: false)
        ..setExpensesForTesting([
          Expense(
            id: 1,
            amount: 250,
            category: 'Food',
            paymentMethod: 'UPI',
            expenseDate: DateTime.now().millisecondsSinceEpoch,
            createdAt: DateTime.now().millisecondsSinceEpoch,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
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

      // Personal mode pull-to-refresh settles cleanly
      expect(find.text('Personal'), findsOneWidget);
      expect(find.text('Family'), findsOneWidget);
      await tester.fling(
        find.byType(RefreshIndicator).first,
        const Offset(0, 300),
        800,
      );
      await tester.pumpAndSettle();
      expect(personal.isLoading, isFalse);

      // Switch to Family mode and pull-to-refresh settles cleanly
      await tester.tap(find.text('Family').first);
      await tester.pumpAndSettle();
      await tester.fling(
        find.byType(RefreshIndicator).first,
        const Offset(0, 300),
        800,
      );
      await tester.pumpAndSettle();
      expect(scope.loading, isFalse);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
    },
  );
}

class _BillLedgerScopeService extends SampleScopeService {
  final Map<String, Map<String, dynamic>> storedBills = {};
  Map<String, dynamic>? lastPaidPayload;

  @override
  bool get contributing => true;

  @override
  FamilyMap get home => {'id': 'household', 'joined': true, 'readOnly': false};

  @override
  Future<dynamic> rpc(
    String action, {
    FamilyMap p = const {},
    String? household,
  }) {
    if (action == 'bills') {
      return Future.value(
        storedBills.values
            .map((b) => {...b, 'author': 'owner'})
            .toList(),
      );
    }
    if (action == 'bill_save') {
      final id = p['id'] as String;
      storedBills[id] = Map<String, dynamic>.from(p['bill'] as Map);
      return Future.value(storedBills[id]);
    }
    if (action == 'bill_pay') {
      final id = p['id'] as String;
      final existing = storedBills[id];
      if (existing == null ||
          existing['next_due_date'].toString() != p['occurrence'].toString()) {
        throw StateError('Bill occurrence changed');
      }
      if ((existing['updated_at'] as num?)?.toInt() !=
          (p['version'] as num?)?.toInt()) {
        throw StateError('Bill changed. Refresh before editing.');
      }
      final updated = Map<String, dynamic>.from(p['bill'] as Map);
      const mutable = {
        'last_paid_date',
        'next_due_date',
        'is_completed',
        'updated_at',
      };
      final strippedUpdated = Map<String, dynamic>.from(updated)
        ..removeWhere((k, _) => mutable.contains(k));
      final strippedStored = Map<String, dynamic>.from(existing)
        ..removeWhere((k, _) => mutable.contains(k));
      if (!mapEquals(strippedUpdated, strippedStored)) {
        throw StateError('Invalid bill payment update');
      }
      storedBills[id] = updated;
      lastPaidPayload = Map<String, dynamic>.from(p);
      return Future.value(updated);
    }
    return super.rpc(action, p: p, household: household);
  }
}
