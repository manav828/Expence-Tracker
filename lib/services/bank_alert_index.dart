import 'package:sqflite/sqflite.dart';

class ReviewBankAlert implements Exception {}

/// Kept only in this device's ledger. The native SMS receiver uses this
/// same table and write transaction so delivery order doesn't matter.
class BankAlertIndex {
  static Future<
    ({Set<String> all, Set<String> sms, Set<(int, int)> identified})
  >
  references(Database database, String owner) => database.transaction((
    tx,
  ) async {
    await prepare(tx, DateTime.now().millisecondsSinceEpoch);
    final rows = await tx.rawQuery(
      'SELECT paise, ref, source, occurred FROM bank_alert_index WHERE owner=? AND ref IS NOT NULL',
      [owner],
    );
    final identified = <(int, int)>{};
    final all = <String>{}, sms = <String>{};
    for (final row in rows) {
      final key = '${row['paise']}:${row['ref']}';
      all.add(key);
      identified.add((row['paise'] as int, row['occurred'] as int));
      if (row['source'] == 'sms') sms.add(key);
    }
    return (all: all, sms: sms, identified: identified);
  });

  static Future<void> prepare(Transaction tx, int now) async {
    await tx.execute(
      'CREATE TABLE IF NOT EXISTS bank_alert_index (owner TEXT NOT NULL, paise INTEGER NOT NULL, ref TEXT, occurred INTEGER NOT NULL, source TEXT NOT NULL, recorded INTEGER NOT NULL)',
    );
    await tx.delete(
      'bank_alert_index',
      where: 'recorded < ?',
      whereArgs: [now - const Duration(days: 8).inMilliseconds],
    );
  }

  static Future<bool> duplicate(
    Transaction tx,
    String owner,
    int paise,
    int at,
    String? reference,
    Duration window,
    bool confirmed,
  ) async {
    final rows = await tx.rawQuery(
      'SELECT ref, occurred FROM bank_alert_index WHERE owner=? AND paise=?',
      [owner, paise],
    );
    if (reference != null && rows.any((row) => row['ref'] == reference)) {
      return true;
    }
    if (confirmed) return false;
    final nearby = rows.where(
      (r) => ((r['occurred'] as int) - at).abs() <= window.inMilliseconds,
    );
    if (nearby.any((r) => reference == null || r['ref'] == null)) {
      throw ReviewBankAlert();
    }
    final saved = await tx.rawQuery(
      "SELECT expense_date FROM expenses WHERE expense_date BETWEEN ? AND ? AND (user_id IS NULL OR user_id=?) AND type NOT IN ('income','credit','transfer') AND ROUND(amount*100)=?",
      [at - window.inMilliseconds, at + window.inMilliseconds, owner, paise],
    );
    if (saved.any(
      (e) => !nearby.any((r) => r['occurred'] == e['expense_date']),
    )) {
      throw ReviewBankAlert();
    }
    return false;
  }
}
