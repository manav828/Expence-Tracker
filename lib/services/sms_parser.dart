class ParsedSmsResult {
  final double amount;
  final bool isExpense;
  final String paymentMethod;
  final String bank;
  final String payee;
  final String category;
  final String originalMessage;

  ParsedSmsResult({
    required this.amount,
    required this.isExpense,
    required this.paymentMethod,
    required this.bank,
    required this.payee,
    required this.category,
    required this.originalMessage,
  });
}

class SmsParser {
  /// Removes known bank security tips from verified card-spend alerts so
  /// keywords inside the disclaimer (e.g. "OTP", "Never share") do not discard
  /// real transactions, while keeping all surrounding text intact.
  static String stripBankSafetyFooter(String message) {
    var cleaned = message.replaceAll('₹', 'INR ');
    if (RegExp(
      r'\bspent\s+on\s+(?:your\s+)?SBI\s+(?:Credit\s+)?Card(?:\s+(?:ending(?:\s+with)?|no\.?))?\s+(?:[xX*]+)?\d{4}\b',
      caseSensitive: false,
    ).hasMatch(cleaned)) {
      cleaned = cleaned.replaceFirst(
        RegExp(
          r'Safe\s+Banking\s+Tip:\s*Never\s+share\s+your\s+Card\s+Number,\s*CVV,\s*PIN,\s*OTP(?:,\s*Internet\s+Banking\s+User\s+ID)?,\s*Password,?\s*or\s+URN\s+with\s+anyone,\s*even\s+if\s+the\s+caller\s+claims\s+to\s+be\s+a\s+bank\s+employee\.?',
          caseSensitive: false,
        ),
        ' ',
      );
    }
    return cleaned;
  }

