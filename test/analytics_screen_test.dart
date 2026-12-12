import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/screens/analytics_screen.dart';
import 'package:expense_tracker/screens/dashboard_screen.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/core/theme/app_palette.dart';
import 'package:intl/intl.dart';

void main() {
  testWidgets('dark Analytics date pickers use dark surfaces and custom ranges are available', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = ExpenseProvider(autoFetch: false);
    await tester.pumpWidget(ChangeNotifierProvider.value(value: provider, child: MaterialApp(
      theme: AppTheme.lightTheme, darkTheme: AppTheme.darkTheme, themeMode: ThemeMode.dark,
      home: const AnalyticsScreen(),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text(DateFormat('MMMM yyyy').format(DateTime.now())));
    await tester.pumpAndSettle();
    var pickerContext = tester.element(find.byType(DatePickerDialog));
    expect(Theme.of(pickerContext).brightness, Brightness.dark);
    expect(Theme.of(pickerContext).colorScheme.onSurface.computeLuminance(), greaterThan(.5));
    expect(AppPalette.of(pickerContext).surface.computeLuminance(), lessThan(.1));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Date'));
    await tester.pumpAndSettle();
    expect(find.text('Pick a Custom Date Range'), findsOneWidget);
    await tester.tap(find.text('Pick a Custom Date Range'));
    await tester.pumpAndSettle();
    pickerContext = tester.element(find.byType(DateRangePickerDialog));
    expect(Theme.of(pickerContext).brightness, Brightness.dark);
    expect(Theme.of(pickerContext).colorScheme.surface.computeLuminance(), lessThan(.1));
    expect(tester.takeException(), isNull);
  });
  testWidgets('Home shows only the five most recent transactions from today', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    Expense entry(String note, DateTime date, {TransactionType type = TransactionType.expense}) => Expense(
      amount: 10, category: 'Food', paymentMethod: 'Cash', comment: note,
      expenseDate: date.millisecondsSinceEpoch, createdAt: date.millisecondsSinceEpoch,
      updatedAt: date.millisecondsSinceEpoch, type: type,
    );
    final provider = ExpenseProvider(autoFetch: false)..setExpensesForTesting([
      entry('Yesterday item', midnight.subtract(const Duration(milliseconds: 1))),
      entry('Tomorrow item', midnight.add(const Duration(days: 1))),
      entry('Morning purchase', midnight),
      entry('Salary today', midnight.add(const Duration(hours: 9)), type: TransactionType.income),
      entry('Lunch today', midnight.add(const Duration(hours: 12))),
    ]);
    await tester.pumpWidget(MaterialApp(home: MultiProvider(providers: [
      ChangeNotifierProvider.value(value: provider),
      ChangeNotifierProvider(create: (_) => BudgetProvider(autoFetch: false)),
    ], child: const Scaffold(body: DashboardScreen()))));
    await tester.pumpAndSettle();
    expect(find.text("Today's transactions"), findsOneWidget);
    expect(find.text('Morning purchase'), findsOneWidget);
    expect(find.text('Salary today'), findsOneWidget);
    expect(find.text('Lunch today'), findsOneWidget);
    expect(find.text('Yesterday item'), findsNothing);
    expect(find.text('Tomorrow item'), findsNothing);
    expect(tester.getTopLeft(find.text('Lunch today')).dy, lessThan(tester.getTopLeft(find.text('Salary today')).dy));
    provider.setExpensesForTesting([entry('Yesterday item', midnight.subtract(const Duration(milliseconds: 1)))]);
    await tester.pumpAndSettle();
    expect(find.text('No transactions today.'), findsOneWidget);
  });

  testWidgets('Home spending total and category bar exclude income', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final now = DateTime.now().millisecondsSinceEpoch;
    final expense = Expense(
      id: 1,
      amount: 100,
      category: 'Travel',
      paymentMethod: 'UPI',
      expenseDate: now,
      createdAt: now,
      updatedAt: now,
    );
    final provider = ExpenseProvider(autoFetch: false)..setExpensesForTesting([
      expense,
      expense.copyWith(id: 2, amount: 900, type: TransactionType.income),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: provider),
            ChangeNotifierProvider(
              create: (_) => BudgetProvider(autoFetch: false),
            ),
          ],
          child: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹100.00'), findsNWidgets(2));
    expect(find.text('₹900.00'), findsNothing);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets(
    'AnalyticsScreen renders custom date range selector, calendar, and ledger',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final provider = ExpenseProvider(autoFetch: false);

      final now = DateTime.now();
      provider.setExpensesForTesting(
        [
          Expense(
            id: 1,
            amount: 450.0,
            category: 'Food & Dining',
            paymentMethod: 'UPI',
            comment: 'Lunch with team',
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
          Expense(
            id: 2,
            amount: 2500.0,
            category: 'Tech & Gear',
            paymentMethod: 'Card',
            comment: 'Mechanical Keyboard',
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ],
        categories: ['Food & Dining', 'Tech & Gear', 'Transport'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ExpenseProvider>.value(
            value: provider,
            child: const AnalyticsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Keep the month/date control; remove the redundant horizontal shortcuts.
      expect(find.text('This Month'), findsNothing);
      expect(find.text('Last Month'), findsNothing);
      expect(find.text('Last 30 Days'), findsNothing);
      expect(find.text('This Year'), findsNothing);
      expect(find.text('Select Date'), findsOneWidget);

      // Verify Total Expenses Card
      expect(find.text('TOTAL EXPENSES'), findsOneWidget);
      expect(find.textContaining('2,950.00'), findsWidgets);
      expect(find.textContaining('2 transactions'), findsOneWidget);

      // Verify 3-Way Mode Switcher
      expect(find.text('Ledger'), findsOneWidget);
      expect(find.text('Calendar'), findsOneWidget);
      expect(find.text('Breakdown'), findsOneWidget);

      // Verify Category filter chips are present in Ledger view
      expect(find.textContaining('Food & Dining'), findsWidgets);
      expect(find.textContaining('Tech & Gear'), findsWidgets);

      // Verify Transactions Ledger & record entries
      expect(find.text('Lunch with team'), findsOneWidget);
      expect(find.text('Mechanical Keyboard'), findsOneWidget);

      // Switch to Calendar mode
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(find.text('<₹2000'), findsOneWidget);
      expect(find.text('Rest'), findsNothing);

      // Switch to Breakdown mode
      await tester.tap(find.text('Breakdown'));
      await tester.pumpAndSettle();
      expect(find.text('Categories'), findsOneWidget);

      // Switch back to Ledger mode and verify continuous timeline custom paints
      await tester.tap(find.text('Ledger'));
      await tester.pumpAndSettle();

      // Verify CustomPaint widgets used for timeline vertical tracks are present
      final customPaints = find.byType(CustomPaint);
      expect(customPaints, findsWidgets);

      // Open Filter & Sort bottom sheet via tune icon
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Filter & Sort Ledger'), findsOneWidget);
      // User created payment methods should be present
      expect(find.text('All'), findsWidgets);
      expect(find.text('UPI'), findsOneWidget);
      expect(find.text('Card'), findsOneWidget);

      // Static/hardcoded methods should NOT exist
      expect(find.text('Credit Card'), findsNothing);
      expect(find.text('Debit Card'), findsNothing);
      expect(find.text('Net Banking'), findsNothing);
    },
  );

  testWidgets(
    'AnalyticsScreen strictly separates income from expenses in Hero card, Calendar, and Breakdown',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final provider = ExpenseProvider(autoFetch: false);
      final now = DateTime.now();

      provider.setExpensesForTesting(
        [
          Expense(
            id: 1,
            amount: 1200.0,
            category: 'Food & Dining',
            paymentMethod: 'UPI',
            comment: 'Dinner',
            type: TransactionType.expense,
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
          Expense(
            id: 2,
            amount: 800.0,
            category: 'Transport',
            paymentMethod: 'UPI',
            comment: 'Cab ride',
            type: TransactionType.expense,
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
          Expense(
            id: 3,
            amount: 45000.0,
            category: 'Food & Dining',
            paymentMethod: 'Bank',
            comment: 'Monthly Salary',
            type: TransactionType.income,
            expenseDate: now.millisecondsSinceEpoch,
            createdAt: now.millisecondsSinceEpoch,
            updatedAt: now.millisecondsSinceEpoch,
          ),
        ],
        categories: ['Food & Dining', 'Transport'],
        incomeCategories: ['Food & Dining'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<ExpenseProvider>.value(
            value: provider,
            child: const AnalyticsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Verify Total Expenses Hero Card strictly shows 2,000.00 (NOT 47,000.00!)
      expect(find.text('TOTAL EXPENSES'), findsOneWidget);
      expect(find.textContaining('2,000.00'), findsWidgets);
      expect(find.textContaining('47,000'), findsNothing);
      expect(find.textContaining('2 transactions'), findsOneWidget);

      // 2. Verify Avg/Highest/Lowest small cards are removed and Hero card never leaks income (45,000)
      expect(find.text('Avg. per day'), findsNothing);
      expect(find.text('Highest day'), findsNothing);
      expect(find.text('Lowest day'), findsNothing);
      final heroCardFinder =
          find
              .ancestor(
                of: find.text('TOTAL EXPENSES'),
                matching: find.byType(Container),
              )
              .first;
      expect(
        find.descendant(
          of: heroCardFinder,
          matching: find.textContaining('45,000'),
        ),
        findsNothing,
      );

      // 3. Switch to Breakdown tab
      await tester.tap(find.text('Breakdown'));
      await tester.pumpAndSettle();

      // Verify Expense Breakdown & Income Breakdown cards are separate
      expect(find.text('Expense Breakdown'), findsOneWidget);
      expect(find.text('Income Breakdown'), findsOneWidget);
      expect(find.textContaining('45,000'), findsWidgets);
      final charts =
          tester.widgetList<PieChart>(find.byType(PieChart)).toList();
      expect(charts.first.data.sections.map((section) => section.value), [
        1200,
        800,
      ]);

      final bars = tester.widgetList<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      ).toList();
      expect(bars.map((bar) => bar.valueColor?.value),
          charts.expand((chart) => chart.data.sections.map((s) => s.color)));
      final donut = find.byType(PieChart).first;
      await tester.ensureVisible(donut);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(donut) + const Offset(65, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('Food & Dining · ₹'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Identically named expense categories and income sources are independent.
      await tester.tap(find.text('Food & Dining').last);
      await tester.pumpAndSettle();
      expect(find.text('Monthly Salary'), findsOneWidget);
      expect(find.text('Dinner'), findsNothing);

      // 4. Switch to Calendar tab and verify day outflows
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();

      // Income should display with + and not -
      expect(find.text('+₹45000.00'), findsOneWidget);
      expect(find.text('-₹45000.00'), findsNothing);
    },
  );
}
