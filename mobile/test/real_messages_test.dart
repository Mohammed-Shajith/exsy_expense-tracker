import 'package:exsy/data/accounts/account_matching.dart';
import 'package:exsy/data/notifications/upi_credit_parser.dart';
import 'package:exsy/data/sms/bank_sms_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// Messages from Shajith's own phone that exsy failed to record in October
/// 2026, verbatim. Each must parse.
void main() {
  test("SBI's debit alert of 25 Oct (shown by the Messages app, never stored in the SMS inbox)", () {
    const sender = 'CP-SBIUPI-S';
    const body = 'Dear UPI user A/C X4321 debited by 130.00 on date 25Oct26 trf to I csk SHAWARMA '
        'Refno 250427875867 If not u? call-1800111109 for other services-18001234-SBI';

    final alert = BankSmsParser.parse(sender, body)!;
    expect(alert.amountPaise, 13000);
    expect(alert.direction, 'debit');
    expect(alert.payee, 'I csk SHAWARMA');
    expect(alert.reference, '250427875867');
    final account = AccountRef.fromSms(sender, body)!;
    expect('${account.bank} ${account.digits}', 'SBI 4321');
    expect(BankSmsParser.isSenderId(sender), isTrue);
  });

  for (final (title, paise, payer) in [
    ('Master K RAVI VARMA TEST paid you ₹70.00', 7000, 'Master K RAVI VARMA TEST'),
    ('Mr Rahul Verma paid you ₹40.00', 4000, 'Mr Rahul Verma'),
    ('Ms ANITA S paid you ₹10,000.00', 1000000, 'Ms ANITA S'),
  ]) {
    test('GPay: "$title"', () {
      final credit = UpiCreditParser.parse(title, 'Tap to view.')!;
      expect(credit.amountPaise, paise);
      expect(credit.payer, payer);
    });
  }

  test('an SBI alert with no name after "trf to" has no payee, not its reference', () {
    final alert = BankSmsParser.parse('CP-SBIUPI-S', 'Dear UPI user A/C X4321 debited by 45.00 on date 25Oct26 trf to Refno 250427875843')!;
    expect(alert.payee, isNull);
    expect(alert.reference, '250427875843');
  });
}
