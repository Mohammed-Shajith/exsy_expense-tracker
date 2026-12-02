import 'package:flutter_test/flutter_test.dart';

import 'package:exsy/data/sms/bank_sms_parser.dart';
import 'package:exsy/data/sms/sms_capture.dart';

String keyFor(String sender, String body) => SmsCapture.dedupeKey(BankSmsParser.parse(sender, body)!, body);

void main() {
  group('SmsCapture.dedupeKey', () {
    test('the same alert from two SBI sender IDs is one transaction', () {
      const body = 'Dear UPI user A/C X4321 debited by 10000.00 on date 19Sep26 trf to SRI RAM '
          'Refno 252975918264 If not u? call-1800111109 for other services-18001234-SBI';

      expect(keyFor('JD-SBIUPI-S', body), keyFor('TL-SBIUPI-S', body));
    });

    test('different payments get different keys', () {
      expect(
        keyFor('JD-SBIUPI-S', 'Dear UPI user A/C X4321 debited by 50.00 on date 19Sep26 trf to A Refno 252975918264'),
        isNot(keyFor('JD-SBIUPI-S', 'Dear UPI user A/C X4321 debited by 50.00 on date 19Sep26 trf to A Refno 252975918260')),
      );
    });

    test("a transfer between the user's own accounts keeps both the debit and the credit", () {
      final debit = keyFor('JD-SBIUPI-S', 'Dear UPI user A/C X4321 debited by 500.00 on date 19Sep26 trf to SELF Refno 252975918264');
      final credit = keyFor('VM-HDFCBK-S', 'Rs.500.00 credited to a/c **9876 from VPA self@sbi (UPI Ref No 252975918264)');

      expect(debit, isNot(credit));
    });

    test('messages without a reference fall back to their text, ignoring spacing', () {
      expect(
        keyFor('VK-HDFCBK-T', 'Rs 649.00 spent on HDFC Bank Card xx5678 at AMAZON on 2026-09-18:14:02:11.'),
        keyFor('VK-HDFCBK-T', 'Rs 649.00  spent on HDFC Bank Card xx5678 at AMAZON on 2026-09-18:14:02:11. '),
      );
    });
  });
}
