import 'package:expense_tracker/services/gmail_mailbox.dart';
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
    String? plain,
    String subject = '',
    String domain = 'hdfcbank.net',
  }) => parseBankAlert({
    'internalDate': '1780000000000',
    'id': 'abc',
    'payload': {
      'headers': [
        {'name': 'Subject', 'value': subject},
        {'name': 'From', 'value': 'Alerts <alerts@$domain>'},
        {
          'name': 'Authentication-Results',
          'value': 'mx.google.com; dmarc=$auth header.from=$domain;',
        },
      ],
      'mimeType': 'multipart/alternative',
      'parts': [
        if (plain != null)
          {
            'mimeType': 'text/plain',
            'body': {'data': base64Url.encode(utf8.encode(plain))},
          },
        {
          'mimeType': 'text/html',
          'body': {'data': base64Url.encode(utf8.encode(body))},
        },
      ],
    },
  });
  test('HDFC VPA recipients and references in separate messages', () {
    for (final (amount, name, ref) in [
      (75, 'Mr TEST PERSON', '100000000001'),
      (325, 'EXAMPLE GIFT STATIONERY AND PRINT SHOP', '100000000002'),
    ]) {
      final mail = parse(
        'Dear Customer,<br>Greetings from HDFC Bank! '
        'Rs.$amount.00 is debited from your account ending 0001 towards '
        'VPA *********demo@pty ($name) on 12-01-26. '
        'UPI transaction reference no.: $ref.',
      );
      expect(mail?.amount, amount);
      expect(mail?.payee, name);
      expect(mail?.referenceDigest, isNotNull);
      expect(mail?.paymentMethod, 'UPI');
    }
  });

  test('HTML fallback, split amount, currency entities and ATM withdrawal', () {
    const alert =
        '<style>.paid {color:red}</style>'
        '<b>&#x20B9;</b>1,250.50 was debited at Cafe';
    expect(parse(alert, plain: 'View in HTML')?.amount, 1250.50);
    // Cash transfers are not evidence of spending.
    expect(parse('Rs 500 withdrawn at ATM'), isNull);
    expect(parse('INR 100 may be charged'), isNull);
    expect(parse('Charged 123456. Balance INR 100'), isNull);
    expect(parse('INR 180 charged to your credit card')?.amount, 180);
    expect(parse('INR 40 spent at Cafe', plain: 'OTP 123456'), isNull);
    expect(parse(alert, subject: 'Transaction declined'), isNull);
    expect(parse('INR 50 credited. Amount paid by customer'), isNull);
    expect(parse('INR 500 was not debited'), isNull);
    expect(parse('INR 50 paid. INR 20 paid.'), isNull);
    expect(parse('INR 50 paid', plain: 'INR 60 paid'), isNull);
  });

  test('bank domains require authentication and exact suffixes', () {
    for (final domain in ['indusind.com', 'yesbank.in']) {
      expect(parse('Rs 250 spent at Cafe', domain: domain)?.amount, 250);
      expect(parse('Rs 250 spent at Cafe', domain: 'fake$domain'), isNull);
      expect(
        parse('Rs 250 spent at Cafe', domain: domain, auth: 'fail'),
        isNull,
      );
    }
  });

  test('SBI Card purchase with a safety footer is not an OTP', () {
    const alert =
        'Dear Cardholder,<br>This is to inform you that, '
        'Rs.815.45 spent on your SBI Credit Card ending 0002 at testshop on 13/01/26. '
        'Trxn. not done by you? Report at https://sbicard.com/Dispute . '
        'If you have not authorized this transaction please contact the SBI Card '
        'helpline at 39 02 02 02 (prefix local STD code) or 1860 180 1290. '
        'Safe Banking Tip: Never share your Card Number, CVV, PIN, OTP, Internet '
        'Banking User ID, Password or URN with anyone, even if the caller claims '
        'to be a bank employee. Sharing these details can lead to unauthorized '
        'access to your account.';
    for (final domain in ['sbicard.com', 'alerts.sbicard.com', 'sbi.co.in']) {
      final debit = parse(alert, domain: domain);
      expect(debit?.amount, 815.45);
      expect(debit?.payee, 'testshop');
      expect(parse(alert, domain: domain, auth: 'fail'), isNull);
      expect(parse('OTP 123456. $alert', domain: domain), isNull);
      expect(parse('$alert Transaction declined', domain: domain), isNull);
    }
    expect(parse(alert, domain: 'fakesbicard.com'), isNull);
  });

  const debit = 'INR 40.50 debited at Cafe. Available balance INR 5000';
  test(
    'a delayed Gmail alert matches the SMS reference for this account',
    () async {
      final mail = parse('$debit UTR 123456789012')!;
      expect(mail.referenceDigest, isNotNull);
      SharedPreferences.setMockInitialValues({
        'sms.reference.user-1.${mail.referenceDigest}':
            DateTime.now()
                .subtract(const Duration(hours: 3))
                .millisecondsSinceEpoch,
      });
      final prefs = await SharedPreferences.getInstance();
      final review = await GmailAlerts.instance.processDetectedAlerts(
        owner: 'user-1',
        alerts: [mail],
        stored: const [],
        prefs: prefs,
        ledger: _RecordingExpenseProvider(),
      );
      expect(review, isEmpty);
      expect(prefs.getStringList('gmail.seen.user-1'), contains(mail.id));
      expect(prefs.containsKey('gmail.logged.user-1'), isFalse);
    },
  );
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
    'Discard suppresses one matching email, even before initial review',
    () async {
      final now = DateTime.now();
      final then = now.subtract(const Duration(days: 1));
      SharedPreferences.setMockInitialValues({
        'sms.discard.user-1.1': '5000:${then.millisecondsSinceEpoch}:match',
        'sms.discard.user-1.2': '100:${now.millisecondsSinceEpoch}:',
        'sms.discard.user-2.3': '200:${now.millisecondsSinceEpoch}:',
      });
      final prefs = await SharedPreferences.getInstance();
      final ledger = _RecordingExpenseProvider();
      BankDebit alert(
        String id,
        double amount,
        DateTime time, [
        String? digest,
      ]) => (
        id: id,
        amount: amount,
        date: time,
        bank: 'bank.in',
        paymentMethod: 'UPI',
        category: 'Other',
        payee: '',
        referenceDigest: digest,
      );
      final alerts = [
        alert('other-ref', 50, then, 'different'),
        alert('transfer', 50, then.add(const Duration(hours: 1)), 'match'),
        alert('late', 1, now.subtract(const Duration(minutes: 20))),
        alert('same', 1, now),
        alert('different-user', 2, now),
      ];
      final review = await GmailAlerts.instance.processDetectedAlerts(
        owner: 'user-1',
        alerts: alerts,
        stored: const [],
        prefs: prefs,
        ledger: ledger,
        notify: (_, __) async {},
      );
      expect(review, isEmpty);
      expect(ledger.expenses.where((e) => e.amount == 50), hasLength(1));
      expect(review.map((e) => e.id), isNot(contains('transfer')));
      expect(ledger.expenses.where((e) => e.amount == 2), hasLength(1));
      expect(
        ledger.expenses.where(
          (e) =>
              e.dateTime.millisecondsSinceEpoch == now.millisecondsSinceEpoch &&
              e.amount == 1,
        ),
        isEmpty,
      );
      expect(
        prefs.getStringList('gmail.seen.user-1'),
        containsAll(['transfer', 'same']),
      );
      expect(prefs.containsKey('sms.discard.user-2.3'), isTrue);
      expect(prefs.containsKey('sms.discard.user-1.2'), isFalse);
    },
  );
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
          referenceDigest: null,
          payee: 'Merchant',
        ),
        (
          id: 'dup-50',
          date: now.subtract(const Duration(minutes: 1)),
          amount: 50.0,
          category: 'Food & Dining',
          bank: 'hdfcbank.bank.in',
          paymentMethod: 'UPI',
          referenceDigest: 'sms-cafe',
          payee: 'Cafe',
        ),
        (
          id: 'old-unseeded',
          date: now.subtract(const Duration(days: 2)),
          amount: 2775.0,
          category: 'Shopping',
          bank: 'hdfcbank.bank.in',
          paymentMethod: 'UPI',
          referenceDigest: null,
          payee: 'Store',
        ),
      ];

      final notifications = <(String, String)>[];
      final review = await GmailAlerts.instance.processDetectedAlerts(
        owner: 'user-1',
        recorded: const {'5000:sms-cafe'},
        alerts: alerts,
        stored: const [],
        prefs: prefs,
        ledger: ledger,
        notify: (title, body) async => notifications.add((title, body)),
      );

      expect(ledger.expenses.where((e) => e.amount == 1.0).length, 1);
      expect(ledger.expenses.where((e) => e.amount == 50.0).length, 1);
      expect(ledger.expenses.where((e) => e.amount == 2775.0), hasLength(1));
      expect(review, isEmpty);
      expect(notifications.length, 1);
      final keys = prefs.getStringList('gmail.logged.user-1')!.toSet();
      expect(keys, hasLength(2));
      expect(
        GmailAlerts.matchAutoLogs(
          'user-1',
          keys,
          ledger.expenses,
        ).map((e) => e.amount),
        unorderedEquals([1, 2775]),
      );
      expect(GmailAlerts.matchAutoLogs('user-1', keys, []), isEmpty);
      expect(notifications.single.$1, '₹1 Spent via UPI');
      expect(
        prefs.getStringList('gmail.seen.user-1'),
        containsAll(['recent-1', 'dup-50', 'old-unseeded']),
      );
    },
  );
  test(
    'cold login skips SMS and auto-logs historical debits once across syncs',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final ledger = _RecordingExpenseProvider();
      final now = DateTime.now();
      final old = now.subtract(const Duration(days: 2));
      BankDebit mail(String id, DateTime date, double amount) => (
        id: id,
        date: date,
        amount: amount,
        bank: 'bank.in',
        category: 'Other',
        paymentMethod: 'UPI',
        payee: '',
        referenceDigest: switch (id) {
          'sms' => 'sms-now',
          'historical' => 'sms-old',
          'review' => 'review-ref',
          _ => 'new-ref',
        },
      );
      Expense sms(DateTime date) => Expense(
        amount: 120,
        category: 'Shopping',
        paymentMethod: 'Card',
        expenseDate: date.millisecondsSinceEpoch,
        createdAt: 1,
        updatedAt: 1,
      );
      final alerts = [
        mail('sms', now, 120),
        mail('historical', old, 120),
        mail('review', old, 50),
        mail('new', now, 120.01),
        mail('second-message', now, 120.01),
      ];
      final notifications = <String>[];
      Future<List<BankDebit>> sync(List<Expense> stored) =>
          GmailAlerts.instance.processDetectedAlerts(
            owner: 'user-1',
            alerts: alerts,
            recorded: {
              '12000:sms-now',
              '12000:sms-old',
              if (stored.any((e) => e.amount == 50)) '5000:review-ref',
            },
            prefs: prefs,
            ledger: ledger,
            stored: stored,
            notify: (title, _) async => notifications.add(title),
          );
      final stored = [
        sms(now),
        sms(old).copyWith(userId: 'user-1'),
        sms(now).copyWith(userId: 'other', amount: 120.01),
        sms(now).copyWith(type: TransactionType.income, amount: 120.01),
      ];
      expect(await sync(stored), isEmpty);
      expect(
        ledger.expenses.map((e) => e.amount),
        unorderedEquals([50, 120.01]),
      );
      ledger.setExpensesForTesting([]);
      expect(await sync([]), isEmpty);
      expect(ledger.expenses, isEmpty);
      expect(notifications, hasLength(1));
      expect(await sync([sms(old).copyWith(amount: 50)]), isEmpty);
    },
  );
  test(
    'same Gmail id across mailboxes, repeated payments and SMS references',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final ledger = _RecordingExpenseProvider();
      final now = DateTime.now();
      BankDebit alert(String id, String? ref, {double amount = 50}) => (
        id: id,
        date: now,
        amount: amount,
        bank: 'bank.in',
        category: 'Other',
        paymentMethod: 'UPI',
        payee: 'Cafe',
        referenceDigest: ref,
      );
      final old = now.subtract(const Duration(days: 5));
      final unknown = Expense(
        amount: 50,
        category: 'Other',
        paymentMethod: 'UPI',
        expenseDate: old.millisecondsSinceEpoch,
        createdAt: 5,
        updatedAt: 5,
      );
      final historical = alert('old-match', 'possible');
      final held = await GmailAlerts.instance.processDetectedAlerts(
        owner: 'one',
        mailbox: 'one.test',
        stored: [unknown],
        prefs: prefs,
        ledger: ledger,
        alerts: [
          (
            id: historical.id,
            date: old,
            bank: historical.bank,
            amount: historical.amount,
            category: historical.category,
            paymentMethod: historical.paymentMethod,
            payee: historical.payee,
            referenceDigest: historical.referenceDigest,
          ),
        ],
      );
      expect(held.single.id, 'old-match');
      expect(ledger.expenses, isEmpty);
      final work = GmailMailbox('work@gmail.com', 'one.work');
      Future<List<BankDebit>> sync(
        String box,
        List<BankDebit> batch,
        Set<String> saved,
      ) => GmailAlerts.instance.processDetectedAlerts(
        owner: 'one',
        mailbox: box,
        alerts: batch,
        stored: ledger.expenses,
        ledger: ledger,
        prefs: prefs,
        recorded: saved,
        smsRecorded: const {'5000:sms'},
        identified: {(5000, now.millisecondsSinceEpoch)},
        summary: box == work.scope ? work : null,
        notify: (_, __) async {},
      );
      await sync('one.primary', [
        alert('msg', 'first'),
        alert('copy', 'first'),
      ], {});
      expect(ledger.expenses, hasLength(1));
      final review = await sync(
        'one.work',
        [
          alert('msg', 'second'),
          alert('forwarded', 'first'),
          alert('sms-copy', 'sms'),
          alert('unclear', null),
          alert('different-amount', 'first', amount: 80),
        ],
        {'5000:first', '5000:sms'},
      );
      expect(
        ledger.expenses.map((e) => e.amount),
        unorderedEquals([50, 50, 80]),
      );
      expect(review.single.id, 'unclear');
      expect(work.loggedCount, 2);
      expect(work.smsCount, 1);
      await sync(
        'one.work',
        [alert('sms-copy', 'sms'), alert('another', 'sms')],
        {'5000:sms'},
      );
      await GmailMailbox.write(prefs, 'one', [work]);
      final restored =
          GmailMailbox.read(prefs, 'one', 'primary@gmail.com').single;
      expect(restored.smsCount, 1);
      expect(restored.loggedCount, 2);
      expect(prefs.getStringList('gmail.seen.one.primary'), ['msg', 'copy']);
      expect(
        prefs.getStringList('gmail.seen.one.work'),
        containsAll(['msg', 'forwarded', 'sms-copy']),
      );
      ledger.setExpensesForTesting([]);
      expect(
        (await sync('one.work', [alert('unclear', null)], {})).single.id,
        'unclear',
      );
      expect(ledger.expenses, isEmpty);
    },
  );
  test('Exact SBI Card BLINKIT purchase parses even with multiple auth headers', () {
    const blinkitAlert =
        'Dear Cardholder,\n\n'
        'This is to inform you that,\n\n'
        'Rs.464.30 spent on your SBI Credit Card ending 9277 at BLINKIT on 29/12/26. '
        'Trxn. not done by you? Report at https://sbicard.com/Dispute . If you have not '
        'authorized this transaction please contact the SBI Card helpline at 39 02 02 02 '
        '(prefix local STD code) or 1860 180 1290.\n'
        'Safe Banking Tip: Never share your Card Number, CVV, PIN, OTP, Internet Banking '
        'User ID, Password or URN with anyone, even if the caller claims to be a bank employee. '
        'Sharing these details can lead to unauthorized access to your account.';

    final debit = parseBankAlert({
      'id': 'sbi-blinkit-1',
      'internalDate':
          '${DateTime(2026, 12, 29, 10, 30).millisecondsSinceEpoch}',
      'payload': {
        'headers': [
          {'name': 'From', 'value': 'SBI Card <onlinesbicard@sbicard.com>'},
          {'name': 'Subject', 'value': 'Transaction alert on your SBI Credit Card'},
          {
            'name': 'Authentication-Results',
            'value': 'gateway.example.net; spf=pass smtp.mailfrom=sbicard.com',
          },
          {
            'name': 'Authentication-Results',
            'value':
                'mx.google.com; dkim=pass header.i=@sbicard.com; spf=pass; dmarc=pass (p=REJECT) header.from=sbicard.com',
          },
        ],
        'mimeType': 'text/plain',
        'body': {'data': base64Url.encode(utf8.encode(blinkitAlert))},
      },
    });

    expect(debit, isNotNull);
    expect(debit!.amount, 464.30);
    expect(debit.bank, 'sbicard.com');
    expect(debit.paymentMethod, 'Card');
    expect(debit.payee, 'BLINKIT');
    expect(debit.category, 'Shopping');
  });

  test('Supports newer Indian bank domains while rejecting bill due reminders and promo emails', () {
    final idfc = parse(
      'Your IDFC FIRST Bank A/C XX5512 is debited by INR 890.00 on 17-Dec-26 towards APOLLO PHARMACY UPI Ref 619283746123. Bal INR 31,400.00',
      domain: 'idfcfirstbank.com',
    );
    expect(idfc, isNotNull);
    expect(idfc!.amount, 890.00);
    expect(idfc.payee, 'APOLLO PHARMACY');
    expect(idfc.category, 'Health & Wellness');

    expect(
      parse(
        'Dear Cardholder, total dues for HDFC Bank Credit Card ending 9812 are Rs.24,540.00, due on 15-Jan-2027. Pay via NetBanking. Ignore if paid.',
        domain: 'hdfcbank.net',
      ),
      isNull,
    );
    expect(
      parse(
        'HDFC Bank Credit Card xx6706 Update: Convert Rs.3853 spend to SmartEMI. Interest rate reduced to 1.25% p.m.',
        domain: 'hdfcbank.net',
      ),
      isNull,
    );
  });
}

class _RecordingExpenseProvider extends ExpenseProvider {
  _RecordingExpenseProvider() : super(autoFetch: false);

  @override
  Future<Expense?> addBankDebit(
    Expense expense,
    String owner,
    Duration window, {
    String? reference,
    bool confirmed = false,
  }) async {
    setExpensesForTesting([
      expense.copyWith(id: expenses.length + 10),
      ...expenses,
    ]);
    return expenses.first;
  }
}
