import 'package:expense_tracker/widgets/analytics_period_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/analytics_screen.dart';
import 'package:expense_tracker/utils/analytics_comparison.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Expense entry(
  int id,
  DateTime date,
  double amount,
  String category, {
  bool income = false,
}) => Expense(
  id: id,
  amount: amount,
  category: category,
  paymentMethod: 'UPI',
  type: income ? TransactionType.income : TransactionType.expense,
  expenseDate: date.millisecondsSinceEpoch,
  createdAt: date.millisecondsSinceEpoch,
  updatedAt: date.millisecondsSinceEpoch,
);
DateTimeRange month(int year, int m) => DateTimeRange(
  start: DateTime(year, m),
  end: DateTime(year, m + 1, 0, 23, 59, 59, 999),
);
void main() {
  test(
    'Presets include the final millisecond and cross calendar boundaries',
    () {
      final jan = DateTime(2025, 1, 1, 12);
      expect(
        AnalyticsPeriod.thisWeek.range(jan),
        DateTimeRange(
          start: DateTime(2024, 12, 30),
          end: DateTime(2025, 1, 5, 23, 59, 59, 999),
        ),
      );
      expect(AnalyticsPeriod.lastWeek.range(jan).start, DateTime(2024, 12, 23));
      expect(AnalyticsPeriod.lastMonth.range(jan), month(2024, 12));
      expect(
        AnalyticsPeriod.lastMonth.range(DateTime(2024, 3)),
        month(2024, 2),
      );
      expect(AnalyticsPeriod.lastYear.range(jan).end, month(2024, 12).end);
      expect(
        AnalyticsPeriod.yesterday.range(jan).start,
        DateTime(2024, 12, 31),
      );
    },
  );

  testWidgets(
    'Only tabs stay pinned and Calendar respects a multi-month range',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final provider = ExpenseProvider(autoFetch: false)..setExpensesForTesting(
        List.generate(30, (i) => entry(i + 1, DateTime.now(), 20, 'Rent')),
      );
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AnalyticsScreen(
              initialViewMode: 'list',
              scrollHeader: SizedBox(height: 60, child: Text('App bar')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(AnalyticsPeriodBar, skipOffstage: false);
      final tabs = find.text('Transactions');
      expect(tester.getTopLeft(tabs).dy, greaterThan(60));
      for (var i = 0; i < 2; i++) {
        await tester.dragFrom(const Offset(110, 480), const Offset(0, -350));
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(bar).dy, lessThanOrEqualTo(0));
        expect(
          find.byTooltip('Search transactions').hitTestable(),
          findsNothing,
        );
        expect(tester.getTopLeft(tabs).dy, inInclusiveRange(0, 50));
      }
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      final range = DateTimeRange(
        start: DateTime(2024, 12, 30),
        end: DateTime(2025, 1, 5, 23, 59, 59, 999),
      );
      tester.widget<AnalyticsPeriodBar>(bar).onChanged(range);
      await tester.pumpAndSettle();
      expect(find.text('December 2024'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      expect(find.text('January 2025'), findsOneWidget);
      expect(tester.widget<AnalyticsPeriodBar>(bar).range, range);
    },
  );

  test(
    'Month comparison uses matching days across year boundaries and full previous months',
    () {
      final jan =
          AnalyticsComparison.forMonth(month(2026, 1), DateTime(2026, 1, 15))!;
      expect(jan.start, DateTime(2025, 12));
      expect(jan.end.day, 15);
      expect(
        jan.change(
          [
            entry(1, DateTime(2026, 1, 1), 80, 'Rent'),
            entry(2, DateTime(2026, 1, 20), 900, 'Rent'),
          ],
          [entry(3, DateTime(2025, 12, 3), 100, 'Rent')],
          income: false,
        ),
        -20,
      );
      expect(jan.change([], [], income: false), isNull);
      final march =
          AnalyticsComparison.forMonth(month(2024, 3), DateTime(2024, 3, 30))!;
      expect(march.currentEnd.day, 29);
      expect(march.end.day, 29);
      final feb =
          AnalyticsComparison.forMonth(month(2024, 2), DateTime(2024, 3, 2))!;
      expect(feb.end.day, 31);
      expect(
        AnalyticsComparison.forMonth(
          DateTimeRange(start: DateTime(2024, 2, 2), end: DateTime(2024, 2, 9)),
          DateTime(2024, 3),
        ),
        isNull,
      );
    },
  );
  testWidgets(
    'Mobile totals and both comparisons remain visible after collapse',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime.now();
      final prev = DateTime(now.year, now.month - 1, 1);
      final provider = ExpenseProvider(autoFetch: false)
        ..setExpensesForTesting([
          entry(1, now, 3800, 'Groceries'),
          entry(2, now, 2100, 'Transport'),
          entry(3, now, 1700, 'Dining'),
          entry(4, now, 28000, 'Salary', income: true),
          entry(5, now, 5600, 'Freelance', income: true),
          entry(6, prev, 10000, 'Groceries'),
          entry(7, prev, 30000, 'Salary', income: true),
        ]);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AnalyticsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PieChart), findsNWidgets(2));
      await tester.tap(find.text('Expense Breakdown'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Income Breakdown'));
      await tester.pumpAndSettle();
      expect(find.byType(PieChart), findsNothing);
      expect(find.text('₹7,600'), findsOneWidget);
      expect(find.text('₹33,600'), findsOneWidget);
      expect(find.textContaining('24% less'), findsOneWidget);
      expect(find.textContaining('12% more'), findsOneWidget);
      await tester.tap(find.text('Transactions'));
      await tester.pumpAndSettle();
      expect(find.text('All transactions · 5'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
