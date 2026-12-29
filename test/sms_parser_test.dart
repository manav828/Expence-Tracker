import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/services/sms_parser.dart';

void main() {
  group('SmsParser Tests', () {
    test('Correctly parses HDFC Salary SMS with deposited amount and company name', () {
      const sms = 'Update! INR 30,185.00 deposited in HDFC Bank A/c XX8401 on 07-SEP-26 for A2AINT01 - ONPRINTSHOP SOFTWARE PRIVATE LIMITED - Salary - SALARY AUG 2026.Avl bal INR 30,810.89. Cheque deposits in A/C are subject to clearing';

      final result = SmsParser.parse(sms);

      expect(result, isNotNull);
      expect(result!.amount, 30185.00);
      expect(result.bank, 'HDFC');
      expect(result.paymentMethod, 'Transfer');
      expect(result.category, 'Salary');
      expect(result.isExpense, false);
      expect(result.payee.contains('ONPRINTSHOP SOFTWARE'), true);
    });

    test('Correctly parses HDFC Card transaction', () {
      const sms = '''Txn Rs.20.00
On HDFC Bank Card 6706
At paytm-7289005034@ptys 
by UPI 125529188357
On 30-06''';

      final result = SmsParser.parse(sms);

      expect(result, isNotNull);
      expect(result!.amount, 20.00);
      expect(result.bank, 'HDFC');
      expect(result.paymentMethod, 'Card');
      expect(result.isExpense, true);
    });

    test('Correctly parses SBI Debit transaction', () {
      const sms = 'Dear SBI UPI user A/C X1412 debited by 1000.00 on date 30Mar26 trf to MUTUAL FUNDS ICC Refno 645596222024';

      final result = SmsParser.parse(sms);

      expect(result, isNotNull);
      expect(result!.amount, 1000.00);
      expect(result.bank, 'SBI');
      expect(result.category, 'Investment');
      expect(result.isExpense, true);
    });

    test('Correctly parses HDFC UPI transfer to merchant', () {
      const sms = '''Sent Rs.80.00
From HDFC Bank A/C *8401
To dilipbhai ghughrwala
On 11/07/26
Ref 126100685141''';

      final result = SmsParser.parse(sms);

      expect(result, isNotNull);
      expect(result!.amount, 80.00);
      expect(result.bank, 'HDFC');
      expect(result.category, 'Food & Dining');
      expect(result.isExpense, true);
    });

    test('Bug #11: Correctly parses debited amount when available balance is mentioned first', () {
      const sms = 'Avl Bal is Rs 85,000.00 after debited by Rs 150.00 at Starbucks.';
      final result = SmsParser.parse(sms);
      expect(result, isNotNull);
      expect(result!.amount, 150.00);
      expect(result.isExpense, true);
    });

    test('Bug #12: Rejects OTP and 2FA authentication SMS', () {
      const sms1 = 'Your OTP for transaction of Rs. 450.00 at Swiggy is 849201. Do not share this OTP with anyone.';
      final result1 = SmsParser.parse(sms1);
      expect(result1, isNull);

      const sms2 = 'Use 948102 as your secret code for ICICI Netbanking. Valid for 5 mins.';
      final result2 = SmsParser.parse(sms2);
      expect(result2, isNull);
    });

    test('Bug #13: Rejects marketing and promotional offer SMS', () {
      const sms1 = 'Get Flat Rs. 200 off on your next order on Myntra with code STYLE200!';
      final result1 = SmsParser.parse(sms1);
      expect(result1, isNull);

      const sms2 = 'Pre-approved personal loan of Rs 5,00,000 available at 10.5% interest. Apply now!';
      final result2 = SmsParser.parse(sms2);
      expect(result2, isNull);
    });

    test('Parses various credit keywords as income', () {
      const sms1 = 'Dear SBI User, A/c 1234 credited by Rs 5000.00 on 14Nov26 by transfer from UPI/John. Avl Bal Rs 15000.00';
      final res1 = SmsParser.parse(sms1);
      expect(res1, isNotNull);
      expect(res1!.amount, 5000.0);
      expect(res1.isExpense, false);

      const sms2 = 'Refund of Rs 799.00 processed and credited to your account XX4321 on 14-Nov-2026.';
      final res2 = SmsParser.parse(sms2);
      expect(res2, isNotNull);
      expect(res2!.amount, 799.0);
      expect(res2.isExpense, false);

      const sms3 = 'Dear Customer, your a/c XX1234 is credited with INR 1,200.00 on 14-NOV-2026. Avl bal INR 8,000.00';
      final res3 = SmsParser.parse(sms3);
      expect(res3, isNotNull);
      expect(res3!.amount, 1200.0);
      expect(res3.isExpense, false);
    });

    test('Parses SBI Credit Card BLINKIT spend alert with Safe Banking Tip footer', () {
      const sbiAlert = '''Dear Cardholder,

This is to inform you that,

Rs.464.30 spent on your SBI Credit Card ending 9277 at BLINKIT on 29/12/26. Trxn. not done by you? Report at https://sbicard.com/Dispute . If you have not authorized this transaction please contact the SBI Card helpline at 39 02 02 02 (prefix local STD code) or 1860 180 1290.
Safe Banking Tip: Never share your Card Number, CVV, PIN, OTP, Internet Banking User ID, Password or URN with anyone, even if the caller claims to be a bank employee. Sharing these details can lead to unauthorized access to your account.''';

      final result = SmsParser.parse(sbiAlert);

      expect(result, isNotNull);
      expect(result!.isExpense, true);
      expect(result.amount, 464.30);
      expect(result.bank, 'SBI');
      expect(result.paymentMethod, 'Card');
      expect(result.payee, 'BLINKIT');
      expect(result.category, 'Shopping');
    });

    test('Still rejects genuine OTP appended after SBI Card spend text', () {
      const mixedOtp =
          'Your OTP is 482910 for Rs.464.30 spent on your SBI Credit Card ending 9277 at BLINKIT on 29/12/26. '
          'Safe Banking Tip: Never share your Card Number, CVV, PIN, OTP, Internet Banking User ID, Password or URN with anyone, even if the caller claims to be a bank employee.';

      expect(SmsParser.parse(mixedOtp), isNull);
    });
  });
}
