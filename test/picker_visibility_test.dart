import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/widgets/category_payment_manager_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExpenseProvider provider;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    provider = ExpenseProvider(autoFetch: false);
    await provider.loadPickerSettings();
    provider.setExpensesForTesting(
      [
        for (var i = 0; i < 5; i++)
          Expense(
            amount: 1,
            category:
                i < 2
                    ? 'Taxi'
                    : i == 2
                    ? 'Food'
                    : 'Wages',
            paymentMethod: i == 2 ? 'Card' : 'UPI',
            type: i < 3 ? TransactionType.expense : TransactionType.income,
            expenseDate: i,
            updatedAt: i,
            createdAt: i,
          ),
      ],
      categories: ['Food', 'Taxi'],
      incomeCategories: ['Bonus', 'Wages'],
      paymentMethods: ['Card', 'UPI'],
    );
  });
  tearDown(() => provider.dispose());
  test(
    'Usage ranking and persisted visibility keep the ledger intact',
    () async {
      expect(provider.categories, ['Taxi', 'Food']);
      expect(provider.incomeCategories, ['Wages', 'Bonus']);
      expect(provider.paymentMethods, ['UPI', 'Card']);
      for (final entry
          in {'expense': 'Taxi', 'income': 'Wages', 'payment': 'UPI'}.entries) {
        expect(
          await provider.setOptionEnabled(entry.key, entry.value, false),
          true,
        );
        expect(provider.pickerOptions(entry.key), contains(entry.value));
      }
      expect(provider.categories, ['Food']);
      expect(provider.incomeCategories, ['Bonus']);
      expect(provider.paymentMethods, ['Card']);
      expect(await provider.setOptionEnabled('expense', 'Food', false), false);
      expect(provider.expenses.length, 5);
      final restored = ExpenseProvider(autoFetch: false);
      addTearDown(restored.dispose);
      await restored.loadPickerSettings();
      expect(restored.optionEnabled('expense', 'taxi'), false);
      await restored.setOptionEnabled('expense', 'Taxi', true);
      expect(restored.optionEnabled('expense', 'Taxi'), true);
    },
  );
  testWidgets('Settings allows hiding and restoring without drag handles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const MaterialApp(
          home: Scaffold(body: CategoryPaymentManagerSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsNothing);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(provider.categories, ['Food']);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(provider.categories, ['Taxi', 'Food']);
  });
}
