import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/features/transactions/transaction_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LocalTransaction tx(String? merchant, {String direction = 'debit', String source = 'upi_screen'}) =>
      LocalTransaction(
        clientId: merchant ?? '-',
        amountPaise: 100,
        direction: direction,
        merchant: merchant,
        source: source,
        occurredAt: DateTime(2026, 10, 30),
        createdAt: DateTime(2026, 10, 30),
        synced: false,
      );

  // Names as they reached Shajith's phone in October 2026.
  test('shops and services are merchants', () {
    for (final name in [
      'Corner store',
      'SHARMA AQUA INDUSTRY',
      'SRI LAKSHMI MAKEOVERS',
      'METROPOLITAN TRANSPORT CORPORATION CHENNAI',
      'SRM IST 5',
      'SVS PG SERVICES',
      'l csk SHAWARMA',
      'Bigsave Supermarket',
      'RAHMAN BAKERY',
      'Google Cloud',
      'Jio Prepaid',
      'KING INTERNET',
    ]) {
      expect(partyLabel(tx(name)), 'Merchant', reason: name);
    }
  });

  test('people paid are receivers; people who paid are payers', () {
    for (final name in ['Vikram S', 'Mr Kumar P', 'Imran T', 'HARSH GUPTA', 'ARJUNKUMARR', 'INDIRA']) {
      expect(partyLabel(tx(name)), 'Receiver', reason: name);
    }
    for (final name in ['Mr Anand Prasad', 'Ms ANITA S', 'Vikram S']) {
      expect(partyLabel(tx(name, direction: 'credit')), 'Payer', reason: name);
    }
    expect(partyLabel(tx('Google Cloud', direction: 'credit')), 'Merchant');
  });

  test("a captured name is kept as recorded; one exsy couldn't capture, or typed in, can change", () {
    expect(canEditName(tx('Corner store')), isFalse);
    expect(canEditName(tx('Mr Kumar P', source: 'bank_sms')), isFalse);
    expect(canEditName(tx(null, source: 'bank_sms')), isTrue);
    expect(canEditName(tx('Tea', source: 'manual')), isTrue);
  });
}
