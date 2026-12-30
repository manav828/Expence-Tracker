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

    test('Parses BOB Dr. from A/C and Cr. to VPA SMS as debit expense, not income', () {
      const bobDebit =
          'Rs.43.00 Dr. from A/C XXXXXX6513 and Cr. to paytm-8774066@ptybl. Ref:244001616398. AvlBal:Rs19201.76(2026:12:30 06:10:57). Not you? Call 18005700/5000-BOB';

      final result = SmsParser.parse(bobDebit);

      expect(result, isNotNull);
      expect(result!.isExpense, true);
      expect(result.amount, 43.00);
      expect(result.bank, 'BOB');
      expect(result.paymentMethod, 'UPI');
      expect(result.payee, 'paytm-8774066@ptybl');
    });

    test('Parses Cr. to A/C transfer without Dr. as income', () {
      const bobCredit =
          'Rs.5000.00 Cr. to A/C XXXXXX6513 by transfer. Ref:244001616399. AvlBal:Rs24201.76';

      final result = SmsParser.parse(bobCredit);

      expect(result, isNotNull);
      expect(result!.isExpense, false);
      expect(result.amount, 5000.00);
    });

    test('Rejects Axis MakeMyTrip voucher promo and HDFC SmartEMI offer messages', () {
      const axisPromo =
          'Earn MakeMyTrip vouchers worth up to INR 20,000* every month on international spends, including a bonus voucher of INR 2,000* on 3 or more in-store purchases using your Axis Bank Credit Card. To participate, give a missed call on +91 91529 72125. Valid till 31/01/27. *T&C https://Axbk.in/AXISMR/XZt748DKnPT';
      const hdfcSmartEmiOffer =
          'HDFC Bank Credit Card xx6706 Update: Convert Rs.3853 spend to SmartEMI. Interest rate reduced to 1.25% p.m.: https://1.hdfc.bank.in/HDFCBK/a/ksIpc T&C';

      expect(SmsParser.parse(axisPromo), isNull);
      expect(SmsParser.parse(hdfcSmartEmiOffer), isNull);
    });

    test('Parses major Indian bank debit and credit formats across UPI, Card, NEFT/IMPS', () {
      final iciciUpi = SmsParser.parse(
        'ICICI Bank Account XX891 is debited with Rs 350.00 on 17-Dec-26 by UPI-Swiggy (Utr: 632194851234). Bal: Rs 5,120.40.',
      );
      expect(iciciUpi, isNotNull);
      expect(iciciUpi!.isExpense, true);
      expect(iciciUpi.amount, 350.00);
      expect(iciciUpi.bank, 'ICICI');
      expect(iciciUpi.paymentMethod, 'UPI');
      expect(iciciUpi.payee, 'Swiggy');
      expect(iciciUpi.category, 'Food & Dining');

      final iciciCard = SmsParser.parse(
        'INR 44.00 spent using ICICI Bank Card XX9100 on 21-Sep-24 on IND*Amazon. Avl Limit: INR 8,811.73. If not you, call 1800 1080/SMS BLOCK 9100 to 5676766.',
      );
      expect(iciciCard, isNotNull);
      expect(iciciCard!.isExpense, true);
      expect(iciciCard.amount, 44.00);
      expect(iciciCard.paymentMethod, 'Card');
      expect(iciciCard.payee, 'IND*Amazon');
      expect(iciciCard.category, 'Shopping');

      final hdfcVpa = SmsParser.parse(
        'Amt: Rs 650.00 debited from A/c X3451 on 17-Dec-26 to VPA merchant@icici. Inf: UPI/P2M. Bal: Rs 8,400.12.',
      );
      expect(hdfcVpa, isNotNull);
      expect(hdfcVpa!.isExpense, true);
      expect(hdfcVpa.amount, 650.00);
      expect(hdfcVpa.paymentMethod, 'UPI');
      expect(hdfcVpa.payee, 'merchant@icici');

      final idfcTowards = SmsParser.parse(
        'Your IDFC FIRST Bank A/C XX5512 is debited by INR 890.00 on 17-Dec-26 towards APOLLO PHARMACY UPI Ref 619283746123. Bal INR 31,400.00',
      );
      expect(idfcTowards, isNotNull);
      expect(idfcTowards!.isExpense, true);
      expect(idfcTowards.amount, 890.00);
      expect(idfcTowards.bank, 'IDFC FIRST');
      expect(idfcTowards.paymentMethod, 'UPI');
      expect(idfcTowards.payee, 'APOLLO PHARMACY');
      expect(idfcTowards.category, 'Health & Wellness');

      final canaraUpi = SmsParser.parse(
        'Rs. 400.00 debited from Canara Bank A/c XX8812 on 17-Dec-26 towards UPI-CoffeeShop. Bal: Rs. 4,150.00.',
      );
      expect(canaraUpi, isNotNull);
      expect(canaraUpi!.bank, 'Canara');
      expect(canaraUpi.payee, 'CoffeeShop');
      expect(canaraUpi.category, 'Food & Dining');

      final indusIndCard = SmsParser.parse(
        'Rs. 1,499.00 spent on IndusInd Bank Credit Card 9423 at Mobikwik is Approved. Available Limit: INR 9,649.02.',
      );
      expect(indusIndCard, isNotNull);
      expect(indusIndCard!.bank, 'IndusInd');
      expect(indusIndCard.paymentMethod, 'Card');
      expect(indusIndCard.payee, 'Mobikwik');

      final kotakCard = SmsParser.parse(
        'Spent INR 1,499.00 on Kotak Credit Card 1234 at ZOMATO on 17-Dec-26. Avl Lmt: INR 50,000.00',
      );
      expect(kotakCard, isNotNull);
      expect(kotakCard!.bank, 'Kotak');
      expect(kotakCard.paymentMethod, 'Card');
      expect(kotakCard.payee, 'ZOMATO');
      expect(kotakCard.category, 'Food & Dining');

      final axisNeftCredit = SmsParser.parse(
        'Axis Bank has credited INR 45,000.00 to account number XX902 on 17-Dec-26 via NEFT-HDFC0001234',
      );
      expect(axisNeftCredit, isNotNull);
      expect(axisNeftCredit!.isExpense, false);
      expect(axisNeftCredit.amount, 45000.00);
      expect(axisNeftCredit.bank, 'Axis');
      expect(axisNeftCredit.paymentMethod, 'Transfer');
    });

    test('Rejects bank promos, loan pitches, limit upgrades, bill reminders, and EMI bounces with amounts', () {
      const nonTxMessages = [
        'Dear Customer, you have a pre-approved personal loan of up to Rs.5,00,000 at a special interest rate starting @ 10.49%. No documentation required. Click here to disburse instantly: bit.ly/3xyzABC | T&C Apply',
        'Great News! Your ICICI Bank Coral Credit Card limit is eligible for an upgrade to Rs.3,50,000. Reply UPGRADE or click here to accept your new enhanced credit limit now: https://bit.ly/3xyzXYZ',
        "Convert your SBI Credit Card purchases into easy EMIs starting at Rs.1,800/month. No paperwork needed. SMS 'EMI' to 567676 or visit bnk.in/emi",
        'Dear Cardholder, total dues for HDFC Bank Credit Card ending 9812 are Rs.24,540.00, due on 15-Jan-2027. Pay via NetBanking or SmartBuy to avoid late fees. Ignore if paid.',
        'Reminder: Your loan installment of Rs.14,200 for account loan #LN9842 is due on 10-01-2027. Please keep funds ready in your linked account for auto-debit (NACH)',
        'Dear Customer, your EMI of Rs.8,500 for Loan A/C ending 5512 could not be processed due to insufficient funds/inactive mandate. Bounce charges may apply.',
        'Book a Fixed Deposit of Rs.1,00,000 with Kotak Mahindra Bank and get attractive interest rate 7.8% p.a.',
        'Your Axis Bank account ending 4092 is pre-qualified for a Consumer Durable EMI card with a limit of Rs.1,00,000. Tap to activate.',
      ];

      for (final msg in nonTxMessages) {
        expect(SmsParser.parse(msg), isNull, reason: 'Should ignore non-transaction message: $msg');
      }
    });
  });
}
