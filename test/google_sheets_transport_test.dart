import 'package:expense_tracker/models/expense.dart';
import 'package:expense_tracker/services/google_sheets_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final service = GoogleSheetsService.instance;
  final expense = Expense(
    amount: 10,
    category: 'Food',
    paymentMethod: 'Cash',
    expenseDate: 1,
    createdAt: 1,
    updatedAt: 1,
  );
  test(
    'legacy insecure URLs never send single, batch, automatic or test data',
    () async {
      const bad = 'http://example.org/exec';
      SharedPreferences.setMockInitialValues({
        'google_sheets_webhook_url': bad,
        'google_sheets_auto_sync': true,
      });
      await expectLater(service.setWebhookUrl(bad), throwsFormatException);
      var calls = 0;
      await http.runWithClient(
        () async {
          expect(await service.sendExpense(expense), false);
          await service.syncExpenseIfEnabled(expense);
          expect((await service.syncAllExpenses([expense]))['success'], false);
          expect((await service.testConnection(bad))['success'], false);
        },
        () => MockClient((req) async {
          calls++;
          return http.Response('', 200);
        }),
      );
      expect(calls, 0);
    },
  );
  for (final secure in [true, false]) {
    test('Apps Script response redirect secure=$secure', () async {
      SharedPreferences.setMockInitialValues({});
      await service.setWebhookUrl('https://script.google.com/test');
      final requests = <http.Request>[];
      final success = await http.runWithClient(
        () => service.sendExpense(expense),
        () => MockClient((req) async {
          requests.add(req);
          return requests.length == 1
              ? http.Response(
                '',
                302,
                headers: {
                  'location':
                      secure
                          ? 'https://script.googleusercontent.com/result'
                          : 'http://example.org/result',
                },
              )
              : http.Response('ok', 200);
        }),
      );
      expect(success, secure);
      expect(requests.length, secure ? 2 : 1);
      expect(requests.first.followRedirects, false);
      if (secure) {
        expect(requests.last.method, 'GET');
        expect(requests.last.body, isEmpty);
      }
    });
  }
}