  static ParsedSmsResult? parse(String message) {
    if (message.trim().isEmpty) return null;

    final cleanedMsg = stripBankSafetyFooter(message);
    final lowerMsg = cleanedMsg.toLowerCase();

    // 1. Exclude OTP / 2FA / Verification Messages (Issue #12)
    final otpIndicators = [
      'otp',
      'one time password',
      'verification code',
      'security code',
      'auth code',
      'secret code',
      'do not share',
      'never share',
      'valid for',
      'is your code',
    ];
    for (final indicator in otpIndicators) {
      if (lowerMsg.contains(indicator)) {
        return null;
      }
    }

    // 1.5 Exclude failed, pending, mandate-setup, collect-request & bill-due reminders
    if (RegExp(
      r'\b(failed|pending|declined|unsuccessful|rejected|cancelled|canceled|bounced?|insufficient\s+funds?|scheduled)\b'
      r'|(?:could\s+not|unable\s+to|not)\s+be\s+processed'
      r'|(?:will|to)\s+be\s+debited'
      r'|\bignore\s+if\s+(?:already\s+)?paid\b|\bif\s+already\s+paid\b'
      r'|\b(?:total|minimum|min)\s+(?:amount\s+)?dues?\b'
      r'|\b(?:statement|e-?statement|bill)\s+(?:is\s+|has\s+been\s+)?generated\b'
      r'|\b(?:keep\s+(?:sufficient\s+)?funds?\s+(?:ready|in\s+your)|ensure\s+sufficient\s+balance|avoid\s+late\s+fees?)\b'
      r'|\b(?:collect|payment)\s+request\b|\bhas\s+requested\b'
      r'|\b(?:e-?mandate|mandate|autopay)\s+(?:created|registered|approved|set)\b',
      caseSensitive: false,
    ).hasMatch(cleanedMsg)) {
      return null;
    }

    // 2. Exclude Promotional / Marketing / Loan / Limit / EMI Offers (Issue #13)
    final promoIndicators = [
      'flat rs',
      'flat inr',
      'cashback',
      'off on',
      'discount',
      'coupon',
      'pre-approved',
      'pre approved',
      'pre-qualified',
      'prequalified',
      'apply for loan',
      'apply now',
      'apply today',
      'apply instantly',
      'disburse instantly',
      'win cash',
      'congratulations',
      'promocode',
      'promo code',
      'save up to',
      'up to rs',
      'up to inr',
      'up to ₹',
      'worth up to',
      'hurry',
      'reward points',
      'claim now',
      'free voucher',
      'bonus voucher',
      'missed call',
      'to participate',
      'smartemi offer',
      'convert to emi',
      'interest rate reduced',
      'valid till',
      'special offer',
      'exclusive offer',
      'festive offer',
      'limited period',
      'no paperwork',
      'no documentation',
      'zero physical verification',
      'processing fee',
      'tap to activate',
      'click here to',
      'reply upgrade',
      'avail now',
      'balance transfer',
    ];
    for (final indicator in promoIndicators) {
      if (lowerMsg.contains(indicator)) {
        return null;
      }
    }
    if (RegExp(
      r'\bvouchers?\s+worth\b|\bearn\b[^.]{0,60}\bvouchers?\b'
      r'|\bconvert\b[^.]{0,60}\bspend\s+to\b|\bconvert\b[^.]{0,60}\b(?:smart\s*emi|easy\s*emis?|emi)\b'
      r'|\b(?:interest\s+rate|rate\s+of\s+interest)\s+(?:reduced|starting|at|from)\b|\bstarting\s+@\s*[\d.]+%'
      r'|\b(?:personal|instant|top[- ]?up|home|car|business|consumer\s+durable)\s+loan\b'
      r'|\b(?:credit\s+limit|card\s+limit)\s+(?:is\s+)?(?:eligible|upgrade\w*|enhance\w*|increase\w*)\b'
      r'|\beligible\s+for\b[^.]{0,50}\b(?:upgrade|limit|loan|card|offer)\b'
      r'|\bsms\s+["\x27]?(?:emi|loan|upgrade|opt|yes|join|apply)["\x27]?\s+to\b'
      r'|\b(?:book|open)\s+(?:an?\s+)?(?:fd|fixed\s+deposit)\b|\bfixed\s+deposit\b[^.]{0,40}\brate\b',
      caseSensitive: false,
    ).hasMatch(cleanedMsg)) {
      return null;
    }

    // 3. Determine Type (Expense vs Income)
    final hasDrAbbr = RegExp(
      r'\bdr\.?\s+(?:from|with|by|of|a/c|acct|account)\b|(?:rs\.?|inr)\s*[0-9,]+(?:\.[0-9]{1,2})?\s*dr\.?\b',
      caseSensitive: false,
    ).hasMatch(cleanedMsg);
    final hasCrAbbr = RegExp(
      r'\bcr\.?\s+(?:to|in|into|with|by)\b|(?:rs\.?|inr)\s*[0-9,]+(?:\.[0-9]{1,2})?\s*cr\.?\b',
      caseSensitive: false,
    ).hasMatch(cleanedMsg);

    final hasDebitVerbs =
        RegExp(
          r'\b(?:debited|deducted|spent|paid|withdrawn|charged)\b|\bused\s+(?:at|for)\b|\b(?:sent|txn|purchase\s+of|transferred)\s+(?:rs\.?|inr)\b|\b(?:sent|txn)\s+rs\b',
          caseSensitive: false,
        ).hasMatch(cleanedMsg) ||
        hasDrAbbr;

    final hasCreditVerbs =
        RegExp(
          r'\b(?:credited|received|deposited|salary|refund(?:ed)?|reversal)\b|\badded\s+to\s+(?:your\s+)?(?:a/c|acct|account)\b',
          caseSensitive: false,
        ).hasMatch(cleanedMsg) ||
        hasCrAbbr;

    bool isExpense = false;
    bool isIncome = false;

    if (hasDebitVerbs && hasCreditVerbs) {
      final isExplicitReversalCredit =
          (lowerMsg.contains('refund') || lowerMsg.contains('reversal')) &&
          RegExp(
            r'\b(?:credited|cr\.?)\s+to\s+(?:your\s+)?(?:a/c|acct|account)\b',
            caseSensitive: false,
          ).hasMatch(cleanedMsg);
      final isAccountDebited =
          RegExp(
            r'\b(?:debited|deducted|dr\.?)\s+(?:from|for|by)\b|(?:rs\.?|inr)\s*[0-9,]+(?:\.[0-9]{1,2})?\s*dr\.?\b',
            caseSensitive: false,
          ).hasMatch(cleanedMsg);
      if (isExplicitReversalCredit) {
        isIncome = true;
      } else if (isAccountDebited) {
        isExpense = true;
      } else if (RegExp(
        r'\b(?:credited|cr\.?)\s+to\s+(?:your\s+)?(?:a/c|acct|account)\b|\b(?:credited|cr\.?)\s+(?:with|by)\b',
        caseSensitive: false,
      ).hasMatch(cleanedMsg)) {
        isIncome = true;
      } else {
        isExpense = true;
      }
    } else if (hasDebitVerbs) {
      isExpense = true;
    } else if (hasCreditVerbs) {
      isIncome = true;
    } else {
      // If neither explicit debit nor credit keywords exist, do not treat as transaction
      return null;
    }

    // 4. Extract Amount - avoiding balance/limit collision (Issue #11)
    // Priority 1: Verb directly associated with amount (e.g. "debited by/for/of Rs 450", "Spent INR 1,499.00")
    final verbAmountRegex = RegExp(
      r'(?:debited|deducted|credited|spent|paid|withdrawn|deposited|sent|received|txn(?:\s+of)?|charged|used)\s*(?:by|with|for|in|of|to)?\s*(?:rs\.?|inr)?\s*([0-9,]+(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    );

    // Priority 2: Amount directly preceding verb (e.g. "Rs 450 debited", "INR 1,200 is credited", "Rs.43.00 Dr.")
    final amountVerbRegex = RegExp(
      r'(?:rs\.?|inr)\s*([0-9,]+(?:\.[0-9]{1,2})?)\s*(?:(?:is|was|has\s+been)\s+)?(?:debited|deducted|credited|spent|paid|transferred|deposited|withdrawn|charged|dr\.?|cr\.?\b)',
      caseSensitive: false,
    );

    double? amount;
    final verbMatch = verbAmountRegex.firstMatch(cleanedMsg);
    if (verbMatch != null && verbMatch.group(1) != null) {
      amount = double.tryParse(verbMatch.group(1)!.replaceAll(',', ''));
    }

    if (amount == null) {
      final amountVerbMatch = amountVerbRegex.firstMatch(cleanedMsg);
      if (amountVerbMatch != null && amountVerbMatch.group(1) != null) {
        amount = double.tryParse(amountVerbMatch.group(1)!.replaceAll(',', ''));
      }
    }

    // Fallback: search for Rs./INR but explicitly ignore if preceded by "bal", "avl", "available", "limit", "lmt"
    if (amount == null) {
      final generalRegex = RegExp(r'(?:rs\.?|inr)\s*([0-9,]+(?:\.[0-9]{1,2})?)', caseSensitive: false);
      for (final m in generalRegex.allMatches(cleanedMsg)) {
        final startIdx = m.start;
        final prefix = cleanedMsg.substring(startIdx > 20 ? startIdx - 20 : 0, startIdx).toLowerCase();
        if (prefix.contains('bal') ||
            prefix.contains('avl') ||
            prefix.contains('available') ||
            prefix.contains('limit') ||
            prefix.contains('lmt') ||
            prefix.contains('closing')) {
          continue; // Skip available balance/limit
        }
        final val = double.tryParse(m.group(1)!.replaceAll(',', ''));
        if (val != null && val > 0) {
          amount = val;
          break;
        }
      }
    }

    if (amount == null || amount <= 0) {
      return null;
    }

    // 5. Payment Method
    String paymentMethod = 'UPI';
    if (lowerMsg.contains('credit card') ||
        lowerMsg.contains('card') ||
        lowerMsg.contains('cc ')) {
      paymentMethod = 'Card';
    } else if (lowerMsg.contains('debit card') || lowerMsg.contains('dc ')) {
      paymentMethod = 'Card';
    } else if (lowerMsg.contains('upi') ||
        lowerMsg.contains('vpa') ||
        RegExp(r'[a-z0-9._-]+@[a-z]{2,}', caseSensitive: false).hasMatch(cleanedMsg)) {
      paymentMethod = 'UPI';
    } else if (lowerMsg.contains('netbanking') ||
        lowerMsg.contains('transfer') ||
        lowerMsg.contains('trf') ||
        lowerMsg.contains('deposited') ||
        lowerMsg.contains('a/c') ||
        lowerMsg.contains('bank')) {
      paymentMethod = 'Transfer';
    } else if (lowerMsg.contains('cash')) {
      paymentMethod = 'Cash';
    }

    // 6. Detect Bank (match earliest non-IFSC / non-VPA bank brand mention)
    final bankPatterns = <String, RegExp>{
      'HDFC': RegExp(r'(?<!@)\bhdfc(?:\s+bank)?\b(?![0-9]{4,})', caseSensitive: false),
      'SBI': RegExp(r'(?<!@)\bsbi(?:card|\s+bank|\s+credit\s+card|\s+upi)?\b(?![0-9]{4,})', caseSensitive: false),
      'ICICI': RegExp(r'(?<!@)\bicici(?:\s+bank)?\b(?![0-9]{4,})', caseSensitive: false),
      'Axis': RegExp(r'(?<!@)\baxis(?:\s+bank)?\b(?![0-9]{4,})', caseSensitive: false),
      'Kotak': RegExp(r'(?<!@)\bkotak(?:\s+bank|\s+mahindra|\s+credit\s+card)?\b(?![0-9]{4,})', caseSensitive: false),
      'PNB': RegExp(r'(?<!@)\bpnb(?:\s+bank)?\b(?![0-9]{4,})', caseSensitive: false),
      'BOB': RegExp(r'(?<!@)\b(?:bob|bobsb|bank\s+of\s+baroda)\b(?![0-9]{4,})', caseSensitive: false),
      'IDFC FIRST': RegExp(r'(?<!@)\bidfc(?:\s+first)?(?:\s+bank)?\b', caseSensitive: false),
      'Canara': RegExp(r'(?<!@)\bcanara(?:\s+bank)?\b', caseSensitive: false),
      'IndusInd': RegExp(r'(?<!@)\bindusind(?:\s+bank)?\b', caseSensitive: false),
      'Yes Bank': RegExp(r'(?<!@)\byes\s*bank\b', caseSensitive: false),
      'Federal Bank': RegExp(r'(?<!@)\bfederal(?:\s+bank)?\b', caseSensitive: false),
      'Union Bank': RegExp(r'(?<!@)\bunion\s+bank\b', caseSensitive: false),
      'AU Bank': RegExp(r'(?<!@)\b(?:au\s+bank|aubl)\b', caseSensitive: false),
      'RBL': RegExp(r'(?<!@)\brbl(?:\s+bank)?\b', caseSensitive: false),
      'OneCard': RegExp(r'(?<!@)\bonecard\b', caseSensitive: false),
      'Amex': RegExp(r'(?<!@)\b(?:amex|american\s+express)\b', caseSensitive: false),
      'HSBC': RegExp(r'(?<!@)\bhsbc\b', caseSensitive: false),
    };
    String bank = 'Bank';
    int? earliestBankIdx;
    for (final entry in bankPatterns.entries) {
      final m = entry.value.firstMatch(cleanedMsg);
      if (m != null && (earliestBankIdx == null || m.start < earliestBankIdx)) {
        earliestBankIdx = m.start;
        bank = entry.key;
      }
    }

    // 7. Detect Payee / Beneficiary / Employer
    String cleanExtractedPayee(String raw) {
      final cleaned =
          raw
              .replaceAll(RegExp(r'^[A-Z0-9]+ - '), '')
              .replaceFirst(RegExp(r'^(?:vpa|upi[-/])\s*', caseSensitive: false), '')
              .replaceAll(RegExp(r'[\s.,:;]+$'), '')
              .trim();
      if (cleaned.isEmpty || RegExp(r'^[\d\s+/-]+$').hasMatch(cleaned)) {
        return '';
      }
      return cleaned;
    }

    final merchantBody =
        cleanedMsg
            .split(
              RegExp(
                r'(?:\.\s*|\s+)(?:if\s+not\s+you\b|not\s+(?:u|you)\?|trxn\.?\s+not\s+done\b|in\s+case\s+you\s+have\s+not\b|report\s+at\b|sms\s+block\b)',
                caseSensitive: false,
              ),
            )
            .first;

    String payee = '';
    if (lowerMsg.contains('salary')) {
      final salaryRegex = RegExp(
        r'(?:for|from)\s+([A-Za-z0-9@_.\s&-]+?)(?:(?:\s*-\s*Salary)|(?:\.Avl)|(?:\.)|\n|$)',
        caseSensitive: false,
      );
      final sMatch = salaryRegex.firstMatch(merchantBody);
      if (sMatch != null) {
        var rawPayee = sMatch.group(1)?.trim() ?? '';
        rawPayee = rawPayee.replaceAll(RegExp(r'^[A-Za-z0-9]+ - '), '').trim();
        payee = rawPayee.isNotEmpty ? '$rawPayee - Salary' : 'Salary';
      } else {
        payee = 'Salary';
      }
    } else {
      final primaryMerchantRegex = RegExp(
        r'\b(?:at|towards|trf\s+to|to|vpa)\s+(?!inform\s+you\b|block\b|reissue\b|report\b|dispute\b|participate\b|avoid\b|apply\b|(?:your\s+)?(?:a/c|acct|account|card)\b)(?:vpa\s+)?([A-Za-z0-9@*._\-&/\s]{2,45}?)(?=(?:\s+(?:on|by|ref(?:no)?|vpa|date|avl|bal|inf|info|utr|rrn|upi\s+ref|is\s+approved|trxn)\b)|(?:\s*\.(?:\s|$))|\s*\(|\n|$)',
        caseSensitive: false,
      );
      final primaryMatch = primaryMerchantRegex.firstMatch(merchantBody);
      if (primaryMatch != null) {
        payee = cleanExtractedPayee(primaryMatch.group(1) ?? '');
      }

      if (payee.isEmpty) {
        final byUpiMerchantRegex = RegExp(
          r'\bby\s+upi[-/\s]+([A-Za-z0-9@*._\-&\s]{2,35}?)(?=(?:\s+(?:on|ref(?:no)?|utr|rrn|avl|bal)\b)|(?:\s*\.(?:\s|$))|\s*\(|\n|$)',
          caseSensitive: false,
        );
        final byUpiMatch = byUpiMerchantRegex.firstMatch(merchantBody);
        if (byUpiMatch != null) {
          payee = cleanExtractedPayee(byUpiMatch.group(1) ?? '');
        }
      }

      if (payee.isEmpty) {
        final datedOnMerchantRegex = RegExp(
          r'\bon\s+\d{1,2}[-/][A-Za-z0-9]{2,3}[-/]\d{2,4}\s+on\s+([A-Za-z0-9@*._\-&\s]{2,35}?)(?=(?:\s+(?:avl|bal|if|not)\b)|(?:\s*\.(?:\s|$))|\s*\(|\n|$)',
          caseSensitive: false,
        );
        final datedOnMatch = datedOnMerchantRegex.firstMatch(merchantBody);
        if (datedOnMatch != null) {
          payee = cleanExtractedPayee(datedOnMatch.group(1) ?? '');
        }
      }

      if (payee.isEmpty) {
        final fallbackSourceRegex = RegExp(
          r'\b(?:from|for)\s+(?!inform\s+you\b|(?:your\s+)?(?:a/c|acct|account|card)\b)([A-Za-z0-9@*._\-&\s]{2,40}?)(?=(?:\s+(?:on|by|ref(?:no)?|vpa|date|avl|bal|inf|info|utr|upi\s+ref)\b)|(?:\s*\.(?:\s|$))|\s*\(|\n|$)',
          caseSensitive: false,
        );
        final fallbackMatch = fallbackSourceRegex.firstMatch(merchantBody);
        if (fallbackMatch != null) {
          payee = cleanExtractedPayee(fallbackMatch.group(1) ?? '');
        }
      }
    }

    // 8. Suggest Category
    String category = 'General';
    final payeeLower = '$payee $lowerMsg'.toLowerCase();
    if (payeeLower.contains('salary') || payeeLower.contains('payroll') || payeeLower.contains('stipend')) {
      category = 'Salary';
    } else if (payeeLower.contains('mutual fund') ||
        payeeLower.contains('groww') ||
        payeeLower.contains('zerodha') ||
        payeeLower.contains('invest')) {
      category = 'Investment';
    } else if (payeeLower.contains('food') ||
        payeeLower.contains('ghughr') ||
        payeeLower.contains('swiggy') ||
        payeeLower.contains('zomato') ||
        payeeLower.contains('restaurant') ||
        payeeLower.contains('cafe') ||
        payeeLower.contains('coffee')) {
      category = 'Food & Dining';
    } else if (payeeLower.contains('amazon') ||
        payeeLower.contains('flipkart') ||
        payeeLower.contains('blinkit') ||
        payeeLower.contains('zepto') ||
        payeeLower.contains('instamart') ||
        payeeLower.contains('bigbasket') ||
        payeeLower.contains('dmart') ||
        payeeLower.contains('grofers') ||
        payeeLower.contains('grocery') ||
        payeeLower.contains('supermarket') ||
        payeeLower.contains('mart') ||
        payeeLower.contains('store') ||
        payeeLower.contains('shopping') ||
        payeeLower.contains('myntra')) {
      category = 'Shopping';
    } else if (payeeLower.contains('uber') ||
        payeeLower.contains('ola') ||
        payeeLower.contains('fuel') ||
        payeeLower.contains('petrol')) {
      category = 'Transport';
    } else if (payeeLower.contains('bill') ||
        payeeLower.contains('recharge') ||
        payeeLower.contains('electricity')) {
      category = 'Bills & Utilities';
    } else if (payeeLower.contains('hospital') ||
        payeeLower.contains('pharmacy') ||
        payeeLower.contains('med')) {
      category = 'Health & Wellness';
    } else if (isIncome) {
      category = 'Salary';
    } else {
      category = 'General';
    }

    return ParsedSmsResult(
      amount: amount,
      isExpense: isExpense,
      paymentMethod: paymentMethod,
      bank: bank,
      payee: payee.isNotEmpty ? payee : bank,
      category: category,
      originalMessage: message,
    );
  }
}
