class ParsedBankSms {
  ParsedBankSms({
    required this.amountPaise,
    required this.direction,
    this.payee,
    this.reference,
  });

  final int amountPaise;
  final String direction; // 'debit' or 'credit'
  final String? payee;

  /// The UPI/bank reference number when the SMS carries one - the same
  /// payment can arrive twice (e.g. SBI sends it from both JD-SBIUPI-S and
  /// TL-SBIUPI-S), and this is what lets those collapse into one row.
  final String? reference;
}

/// Parses bank transaction alert SMS (e.g. SBI's "Dear UPI user A/C X4321
/// debited by 189.00 on date 18Sep26 trf to MYJIO Refno 225627277385").
///
/// Everything saves automatically with no confirm step, so this errs hard
/// toward rejecting: a message only counts when it names the user's own
/// masked account or card, uses a completed debit/credit verb, and has an
/// amount tied to that verb or to a currency marker. Anything that merely
/// mentions money - cashback offers, recharge confirmations from the
/// merchant, OTPs, autopay reminders, failed payments - is rejected.
class BankSmsParser {
  BankSmsParser._();

  // TRAI's sender-ID suffixes: -P promotional, -S service, -T transactional,
  // -G government. Bank alerts come as -S/-T (or legacy IDs with no suffix).
  static final _promotionalSender = RegExp(r'-P$', caseSensitive: false);

  // The user's own masked account/card - "A/C X4321", "A/cX4321" (SBI
  // credits have no space), "a/c **1234", "Acct XX123", "Card XX1234",
  // and IOB's "a/c no. XXXXX42", which shows only two digits. The visible
  // digits are captured for showing which account it was. Masks with no
  // "a/c" or "card" before them need three digits.
  static final _maskedAccount = RegExp(
    r'(?:a\/c|\bacct|\baccount|\bcard|\bac\b)\s*(?:no\.?\s*)?[x*]+\s*(\d{2,6})|(?<![a-z0-9])[x*]{2,}(\d{3,6})\b',
    caseSensitive: false,
  );

  // Header fragments of bank sender IDs, most specific first.
  static const _bankHeaders = {
    'SBI': 'SBI',
    'HDFC': 'HDFC',
    'ICICI': 'ICICI',
    'AXIS': 'Axis',
    'KOTAK': 'Kotak',
    'IDFC': 'IDFC First',
    'INDUS': 'IndusInd',
    'YESB': 'Yes Bank',
    'PNB': 'PNB',
    'BOB': 'Bank of Baroda',
    'BOI': 'Bank of India',
    'CANBNK': 'Canara',
    'UNION': 'Union Bank',
    'IOB': 'IOB',
    'FEDBNK': 'Federal',
    'AUBANK': 'AU Bank',
  };

  // Full names as UPI apps show them, to [bankName]'s names; longer names
  // first, so "State Bank of India" isn't read as "Bank of India".
  static const _fullNames = {
    'state bank of india': 'SBI',
    'union bank of india': 'Union Bank',
    'indian overseas bank': 'IOB',
    'punjab national bank': 'PNB',
    'kotak mahindra bank': 'Kotak',
    'au small finance bank': 'AU Bank',
    'idfc first bank': 'IDFC First',
    'bank of baroda': 'Bank of Baroda',
    'bank of india': 'Bank of India',
    'indusind bank': 'IndusInd',
    'federal bank': 'Federal',
    'canara bank': 'Canara',
    'hdfc bank': 'HDFC',
    'icici bank': 'ICICI',
    'axis bank': 'Axis',
    'yes bank': 'Yes Bank',
  };

