import 'dart:convert';
import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/services/gmail_alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  BankDebit? parse(
    String body, {
    String auth = 'pass',
    String domain = 'hdfcbank.net',
  }) => parseBankAlert({
    'internalDate': '1780000000000',
    'id': 'abc',
    'payload': {
      'headers': [
        {'name': 'From', 'value': 'Alerts <alerts@$domain>'},
        {
          'name': 'Authentication-Results',
          'value': 'mx.google.com; dmarc=$auth header.from=$domain;',
        },
      ],
      'mimeType': 'multipart/alternative',
      'parts': [
        {
          'mimeType': 'text/html',
          'body': {'data': base64Url.encode(utf8.encode(body))},
        },
      ],
    },
  });
  const debit = 'INR 40.50 debited at Cafe. Available balance INR 5000';
  test('reads debit amount from bank alert', () {
    expect(parse(debit)?.amount, 40.5);
    expect(parse('<b>₹30</b> debited at Cafe')?.amount, 30);
  });
  test(
    'accepts authenticated Indian bank domains and nested alert senders',
    () {
      for (final domain in ['example.bank.in', 'alerts.example.bank.in']) {
        expect(parse(debit, domain: domain)?.amount, 40.5);
        expect(parse(debit, domain: domain, auth: 'fail'), isNull);
      }
      for (final domain in [
        'bank.in',
        'examplebank.in',
        'x.bank.in.fake.com',
        'a..bank.in',
      ]) {
        expect(parse(debit, domain: domain), isNull);
      }
    },
  );
  test('rejects unsupported senders and failed authentication', () {
    expect(parse(debit, auth: 'fail'), isNull);
    expect(parse(debit, domain: 'fakehdfcbank.net'), isNull);
  });
  test('rejects pending, OTP, failed and incoming', () {
    for (final text in [
      'OTP $debit',
      'Pending $debit',
      'Failed $debit',
      'INR 55 credited',
    ]) {
      expect(parse(text), isNull);
    }
  });

  test(
    'auto-logs recent Gmail debit alerts with notification and skips SMS duplicates',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final ledger =
          _RecordingExpenseProvider()..setExpensesForTesting([
            Expense(
              id: 1,
              amount: 50,
              category: 'Food & Dining',
              paymentMethod: 'UPI',
              expenseDate: DateTime.now().millisecondsSinceEpoch,
              createdAt: DateTime.now().millisecondsSinceEpoch,
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            ),
          ]);

      final now = DateTime.now();
      final alerts = <BankDebit>[
        (
          id: 'recent-1',
          date: now.subtract(const Duration(minutes: 2)),
          amount: 1.0,
          category: 'Food & Dining',
          bank: 'hdfcbank.bank.in',
          paymentMethod: 'UPI',
          payee: 'Merchant',
        ),
        (
          id: 'dup-50',
          date: now.subtract(const Duration(minutes: 1)),
          amount: 50.0,
          category: 'Food & Dining',
          bank: 'hdfcbank.bank.in',
          paymentMethod: 'UPI',
          payee: 'Cafe',
        ),
        (
          id: 'old-unseeded',
          date: now.subtract(const Duration(days: 2)),
          amount: 2775.0,
          category: 'Shopping',
          bank: 'hdfcbank.bank.in',
          paymentMethod: 'UPI',
          payee: 'Store',
        ),
      ];

      final notifications = <(String, String)>[];
      final review = await GmailAlerts.instance.processDetectedAlerts(
        owner: 'user-1',
        alerts: alerts,
        prefs: prefs,
        ledger: ledger,
        notify: (title, body) async => notifications.add((title, body)),
      );

      expect(ledger.expenses.where((e) => e.amount == 1.0).length, 1);
      expect(ledger.expenses.where((e) => e.amount == 50.0).length, 1);
      expect(ledger.expenses.where((e) => e.amount == 2775.0), isEmpty);
      expect(review.map((e) => e.id).toList(), ['old-unseeded']);
      expect(notifications.length, 1);
      final keys = prefs.getStringList('gmail.logged.user-1')!.toSet();
      expect(keys, hasLength(1));
      expect(
        GmailAlerts.matchAutoLogs(
          'user-1',
          keys,
          ledger.expenses,
        ).single.amount,
        1,
      );
      expect(GmailAlerts.matchAutoLogs('user-1', keys, []), isEmpty);
      expect(notifications.single.$1, '₹1 Spent via UPI');
      expect(
        prefs.getStringList('gmail.seen.user-1'),
        containsAll(['recent-1', 'dup-50']),
      );
    },
  );
}

class _RecordingExpenseProvider extends ExpenseProvider {
  _RecordingExpenseProvider() : super(autoFetch: false);

  @override
  Future<void> addExpense(
    Expense expense, {
    bool? familyHidden,
    String? splitPayment,
  }) async {
    setExpensesForTesting([
      expense.copyWith(
        id: expenses.length + 10,
        familyHidden: familyHidden ?? expense.familyHidden,
        splitPaymentId: splitPayment ?? expense.splitPaymentId,
      ),
      ...expenses,
    ]);
  }
}
