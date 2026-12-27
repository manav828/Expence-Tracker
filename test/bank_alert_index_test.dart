import 'package:expense_tracker/services/bank_alert_index.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

class _Tx implements Transaction {
  final List<Map<String, Object?>> events = [];
  final List<Map<String, Object?>> ledger = [];
  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    if (sql.contains('FROM bank_alert_index')) {
      expect(arguments, ['alice', 4200]);
      return events;
    }
    expect(sql, contains('FROM expenses'));
    expect(arguments, [100000, 1900000, 'alice', 4200]);
    return ledger;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'atomic insert distinguishes references and restricts manual overrides',
    () async {
      final tx = _Tx();
      Future<bool> check(String? ref, {bool confirmed = false}) =>
          BankAlertIndex.duplicate(
            tx,
            'alice',
            4200,
            1000000,
            ref,
            const Duration(minutes: 15),
            confirmed,
          );
      expect(await check('new'), isFalse);
      tx.events.add({'ref': 'sms', 'occurred': 900000});
      tx.ledger.add({'expense_date': 900000});
      expect(await check('sms'), isTrue);
      expect(await check('sms', confirmed: true), isTrue);
      expect(await check('distinct'), isFalse);
      await expectLater(check(null), throwsA(isA<ReviewBankAlert>()));
      expect(await check(null, confirmed: true), isFalse);
      tx.events.clear();
      await expectLater(check('unknown'), throwsA(isA<ReviewBankAlert>()));
      tx.events.add({'ref': 'delayed', 'occurred': 1});
      expect(await check('delayed'), isTrue);
    },
  );
}
