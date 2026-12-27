import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/models/budget.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/models/payment_reminder.dart';
import 'package:expense_tracker/models/split_models.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/providers/reminder_provider.dart';
import 'package:expense_tracker/providers/split_provider.dart';
import 'package:expense_tracker/providers/trip_photo_provider.dart';
import 'package:expense_tracker/screens/analytics_screen.dart';
import 'package:expense_tracker/screens/auth/login_screen.dart';
import 'package:expense_tracker/screens/auth/onboarding_screen.dart';
import 'package:expense_tracker/screens/auth/register_screen.dart';
import 'package:expense_tracker/screens/budget_screen.dart';
import 'package:expense_tracker/screens/main_screen.dart';
import 'package:expense_tracker/screens/payment_reminders_screen.dart';
import 'package:expense_tracker/screens/plan_screen.dart';
import 'package:expense_tracker/screens/settings_screen.dart';
import 'package:expense_tracker/screens/split/split_group_detail_screen.dart';
import 'package:expense_tracker/screens/split/split_screen.dart';
import 'package:expense_tracker/screens/split/widgets/split_bottom_nav_bar.dart';
import 'package:expense_tracker/services/announcement_service.dart';
import 'package:expense_tracker/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> setViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Widget wrapApp({
    required Widget child,
    ExpenseProvider? expenseProvider,
    BudgetProvider? budgetProvider,
    ReminderProvider? reminderProvider,
    SplitProvider? splitProvider,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: expenseProvider ?? (ExpenseProvider(autoFetch: false)..setExpensesForTesting([])),
        ),
        ChangeNotifierProvider.value(
          value: budgetProvider ?? (BudgetProvider(autoFetch: false)..setBudgetsForTesting([])),
        ),
        ChangeNotifierProvider.value(
          value: reminderProvider ?? (ReminderProvider(autoFetch: false)..setRemindersForTesting([])),
        ),
        ChangeNotifierProvider.value(value: splitProvider ?? SplitProvider()),
        ChangeNotifierProvider(create: (_) => TripPhotoProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: child,
      ),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({'storage_mode_has_chosen_v1': true});
    AnnouncementService.instance.setAnnouncementsForTesting([]);
    await AuthService.instance.initUserCache();
  });

  group('Responsive Web & Mobile Layouts', () {
    testWidgets('MainScreen renders desktop rail, top bar, and two-column home on 1440x900', (tester) async {
      await setViewport(tester, const Size(1440, 900));

      final now = DateTime.now();
      final expenseProvider = ExpenseProvider(autoFetch: false)
        ..setExpensesForTesting([
          Expense(
            id: 1,
            amount: 420,
            category: 'Food & Dining',
            paymentMethod: 'UPI',
            comment: 'Team Lunch',
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ], categories: ['Food & Dining', 'Transport']);

      await tester.pumpWidget(
        wrapApp(
          expenseProvider: expenseProvider,
          child: const MainScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Home Overview'), findsOneWidget);
      // Add action sits in the left web rail/sidebar rather than bottom dock
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('main-add-transaction'))).dx,
        lessThan(250),
      );

      // Left column ("Where you spend") vs right column ("Recent transactions") sit side-by-side
      final leftSection = tester.getTopLeft(find.text('Where you spend'));
      final rightSection = tester.getTopLeft(find.text("Today's transactions"));
      expect(rightSection.dx, greaterThan(leftSection.dx + 150));
    });

    testWidgets('MainScreen keeps phone bottom dock on 390x844', (tester) async {
      await setViewport(tester, const Size(390, 844));

      await tester.pumpWidget(
        wrapApp(child: const MainScreen()),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Home'), findsOneWidget);
      expect(find.byKey(const ValueKey('main-add-transaction')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('main-add-transaction'))).dy,
        greaterThan(700),
      );
    });

    testWidgets('AnalyticsScreen arranges Calendar and Breakdown side-by-side on 1440x900', (tester) async {
      await setViewport(tester, const Size(1440, 900));

      final now = DateTime.now();
      final expenseProvider = ExpenseProvider(autoFetch: false)
        ..setExpensesForTesting([
          Expense(
            id: 1,
            amount: 1200,
            category: 'Food & Dining',
            paymentMethod: 'UPI',
            comment: 'Dinner',
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ], categories: ['Food & Dining']);

      await tester.pumpWidget(
        wrapApp(
          expenseProvider: expenseProvider,
          child: const AnalyticsScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Mode switcher stays bounded rather than stretching across 1160px
      final switcherWidth = tester.getSize(find.text('Overview')).width;
      expect(switcherWidth, lessThan(220));

      // Calendar view puts heatmap legend and Day Total / outflows side-by-side
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final heatmapX = tester.getTopLeft(find.text('<₹2000')).dx;
      final outflowsX = tester.getTopLeft(find.textContaining('Transactions for')).dx;
      expect(outflowsX, greaterThan(heatmapX));

      // Breakdown view puts Expense Breakdown & Income Breakdown side-by-side
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final expensePos = tester.getTopLeft(find.text('Expense Breakdown'));
      final incomePos = tester.getTopLeft(find.text('Income Breakdown'));
      expect(incomePos.dx, greaterThan(expensePos.dx + 250));
      expect((incomePos.dy - expensePos.dy).abs(), lessThan(40));
    });

    testWidgets('Plan, Budget, and PaymentReminders use constrained multi-column web layouts on 1440x900', (tester) async {
      await setViewport(tester, const Size(1440, 900));

      final now = DateTime.now();
      final budgetProvider = BudgetProvider(autoFetch: false)
        ..setBudgetsForTesting([
          Budget(
            id: 1,
            category: 'Food & Dining',
            monthlyLimit: 5000,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
          Budget(
            id: 2,
            category: 'Transport',
            monthlyLimit: 3000,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ]);

      await tester.pumpWidget(
        wrapApp(
          budgetProvider: budgetProvider,
          child: const BudgetScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final foodX = tester.getTopLeft(find.text('Food & Dining').last).dx;
      final transportX = tester.getTopLeft(find.text('Transport').last).dx;
      expect(transportX, greaterThan(foodX + 200));

      // PlanScreen header switcher stays centered and bounded
      await tester.pumpWidget(
        wrapApp(
          budgetProvider: budgetProvider,
          child: const Scaffold(body: PlanScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Budgets'), findsOneWidget);
      expect(find.text('Bills & Reminders'), findsOneWidget);

      // PaymentRemindersScreen uses 2 columns on desktop
      final reminderProvider = ReminderProvider(autoFetch: false)
        ..setRemindersForTesting([
          PaymentReminder(
            id: 'r1',
            title: 'Internet Plan',
            amount: 999,
            category: 'Bills & Utilities',
            paymentMethod: 'UPI',
            frequency: ReminderFrequency.monthly,
            nextDueDate: now.add(const Duration(days: 2)),
          ),
          PaymentReminder(
            id: 'r2',
            title: 'Electricity Bill',
            amount: 1450,
            category: 'Bills & Utilities',
            paymentMethod: 'UPI',
            frequency: ReminderFrequency.monthly,
            nextDueDate: now.add(const Duration(days: 4)),
          ),
        ]);

      await tester.pumpWidget(
        wrapApp(
          reminderProvider: reminderProvider,
          child: const PaymentRemindersScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final r1X = tester.getTopLeft(find.text('Internet Plan')).dx;
      final r2X = tester.getTopLeft(find.text('Electricity Bill')).dx;
      expect(r2X, greaterThan(r1X + 200));
    });

    testWidgets('SplitScreen and SplitGroupDetailScreen adapt navigation and multi-column grids on 1440x900', (tester) async {
      await setViewport(tester, const Size(1440, 900));

      final now = DateTime.now();
      final g1 = SplitGroup(id: 'g1', name: 'Goa Trip', createdBy: 'Alex', inviteCode: 'GOA1', createdAt: now);
      final g2 = SplitGroup(id: 'g2', name: 'Flatmates', createdBy: 'Alex', inviteCode: 'FLT2', createdAt: now);
      final g3 = SplitGroup(id: 'g3', name: 'Weekend Trek', createdBy: 'Alex', inviteCode: 'TRK3', createdAt: now);

      final splitProvider = SplitProvider()
        ..setGroupDetailForTesting(
          groupId: g1.id,
          members: [SplitMember(id: 'm1', groupId: g1.id, name: 'Alex', joinedAt: now)],
          settlementGroups: const [],
          groups: [g1, g2, g3],
        );

      await tester.pumpWidget(
        wrapApp(
          splitProvider: splitProvider,
          child: const SplitScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Create Group'), findsOneWidget);
      expect(find.text('Join Group'), findsOneWidget);

      final g1Pos = tester.getTopLeft(find.text('Goa Trip'));
      final g2Pos = tester.getTopLeft(find.text('Flatmates'));
      expect(g2Pos.dx, greaterThan(g1Pos.dx + 150));

      // SplitGroupDetailScreen hides mobile SplitBottomNavBar on web rail
      await tester.pumpWidget(
        wrapApp(
          splitProvider: splitProvider,
          child: SplitGroupDetailScreen(group: g1),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SplitBottomNavBar), findsNothing);
      expect(find.byKey(const ValueKey('split-desktop-add-expense')), findsOneWidget);
      expect(find.text('Photos (0)'), findsOneWidget);
    });

    testWidgets('Auth and Settings screens render cleanly within desktop constraints on 1440x900', (tester) async {
      await setViewport(tester, const Size(1440, 900));

      await tester.pumpWidget(wrapApp(child: const LoginScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrapApp(child: const RegisterScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrapApp(child: const OnboardingScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(wrapApp(child: const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('ExpenCircle'), findsWidgets);
    });
  });
}
