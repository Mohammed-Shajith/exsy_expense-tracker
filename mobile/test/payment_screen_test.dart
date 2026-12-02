import 'package:exsy/data/capture/payment_screen.dart';
import 'package:exsy/data/sms/bank_sms_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test("GPay's success screen of 25 Oct, as its lines read", () {
    final screen = PaymentScreen.parse(
      '₹2\nPaid to\nVikram S\nBanking name: Vikram S\n25 October 2026, 11:01 pm\nPOWERED BY UPI',
    )!;
    expect(screen.amountPaise, 200);
    expect(screen.payee, 'Vikram S');
    expect(screen.paidAt, DateTime(2026, 10, 25, 23, 1));
    expect(screen.reference, isNull);
  });

  test('payee on the same line, a reference, and cashback below are handled', () {
    final screen = PaymentScreen.parse(
      '₹1,250.50\nPaid to SRI GANESH TEA STALL\n3 Nov 2026, 9:05 am\nUPI transaction ID: 250427875867\nYou won ₹5 cashback',
    )!;
    expect(screen.amountPaise, 125050);
    expect(screen.payee, 'SRI GANESH TEA STALL');
    expect(screen.paidAt, DateTime(2026, 11, 3, 9, 5));
    expect(screen.reference, '250427875867');
    expect(screen.identity, '250427875867');
  });

  test('screens that are not a completed payment are ignored', () {
    expect(PaymentScreen.parse('Pay Vikram S\n₹2\nProceed to pay'), isNull);
    expect(PaymentScreen.parse('Paid to\nVikram S'), isNull);
  });

  test("GPay's success screen exactly as accessibility read it on 25 Oct, 11:19 pm", () {
    // From uiautomator on Shajith's phone: doubled space in the name, a
    // narrow no-break space before "pm", and the buttons below.
    final screen = PaymentScreen.parse(
      '₹1\nPaid to\nVikram  S\nBanking name: Vikram  S\n25 October 2026, 11:19\u202fpm\nShare screenshot\nSee details\nDone',
    )!;
    expect(screen.amountPaise, 100);
    expect(screen.payee, 'Vikram S');
    expect(screen.paidAt, DateTime(2026, 10, 25, 23, 19));
  });

  // As exsy's reader keeps them on Shajith's phone, 25 Oct 2026.
  const pin = 'Logo\nState Bank of India\nBank Name\nMasked Account Number\nClose\nPay ₹2.00\nTo Vikram  S\n'
      'Enter your PIN\nNever enter your UPI PIN to receive money\nPay';
  const chat = 'Payment to Vikram\n₹300\nPaid • 27 Sept\nPayment to Vikram\n₹2\nPaid • 11:01\u202fpm\n'
      'Payment to you\n₹2\nPaid • 11:03 pm';

  test("GPay's PIN screen gives the amount, the payee and the paying bank", () {
    final screen = PinScreen.parse(pin)!;
    expect(screen.amountPaise, 200);
    expect(screen.payee, 'Vikram S');
    expect(screen.bank, 'State Bank of India');
    expect(BankSmsParser.bankFromFullName(screen.bank), 'SBI');
    expect(BankSmsParser.bankFromFullName('Bank of India'), 'Bank of India');
  });

  test("GPay's chat gives today's payments with their times, not money received", () {
    final payments = ChatPayment.parseAll(chat, seenAt: DateTime(2026, 10, 25, 23, 15));
    expect([for (final p in payments) '${p.payee} ${p.amountPaise} ${p.status} ${p.at}'], [
      'Vikram 30000 paid null',
      'Vikram 200 paid ${DateTime(2026, 10, 25, 23, 1)}',
    ]);
    expect(samePayee('Vikram', 'Vikram S'), isTrue);
    expect(samePayee('Vikram', 'Ravi K'), isFalse);
  });

  test("GPay's failure screen", () {
    final failed = FailedPaymentScreen.parse(
      'Paying Vikram S\nBanking name: Vikram S\nUPI ID: vikram.s@oksbi\n₹2.00\nAdd note\n'
      'Your money has not been debited\nYou\'ve exceeded the bank limit for this payment. Retry with a smaller amount.\nRetry\nDismiss',
    )!;
    expect(failed.amountPaise, 200);
    expect(failed.payee, 'Vikram S');
    expect(PinScreen.parse('Pay ₹2.00\nTo Vikram S'), isNull);
  });

  test("GPay's history list, as exsy keeps it", () {
    // Kept lines from Shajith's phone, 25 Oct 2026, 11:54 pm.
    const kept = '2026\nOctober\nVikram Bose\n₹1 debited\n25 October\nBigsave Supermarket\n₹106 debited\n25 October\n'
        'MYJIO\n₹49 debited\n14 October\nKING INTERNET\n₹10\n7 October\nFailed\nANITA S\n₹10,000 credited\n5 October';
    final entries = HistoryEntry.parseAll(kept, seenAt: DateTime(2026, 10, 25, 23, 54));
    expect([for (final e in entries) '${e.payee} ${e.amountPaise} ${e.direction} ${e.date}'], [
      'Vikram Bose 100 debit ${DateTime(2026, 10, 25)}',
      'Bigsave Supermarket 10600 debit ${DateTime(2026, 10, 25)}',
      'MYJIO 4900 debit ${DateTime(2026, 10, 14)}',
      'ANITA S 1000000 credit ${DateTime(2026, 10, 5)}',
    ]);
  });

  test("a history screen scrolled past its year heading still dates entries this year, never in the future", () {
    final entries = HistoryEntry.parseAll('RAHMAN BAKERY\n₹145 debited\n2 October\nX\n₹5 debited\n30 December',
        seenAt: DateTime(2026, 10, 25, 23, 55));
    expect(entries.map((e) => e.date), [DateTime(2026, 10, 2), DateTime(2025, 12, 30)]);
  });

  test("a payment's details, as exsy keeps them", () {
    final details = PaymentDetails.parse(
      'To Bigsave Supermarket\n₹106\nCompleted\n25 Oct 2026, 9:56 pm\nState Bank of India ending with 4 3 2 1\n'
      '25 Oct 2026, 9:56 pm\n₹106 was debited\n₹106 sent to Bigsave Supermarket\nUPI transaction ID\n2 5 0 4 1 2 8 7 1 6 4 2',
    )!;
    expect(details.amountPaise, 10600);
    expect(details.direction, 'debit');
    expect(details.payee, 'Bigsave Supermarket');
    expect(details.at, DateTime(2026, 10, 25, 21, 56));
    expect(details.bank, 'State Bank of India');
    expect(details.accountDigits, '4321');
    expect(details.reference, '250412871642');
    expect(PaymentDetails.parse('To KING INTERNET\n₹10\nFailed\n7 Oct 2026, 7:19 pm'), isNull);
  });
}
