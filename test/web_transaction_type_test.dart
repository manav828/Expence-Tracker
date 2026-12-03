@TestOn('browser')
library;

import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/services/database_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'web renames preserve transaction type and keep categories separate',
    () async {
      SharedPreferences.setMockInitialValues({});
      final database = DatabaseService.instance;
      for (final type in TransactionType.values) {
        await database.insertExpense(
          Expense(
            amount: type == TransactionType.income ? 900 : 100,
            paymentMethod: 'Cash',
            category: 'Travel',
            receiptUrl: 'https://example.test/receipt.png',
            expenseDate: type.index + 1,
            createdAt: type.index + 1,
            updatedAt: type.index + 1,
            type: type,
          ),
        );
      }

      await database.updatePaymentMethod('Cash', 'Wallet');
      await database.updateCategory('Travel', 'Transport');

      final entries = await database.getLocalExpenses();
      final income = entries.singleWhere((entry) => entry.isIncome);
      final spend = entries.singleWhere((entry) => entry.isExpense);
      expect(income.amount, 900);
      expect(income.category, 'Travel');
      expect(spend.amount, 100);
      expect(spend.category, 'Transport');
      for (final entry in entries) {
        expect(entry.paymentMethod, 'Wallet');
        expect(entry.receiptUrl, 'https://example.test/receipt.png');
      }
    },
  );
}
