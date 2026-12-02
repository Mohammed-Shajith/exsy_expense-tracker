import 'package:flutter_test/flutter_test.dart';

import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/transactions/credit_dedupe.dart';

LocalTransaction credit({required String source, String? merchant}) {
  return LocalTransaction(
    clientId: 'existing',
    amountPaise: 25000,
    direction: 'credit',
    merchant: merchant,
    source: source,
    occurredAt: DateTime(2026, 9, 28),
    createdAt: DateTime(2026, 9, 28),
    synced: false,
  );
}

void main() {
  group('CreditDedupe.isSameCredit', () {
    test('a bank SMS credit and a UPI app notification for it are one payment, whatever the names', () {
      expect(
        CreditDedupe.isSameCredit(
          existing: credit(source: 'bank_sms', merchant: 'dinesh@okaxis'),
          candidateSource: 'android_notification',
          payer: 'Mr Dinesh',
        ),
        isTrue,
      );
    });

    test('a re-posted notification from the same payer is one payment', () {
      expect(
        CreditDedupe.isSameCredit(
          existing: credit(source: 'android_notification', merchant: 'Mr Dinesh'),
          candidateSource: 'android_notification',
          payer: 'DINESH',
        ),
        isTrue,
      );
    });

    test('two friends sending the same amount are two payments', () {
      expect(
        CreditDedupe.isSameCredit(
          existing: credit(source: 'android_notification', merchant: 'Ravi'),
          candidateSource: 'android_notification',
          payer: 'Priya',
        ),
        isFalse,
      );
    });

    test('two bank SMS are left to their reference numbers', () {
      expect(
        CreditDedupe.isSameCredit(existing: credit(source: 'bank_sms'), candidateSource: 'bank_sms'),
        isFalse,
      );
    });

    test('manual entries are never treated as duplicates', () {
      expect(
        CreditDedupe.isSameCredit(existing: credit(source: 'manual'), candidateSource: 'android_notification'),
        isFalse,
      );
    });
  });
}
