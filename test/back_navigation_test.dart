import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/family_app_scope.dart';
import 'package:expense_tracker/providers/reminder_provider.dart';
import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/providers/trip_photo_provider.dart';
import 'package:expense_tracker/screens/analytics_screen.dart';
import 'package:expense_tracker/screens/dashboard_screen.dart';
import 'package:expense_tracker/screens/main_screen.dart';
import 'package:expense_tracker/screens/plan_screen.dart';
import 'package:expense_tracker/screens/settings_screen.dart';
import 'package:expense_tracker/screens/split/split_screen.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:expense_tracker/services/family_finance.dart';

class _TestFamilyFinance extends ChangeNotifier implements FamilyFinance {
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
    final now = DateTime.now();
    final day = FamilyFinance.date(DateTime(now.year, now.month, 2));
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
      'spent': 300000,
      'income': 0,
      'updated': now.toUtc().toIso8601String(),
      'budgets': [],
    };
    if (action == 'summary') return summary;
    if (action == 'individual_members') {
      return [
        {'id': 'owner', 'name': 'You', 'mine': true, 'enabled': false},
        {'id': 'priya', 'name': 'Priya', 'mine': false, 'enabled': true},
      ];
    }
    if (action == 'groups' || action == 'bills') return <FamilyMap>[];
    if (action == 'period' || action == 'individual_period') {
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
        'private': [],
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
    }
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpPhoneMainScreen(
  WidgetTester tester, {
  FamilyAppScope? scope,
  ExpenseProvider? expenseProvider,
}) async {
  tester.view.physicalSize = const Size(760, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        expenseProvider != null
            ? ChangeNotifierProvider<ExpenseProvider>.value(value: expenseProvider)
            : ChangeNotifierProvider(create: (_) => ExpenseProvider(autoFetch: false)),
        ChangeNotifierProvider(create: (_) => BudgetProvider(autoFetch: false)),
        ChangeNotifierProvider(create: (_) => ReminderProvider()),
        ChangeNotifierProvider(create: (_) => SplitProvider()),
        ChangeNotifierProvider(create: (_) => TripPhotoProvider()),
      ],
      child: MaterialApp(home: MainScreen(familyScope: scope)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'storage_mode_has_chosen_v1': true,
    });
    await AuthService.instance.initUserCache();
  });

  testWidgets(
    'phone back button returns through visited tabs before exiting on Home',
    (tester) async {
      await _pumpPhoneMainScreen(tester);

      expect(find.byType(DashboardScreen), findsOneWidget);

      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      await tester.tap(find.text('Split'));
      await tester.pumpAndSettle();
      expect(find.byType(SplitScreen), findsOneWidget);

      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(SplitScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'phone back pops pushed SettingsScreen back to active tab, then returns Home',
    (tester) async {
      await _pumpPhoneMainScreen(tester);

      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      Navigator.of(tester.element(find.byType(AnalyticsScreen))).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'phone back exits individual family member view before navigating tab history',
    (tester) async {
      final scope = FamilyAppScope(service: _TestFamilyFinance());
      await _pumpPhoneMainScreen(tester, scope: scope);

      await tester.tap(find.text('Family').first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      await scope.selectMember('priya');
      await tester.pumpAndSettle();
      expect(scope.selectedMember, 'priya');
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(scope.selectedMember, isNull);
      expect(find.byType(AnalyticsScreen), findsOneWidget);

      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'phone back from Analytics Breakdown category drilldown returns to Overview before Home',
    (tester) async {
      final now = DateTime.now();
      final expenseProvider = ExpenseProvider(autoFetch: false);
      expenseProvider.setExpensesForTesting(
        [
          Expense(
            id: 1,
            amount: 350.0,
            category: 'Food & Dining',
            paymentMethod: 'UPI',
            comment: 'Filter coffee',
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ],
        categories: ['Food & Dining'],
      );
      await _pumpPhoneMainScreen(tester, expenseProvider: expenseProvider);

      // Tap "View All" on "Where you spend" card (first View All on Home).
      await tester.tap(find.text('View All').first);
      await tester.pumpAndSettle();
      expect(find.byType(AnalyticsScreen), findsOneWidget);
      expect(find.text('Expense Breakdown'), findsOneWidget);

      // Scroll category breakdown row into view and tap category to drill into Transactions.
      final catRow = find.text('Food & Dining').last;
      await tester.ensureVisible(catRow);
      await tester.tap(catRow);
      await tester.pumpAndSettle();
      expect(find.text('Matching transactions · 1'), findsOneWidget);
      expect(find.text('Expense category: Food & Dining'), findsOneWidget);

      // First back returns to Analytics Overview (Breakdown pie chart), not Home.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(AnalyticsScreen), findsOneWidget);
      expect(find.text('Expense Breakdown'), findsOneWidget);
      expect(find.text('Matching transactions · 1'), findsNothing);

      // Second back returns to Home.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
