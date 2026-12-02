import 'package:flutter_test/flutter_test.dart';

import 'package:exsy/data/notifications/upi_credit_parser.dart';

void main() {
  group('UpiCreditParser accepts', () {
    test('GPay "paid you" (real notification)', () {
      final result = UpiCreditParser.parse('Mr Dinesh paid you ₹250.00', 'Tap to view.');

      expect(result!.amountPaise, 25000);
      expect(result.payer, 'Mr Dinesh');
    });

    test('GPay "paid you" with a paid-via footer (real notification)', () {
      final result = UpiCreditParser.parse('ARJUN KUMAR R paid you ₹10.00', 'Paid via Navi UPI');

      expect(result!.amountPaise, 1000);
      expect(result.payer, 'ARJUN KUMAR R');
    });

    test('"Received ₹X from" wording', () {
      final result = UpiCreditParser.parse('PhonePe', 'Received ₹1,500 from RAVI KUMAR in your SBI account');

      expect(result!.amountPaise, 150000);
      expect(result.payer, 'RAVI KUMAR');
    });

    test('"You have received" wording with Rs.', () {
      final result = UpiCreditParser.parse('Paytm', 'You have received Rs. 99.50 from Priya.');

      expect(result!.amountPaise, 9950);
      expect(result.payer, 'Priya');
    });

    test('"Money received!" with the amount after the exclamation', () {
      final result = UpiCreditParser.parse('Money received!', '₹300 from divya.s@okaxis');

      expect(result!.amountPaise, 30000);
      expect(result.payer, 'divya.s@okaxis');
    });

    test('amount-first "credited to your account" wording', () {
      final result = UpiCreditParser.parse('BHIM', '₹75.00 credited to your account from Anil');

      expect(result!.amountPaise, 7500);
      expect(result.payer, 'Anil');
    });
  });

  group('UpiCreditParser rejects the promos that were recorded as spending (real notifications)', () {
    const promos = [
      ('SHAJITH, low EMI loans for no stress 🏖', 'EMIs from ₹1000 for personal loans on Google Pay'),
      ('SHAJITH, an affordable EMI plan for you!', 'From ₹1,000 per month. Check your loan offer'),
      ('Earn flat ₹21 cashback 💰', "On your kid's first Pocket Money payment"),
      ('Pay safely in crowds', 'Use fingerprint or face ID to pay up to ₹10,000. Set up now'),
      ('Up to ₹40,00,000 ready for you 🚀', 'Your loan offer has a low interest rate & quick approval. Check now'),
      ('Easy EMI plan for you ⚡', 'From ₹1,000 per month! Tap to explore your personal loan offer on Google Pay'),
    ];

    for (final (title, text) in promos) {
      test(title, () => expect(UpiCreditParser.parse(title, text), isNull));
    }
  });

  group('UpiCreditParser rejects things that mention money but are not received money', () {
    test('an outgoing payment', () {
      expect(UpiCreditParser.parse('Google Pay', '₹327.00 paid to Test Merchant using HDFC Bank'), isNull);
    });

    test("a merchant confirming the user's own payment", () {
      expect(UpiCreditParser.parse('Jio', 'Payment of ₹189 received by MYJIO. Your plan is active.'), isNull);
    });

    test('a collect request', () {
      expect(UpiCreditParser.parse('PhonePe', 'Ravi has requested ₹250 from you'), isNull);
    });

    test('cashback "received"', () {
      expect(UpiCreditParser.parse('Paytm', 'You have received ₹25 cashback!'), isNull);
    });

    test('a pending incoming payment', () {
      expect(UpiCreditParser.parse('BHIM', '₹500 from Anil is pending'), isNull);
    });
  });
}
