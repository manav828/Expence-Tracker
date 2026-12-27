import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:expense_tracker/models/budget.dart';
import 'package:expense_tracker/providers/budget_provider.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/widgets/budget_alert_banner.dart';
import 'package:expense_tracker/widgets/set_budget_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('budget feedback on narrow phone at $scale', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 690);
      addTearDown(tester.view.reset);
      var views = 0;
      var dismissals = 0;
      Widget app(Widget child) => MaterialApp(
        theme: scale == 1 ? AppTheme.lightTheme : AppTheme.darkTheme,
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
        home: Scaffold(resizeToAvoidBottomInset: false, body: child),
      );
      await tester.pumpWidget(
        app(
          BudgetAlertBanner(
            category: 'Food & Dining',
            excess: 301,
            onViewBudgets: () => views++,
            onDismiss: () => dismissals++,
          ),
        ),
      );
      await tester.tap(find.text('₹301 over budget'));
      await tester.tap(find.byTooltip('Dismiss budget alert'));
      expect([views, dismissals], [1, 1]);
      await tester.pumpWidget(
        app(
          MultiProvider(
            providers: [
              ChangeNotifierProvider(
                create: (_) => BudgetProvider(autoFetch: false),
              ),
              ChangeNotifierProvider(
                create: (_) => ExpenseProvider(autoFetch: false),
              ),
            ],
            child: SetBudgetSheet(
              budgetToEdit: Budget(
                id: 1,
                category: 'Food & Dining',
                monthlyLimit: 2000,
                createdAt: 1,
                updatedAt: 1,
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2301');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final symbol = tester.getRect(find.text('₹'));
      final digits = tester.getRect(find.byType(EditableText));
      expect(digits.left - symbol.right, greaterThanOrEqualTo(8));
      expect(
        symbol.left - tester.getRect(find.byType(TextField)).left,
        greaterThanOrEqualTo(12),
      );
      await tester.ensureVisible(find.text('Save Budget'));
      await tester.pumpAndSettle();
      expect(find.text('Save Budget').hitTestable(), findsOneWidget);
    });
  }
}
