import '../sms/bank_sms_parser.dart';

class ParsedUpiCredit {
  ParsedUpiCredit({
    required this.amountPaise,
    this.payer,
    this.bank,
    this.accountDigits,
  });

  final int amountPaise;
  final String? payer;

  /// The bank the money landed in, when the alert names it - BHIM's "in your
  /// INDIAN OVERSEAS BANK account(XX7742)" is IOB, Navi's "Deposited in your
  /// Indian Overseas Bank account" too - in [BankSmsParser.bankName]'s terms.
  final String? bank;

  /// That account's visible digits, when shown ("7742").
  final String? accountDigits;
}

/// Recognises "money received" notifications from UPI apps - GPay's
/// "Mr Dinesh paid you ₹250.00", PhonePe/Paytm/BHIM-style "Received ₹250
/// from Ravi", and "₹250 credited to your account from Ravi".
///
/// Only credits: debits come from bank SMS, which every UPI payment
/// triggers regardless of app, while these same apps flood notifications
/// with loan, EMI and cashback promos that mention amounts. So this only
/// matches the specific shapes a received payment is phrased in, and
/// rejects anything with promo, request or pending wording outright.
class UpiCreditParser {
  UpiCreditParser._();

  static const _amount = r'(?:₹|rs\.?|inr)\s*([\d,]+(?:\.\d{1,2})?)';

  // "Mr Dinesh paid you ₹250.00", "Ravi sent you ₹100"
  static final _paidYou = RegExp(
    r'\b(?:paid|sent)\s+you\s*' + _amount,
    caseSensitive: false,
  );

  // "Received ₹250 from Ravi", "You have received ₹250", "Money received! ₹250"
  static final _receivedAmount = RegExp(
    r'\breceived\b[\s!:.,-]*' + _amount,
    caseSensitive: false,
  );

  // "₹250 received from Ravi", "₹250 has been credited to your account" -
  // but not "₹189 received by MYJIO", which is a merchant confirming the
  // user's own payment.
  static final _amountReceived = RegExp(
    _amount + r'\s+(?:has\s+been\s+|was\s+)?(?:received|credited)\b(?!\s+by\b)',
    caseSensitive: false,
  );

  static final _reject = RegExp(
    r'cashback|reward|scratch|coupon|voucher|\boffers?\b|\bwin\b|\bwon\b|winner|\bearn|bonus|points'
    r'|\bloans?\b|\bemis?\b|credit limit|pre-?approved|\bup\s*to\b|\bflat\b|\bclaim'
    r'|request|pending|failed|declined|received by',
    caseSensitive: false,
  );

  // Named before the verb ("ARJUN KUMAR R paid you ₹10.00") - matched per
  // field, since the title is often just the app name and a lazy capture
  // over title+text would swallow it into the name.
  static final _actorPayer = RegExp(
    r'([A-Za-z][\w .&\-]{1,40}?)\s+(?:paid|sent)\s+you\b',
    caseSensitive: false,
  );

  // Punctuation only ends the name at a sentence break, so a UPI ID like
  // "ravi.kumar@okaxis" isn't cut off at its first dot.
  static final _fromPayer = RegExp(
    r'\bfrom\s+([A-Za-z][\w .@&\-]{1,40}?)(?=\s+(?:in|into|to|on|via|using)\b|[.,!](?:\s|$)|$)',
    caseSensitive: false,
  );

  // "in your INDIAN OVERSEAS BANK account(XX7742)", "to your HDFC Bank
  // A/c XX1234", "Deposited in your Indian Overseas Bank account".
  static final _intoAccount = RegExp(
    r'\b(?:in|into|to)\s+(?:your\s+)?([A-Za-z][A-Za-z .&]{1,40}?)\s*(?:a\/c|account|acct)\b'
    r'(?:\s*(?:no\.?)?\s*\(?\s*[x*]+\s*(\d{2,6}))?',
    caseSensitive: false,
  );

  static ParsedUpiCredit? parse(String title, String text) {
    final combined = '$title $text';
    if (_reject.hasMatch(combined)) return null;

    final match =
        _paidYou.firstMatch(combined) ??
        _receivedAmount.firstMatch(combined) ??
        _amountReceived.firstMatch(combined);
    if (match == null) return null;

    final amount = double.tryParse(match.group(1)!.replaceAll(',', ''));
    if (amount == null || amount <= 0) return null;

    final payer =
        (_actorPayer.firstMatch(title) ??
                _actorPayer.firstMatch(text) ??
                _fromPayer.firstMatch(combined))
            ?.group(1)
            ?.trim();

    final into = _intoAccount.firstMatch(combined);
    final bank = BankSmsParser.bankFromFullName(into?.group(1));

    return ParsedUpiCredit(
      amountPaise: (amount * 100).round(),
      payer: (payer == null || payer.isEmpty) ? null : payer,
      bank: bank,
      accountDigits: bank == null ? null : into?.group(2),
    );
  }
}
