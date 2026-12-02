import 'package:flutter_test/flutter_test.dart';

import 'package:exsy/data/sms/bank_sms_parser.dart';

void main() {
  group('BankSmsParser accepts', () {
    test('SBI UPI debit with no currency marker (real message)', () {
      final result = BankSmsParser.parse(
        'JD-SBIUPI-S',
        'Dear UPI user A/C X4321 debited by 189.00 on date 18Sep26 trf to MYJIO '
            'Refno 225627277385 If not u? call-1800111109 for other services-18001234-SBI',
      );

      expect(result, isNotNull);
      expect(result!.amountPaise, 18900);
      expect(result.direction, 'debit');
      expect(result.payee, 'MYJIO');
      expect(result.reference, '225627277385');
    });

    test('SBI UPI debit of a large amount', () {
      final result = BankSmsParser.parse(
        'TL-SBIUPI-S',
        'Dear UPI user A/C X4321 debited by 10000.00 on date 19Sep26 trf to SRI RAM '
            'Refno 252975918264 If not u? call-1800111109 for other services-18001234-SBI',
      );

      expect(result!.amountPaise, 1000000);
      expect(result.direction, 'debit');
      expect(result.payee, 'SRI RAM');
    });

    test('SBI UPI credit, account with no space and amount after "by"', () {
      final result = BankSmsParser.parse(
        'AD-SBIUPI-S',
        'Dear SBI UPI User, ur A/cX4321 credited by Rs10.00 on 16Sep26 transfer from '
            'ARJUN KUMAR R Ref No 252375918264 -SBI',
      );

      expect(result!.amountPaise, 1000);
      expect(result.direction, 'credit');
      expect(result.payee, 'ARJUN KUMAR R');
      expect(result.reference, '252375918264');
    });

    test('a credit that only says "by (Ref no ...)" has no payee rather than a wrong one', () {
      final result = BankSmsParser.parse(
        'AD-SBIUPI-S',
        'Dear SBI UPI User, ur A/cX4321 credited by Rs10.00 on 16Sep26 by (Ref no 252375918264)',
      );

      expect(result!.direction, 'credit');
      expect(result.payee, isNull);
    });

    test('HDFC debit picks the transaction amount, not the balance', () {
      final result = BankSmsParser.parse(
        'VM-HDFCBK-S',
        'Rs.500.00 debited from a/c **1234 on 18-09-26 to VPA swiggy@icici(UPI Ref No 123456789012). '
            'Avl bal: Rs 12,345.67',
      );

      expect(result!.amountPaise, 50000);
      expect(result.direction, 'debit');
      expect(result.payee, 'swiggy@icici');
      expect(result.reference, '123456789012');
    });

    test('ICICI debit that also mentions the merchant being "credited"', () {
      final result = BankSmsParser.parse(
        'AX-ICICIB-S',
        'ICICI Bank Acct XX123 debited for Rs 250.00 on 18-Sep-26; ZOMATO credited. UPI:252375918260.',
      );

      expect(result!.direction, 'debit');
      expect(result.amountPaise, 25000);
      expect(result.payee, 'ZOMATO');
    });

    test('Kotak "Sent" wording', () {
      final result = BankSmsParser.parse(
        'BZ-KOTAKB-S',
        'Sent Rs.1,250.50 from Kotak Bank AC X1234 to uber@axisbank on 18-09-26.UPI Ref 252375918243.',
      );

      expect(result!.amountPaise, 125050);
      expect(result.direction, 'debit');
      expect(result.payee, 'uber@axisbank');
    });

    test('card spend at a merchant', () {
      final result = BankSmsParser.parse(
        'VK-HDFCBK-T',
        'Rs 649.00 spent on HDFC Bank Card xx5678 at AMAZON on 2026-09-18:14:02:11.',
      );

      expect(result!.amountPaise, 64900);
      expect(result.direction, 'debit');
      expect(result.payee, 'AMAZON');
    });
  });

  group('BankSmsParser rejects', () {
    test('anything from a promotional (-P) sender', () {
      expect(
        BankSmsParser.parse('JD-JIOCPN-P', 'Dear User, A/C X4321 credited with Rs 50 cashback!'),
        isNull,
      );
    });

    test("the merchant's own confirmation of the same payment (real message)", () {
      expect(
        BankSmsParser.parse('JG-JioPay-S', 'வெற்றிகரமாக ரீசார்ஜ் செய்யப்பட்டது! திட்டத்தின் பெயர் : 189.00'),
        isNull,
      );
    });

    test('offers and cashback promos that name no account', () {
      expect(
        BankSmsParser.parse('AD-PHONPE-S', 'You have received a cashback of Rs 25! Pay bills now and win up to Rs 500.'),
        isNull,
      );
    });

    test('OTPs, even with a masked card and an amount', () {
      expect(
        BankSmsParser.parse(
          'VM-HDFCBK-T',
          'OTP for txn of Rs 500.00 at AMAZON on card XX5678 is 482913. Amount will be debited on approval.',
        ),
        isNull,
      );
    });

    test('autopay reminders for a future debit', () {
      expect(
        BankSmsParser.parse('AD-SBIUPI-S', 'Rs 199 will be debited from A/C X4321 on 20Sep26 for NETFLIX mandate.'),
        isNull,
      );
    });

    test('failed transactions', () {
      expect(
        BankSmsParser.parse('JD-SBIUPI-S', 'Your UPI txn of Rs 300 from A/C X4321 to MYJIO has failed. Refno 225627277300'),
        isNull,
      );
    });
  });
}