  /// A bank's name as a UPI app writes it - in full on a PIN screen ("State
  /// Bank of India"), in capitals in an alert ("INDIAN OVERSEAS BANK"), or
  /// short ("SBI") - in [bankName]'s terms ("SBI"); null if unknown.
  static String? bankFromFullName(String? name) {
    if (name == null) return null;
    final lower = name.toLowerCase();
    for (final entry in _fullNames.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    final short = lower.replaceFirst(RegExp(r'\s+bank$'), '').trim();
    for (final bank in _bankHeaders.values) {
      if (bank.toLowerCase() == short) return bank;
    }
    return null;
  }

  /// Banks exsy knows by their sender IDs, as [bankName] names them - the
  /// choices when an account is added by hand, so it matches its alerts.
  static Iterable<String> get knownBanks => _bankHeaders.values;

  // "JD-SBIUPI-S", "VM-HDFCBK", "SBIUPI": an optional operator prefix, a
  // six-character uppercase header with at least one letter, an optional
  // type suffix - TRAI's format, and the Android side's. A phone number, or
  // a contact or display name ("Ravi", which anyone can set for their own
  // number), is not one.
  static final _senderId = RegExp(
    r'^(?:[A-Z]{2}-)?(?=[A-Z0-9]*[A-Z])[A-Z0-9]{6}(?:-[A-Z])?$',
  );

  /// Whether [sender] is a business sender ID - the only kind banks send
  /// alerts from.
  static bool isSenderId(String sender) => _senderId.hasMatch(sender.trim());

  /// The visible digits of the masked account an alert is about - "4321"
  /// for "A/C X4321".
  static String? accountSuffix(String body) {
    final match = _maskedAccount.firstMatch(body);
    return match?.group(1) ?? match?.group(2);
  }

  /// Bank name from an alert's sender ID: "JD-SBIUPI-S" is "SBI". Sender
  /// IDs are an operator prefix, a six-letter header and a type suffix;
  /// an unknown header is returned as is.
  static String bankName(String sender) {
    final parts = sender.trim().toUpperCase().split('-');
    final header = parts.length > 1 ? parts[1] : parts.first;
    for (final entry in _bankHeaders.entries) {
      if (header.contains(entry.key)) return entry.value;
    }
    return header;
  }

  static final _debitVerb = RegExp(
    r'\b(debited|sent|spent|withdrawn)\b',
    caseSensitive: false,
  );
  static final _creditVerb = RegExp(
    r'\b(credited|received|deposited)\b',
    caseSensitive: false,
  );

  static final _rejectMarkers = RegExp(
    r'\bOTP\b|one[- ]time password|\b(?:will|to) be (?:debited|credited)\b'
    r'|\b(?:failed|declined|unsuccessful)\b',
    caseSensitive: false,
  );

  static const _amountNumber = r'([\d,]+(?:\.\d{1,2})?)';

  // "debited by 189.00", "credited with 500", "spent 250.00" - SBI and
  // others often omit any currency marker, so the verb is the anchor.
  static final _amountAfterVerb = RegExp(
    r'\b(?:debited|credited|sent|received|spent|withdrawn|deposited)\s+(?:by|for|with|of)?\s*'
    r'(?:₹|rs\.?|inr)?\s*'
    '$_amountNumber',
    caseSensitive: false,
  );

  static final _currencyAmount = RegExp(
    r'(?:₹|rs\.?|inr)\s*'
    '$_amountNumber',
    caseSensitive: false,
  );

  // Stops a currency-marked amount being the available balance or a limit
  // instead of the transaction ("... Avl Bal Rs 12,345.67").
  static final _balanceBefore = RegExp(
    r'(?:bal(?:ance)?|limit)[\s:.]*$',
    caseSensitive: false,
  );

  static const _payeeStop =
      r'(?=\s+(?:ref(?:no)?|upi|on|via|avl|if|not)\b|[.(,;]|$)';

  static final _debitPayee = RegExp(
    r'\b(?:trf\s+to|to\s+vpa|to|at)\s+([A-Za-z0-9@._\- ]{2,40}?)' + _payeeStop,
    caseSensitive: false,
  );

  // "by" only when it isn't followed by the amount ("credited by Rs10.00")
  // or a bracketed reference ("by (Ref no ...)").
  static final _creditPayee = RegExp(
    r'\b(?:transfer\s+from|from\s+vpa|from|by)\s+(?!(?:rs\.?|inr|₹)?\s*[\d(])([A-Za-z0-9@._\- ]{2,40}?)' +
        _payeeStop,
    caseSensitive: false,
  );

  // ICICI names the payee after the debit: "...debited for Rs 500.00 on
  // 18-Sep-26; SWIGGY credited."
  static final _payeeCredited = RegExp(
    r';\s*([A-Za-z0-9@._\- ]{2,40}?)\s+credited\b',
    caseSensitive: false,
  );

  // IOB labels it: "Your a/c XXXXX42 debited for payee Raj S for Rs. 80.00".
  static final _labelledPayee = RegExp(
    r'\bfor\s+payee\s+([A-Za-z0-9@._\- ]{2,40}?)(?=\s+(?:for|on|ref)\b|[.(,;]|$)',
    caseSensitive: false,
  );

  // IOB follows the payer's name with their UPI ID: "from R KUMAR-rkumar01@okicici".
  static final _upiIdAfterName = RegExp(r'^(.+?)-[\w.\-]*@[\w.]+$');

  static final _labelledReference = RegExp(
    r'\b(?:ref(?:erence)?\s*(?:no|number)?|refno|rrn|upi(?:\s*ref(?:\s*no)?)?)[\s.:#/-]*(\d{9,18})\b',
    caseSensitive: false,
  );

  // UPI reference numbers (RRNs) are always 12 digits; phone numbers in
  // these messages are 10, and account numbers are masked.
  static final _bareRrn = RegExp(r'\b(\d{12})\b');

  static ParsedBankSms? parse(String sender, String body) {
    if (_promotionalSender.hasMatch(sender.trim())) return null;
    if (_rejectMarkers.hasMatch(body)) return null;
    if (!_maskedAccount.hasMatch(body)) return null;

    final debit = _debitVerb.firstMatch(body);
    final credit = _creditVerb.firstMatch(body);
    if (debit == null && credit == null) return null;
    // Whichever verb comes first describes the user's account - ICICI's
    // debit alerts also say the merchant was "credited" later on.
    final isDebit =
        credit == null || (debit != null && debit.start < credit.start);
    final direction = isDebit ? 'debit' : 'credit';

    final amount = _extractAmount(body);
    if (amount == null || amount <= 0) return null;

    return ParsedBankSms(
      amountPaise: (amount * 100).round(),
      direction: direction,
      payee: _extractPayee(body, isDebit: isDebit),
      reference:
          (_labelledReference.firstMatch(body) ?? _bareRrn.firstMatch(body))
              ?.group(1),
    );
  }

  static double? _extractAmount(String body) {
    final afterVerb = _amountAfterVerb.firstMatch(body);
    if (afterVerb != null) return _toDouble(afterVerb.group(1)!);

    for (final match in _currencyAmount.allMatches(body)) {
      if (_balanceBefore.hasMatch(body.substring(0, match.start))) continue;
      return _toDouble(match.group(1)!);
    }
    return null;
  }

  static double? _toDouble(String raw) =>
      double.tryParse(raw.replaceAll(',', ''));

  static String? _extractPayee(String body, {required bool isDebit}) {
    final match = isDebit
        ? (_labelledPayee.firstMatch(body) ??
              _debitPayee.firstMatch(body) ??
              _payeeCredited.firstMatch(body))
        : _creditPayee.firstMatch(body);
    var payee = match?.group(1)?.trim();
    if (payee != null)
      payee = _upiIdAfterName.firstMatch(payee)?.group(1)?.trim() ?? payee;
    if (payee == null || payee.isEmpty) return null;
    // A masked account or a bare number isn't a name, and neither is the
    // reference that follows when the bank left the name out ("trf to
    // Refno 6298...").
    if (RegExp(r'^[x*]*\d+$', caseSensitive: false).hasMatch(payee))
      return null;
    if (RegExp(
      r'^(?:ref(?:no)?|upi|avl|on|via)\b',
      caseSensitive: false,
    ).hasMatch(payee))
      return null;
    return payee;
  }
}
