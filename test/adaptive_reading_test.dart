import 'package:expense_tracker/widgets/add_expense_sheet.dart';
import 'package:expense_tracker/screens/family_invitations_screen.dart';
import 'package:expense_tracker/screens/split/join_group_screen.dart';
import 'package:expense_tracker/screens/split/create_group_screen.dart';
import 'package:expense_tracker/screens/category_detail_screen.dart';
import 'package:expense_tracker/screens/membership_screen.dart';
import 'package:expense_tracker/screens/history_screen.dart';
import 'package:expense_tracker/screens/search_screen.dart';
import 'package:flutter/services.dart';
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
          value:
              expenseProvider ??
              (ExpenseProvider(autoFetch: false)..setExpensesForTesting([])),
        ),
        ChangeNotifierProvider.value(
          value:
              budgetProvider ??
              (BudgetProvider(autoFetch: false)..setBudgetsForTesting([])),
        ),
        ChangeNotifierProvider.value(
          value:
              reminderProvider ??
              (ReminderProvider(autoFetch: false)..setRemindersForTesting([])),
        ),
        ChangeNotifierProvider.value(
          value: splitProvider ?? SplitProvider(autoFetch: false),
        ),
        ChangeNotifierProvider(create: (_) => TripPhotoProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        home: child,
      ),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'storage_mode_has_chosen_v1': true,
    });
    AnnouncementService.instance.setAnnouncementsForTesting([]);
    await AuthService.instance.initUserCache();
  });

  for (final (width, height, scale) in [
    (320, 640, 2.0),
    (360, 800, 1.0),
    (384, 854, 2.0),
    (360, 740, 1.4),
    (412, 915, 2.0),
    (600, 960, 1.8),
    (384, 854, 1.8),
    (390, 844, 1.0),
    (800, 360, 1.5),
    (1024, 768, 2.0),
  ]) {
    testWidgets('screen layout at $width x $height and $scale text', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final fonts = FontLoader('Inter');
        for (final name in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
          fonts.addFont(rootBundle.load('assets/fonts/Inter-$name.ttf'));
        }
        await fonts.load();
      });
      await setViewport(tester, Size(width.toDouble(), height.toDouble()));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      if (scale > 1.5) {
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      }
      tester.view.padding = const FakeViewPadding(bottom: 42);
      tester.view.viewPadding = const FakeViewPadding(bottom: 42);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      final now = DateTime.now();
      final expenseProvider = ExpenseProvider(autoFetch: false)
        ..setExpensesForTesting(
          [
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
          ],
          categories: ['Food & Dining'],
        );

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
      final budgetProvider = BudgetProvider(autoFetch: false)
        ..setBudgetsForTesting([
          Budget(
            id: 1,
            category: 'Food & Dining',
            monthlyLimit: 1000,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ]);
      for (final screen in <Widget>[
        const MainScreen(),
        const PlanScreen(),
        const BudgetScreen(),
        const PaymentRemindersScreen(),
        const AnalyticsScreen(),
        const AnalyticsScreen(initialViewMode: "list"),
        const AnalyticsScreen(initialViewMode: "calendar"),
        const SplitScreen(),
        const LoginScreen(),
        const RegisterScreen(),
        const OnboardingScreen(),
        const SettingsScreen(),
        const SearchScreen(),
        const HistoryScreen(),
        const CategoryDetailScreen(initialCategory: 'Food & Dining'),
        const AddExpenseSheet(),
        const CreateGroupScreen(),
        const JoinGroupScreen(),
        const MembershipScreen(),
        const FamilyInvitationsScreen(),
        SplitGroupDetailScreen(
          group: SplitGroup(
            id: 'one',
            name: 'Goa Trip',
            createdBy: 'Test',
            inviteCode: '12345678',
            createdAt: now,
          ),
        ),
      ]) {
        await tester.pumpWidget(
          wrapApp(
            child: Scaffold(body: screen),
            expenseProvider: expenseProvider,
            reminderProvider: reminderProvider,
            budgetProvider: budgetProvider,
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          tester.takeException(),
          isNull,
          reason: screen.runtimeType.toString(),
        );
        if (screen is MainScreen && width < 840) {
          void checkDockClearance() {
            final page = find.byKey(const ValueKey('mobile-tab-content'));
            final add = find.byKey(const ValueKey('main-add-transaction'));
            expect(tester.getBottomLeft(page).dy, lessThanOrEqualTo(tester.getTopLeft(add).dy));
          }
          checkDockClearance();
          for (final icon in [
            Icons.account_balance_wallet_outlined,
            Icons.insert_chart_outlined_rounded,
            Icons.group_outlined,
          ]) {
            final tab = find.byIcon(icon).last;
            expect(
              tester.getBottomLeft(tab).dy,
              lessThanOrEqualTo(height - 42),
            );
            await tester.tap(tab);
            await tester.pumpAndSettle();
            checkDockClearance();
            if (icon == Icons.insert_chart_outlined_rounded) {
              await tester.tap(find.text('Transactions').last);
              await tester.pumpAndSettle();
              checkDockClearance();
            }
          }
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: screen.runtimeType.toString(),
        );
      }
    });
  }
}
