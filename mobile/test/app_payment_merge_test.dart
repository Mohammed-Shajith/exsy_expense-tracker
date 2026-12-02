import 'package:drift/native.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/transactions/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late TransactionRepository repository;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repository = TransactionRepository(db: db);
  });
  tearDown(() => db.close());

  Future<bool> bankSms({
    required int amountPaise,
    required DateTime at,
    required String reference,
    String sender = 'JD-SBIUPI-S',
  }) {
    return repository.addBankSmsTransactionIfNew(
      amountPaise: amountPaise,
      direction: 'debit',
      dedupeKey: 'debit:$reference',
      merchant: 'SRI GANESH TEA',
      occurredAt: at,
      rawText: '$sender\nDear UPI user A/C X4321 debited by ${amountPaise / 100} trf to SRI GANESH TEA Refno $reference',
    );
  }

  /// A shop payment recorded from GPay's screens, as 1.1 does.
  Future<DateTime> paidInGPay({int amountPaise = 2000, String identity = 'attempt:1'}) async {
    final at = DateTime(2026, 10, 30, 21, 16);
    await repository.addScreenPaymentIfNew(
      amountPaise: amountPaise,
      payee: 'Sri Ganesh Tea Stall',
      occurredAt: at,
      identity: identity,
      rawText: 'Paid to Sri Ganesh Tea Stall in GPay - confirmed by the app\'s success screen',
    );
    return at;
  }

  test("the bank SMS for a payment recorded from GPay merges into it", () async {
    final paidAt = await paidInGPay();

    // SBI's alert, then the same alert again from its second sender ID.
    expect(await bankSms(amountPaise: 2000, at: paidAt.add(const Duration(seconds: 40)), reference: '256933333337'), isFalse);
    expect(
      await bankSms(
        amountPaise: 2000,
        at: paidAt.add(const Duration(seconds: 45)),
        reference: '256933333337',
        sender: 'TL-SBIUPI-S',
      ),
      isFalse,
    );

    final rows = await db.allTransactionsOnce();
    expect(rows, hasLength(1));
    expect(rows.single.source, 'upi_screen');
    expect(rows.single.merchant, 'Sri Ganesh Tea Stall');
    expect(rows.single.rawText, contains('Refno 256933333337'));
  });

  test('a second same-amount payment made elsewhere is still recorded', () async {
    final paidAt = await paidInGPay();

    await bankSms(amountPaise: 2000, at: paidAt.add(const Duration(minutes: 1)), reference: '256933333337');
    expect(await bankSms(amountPaise: 2000, at: paidAt.add(const Duration(minutes: 5)), reference: '256933333335'), isTrue);

    final sources = [for (final t in await db.allTransactionsOnce()) t.source]..sort();
    expect(sources, ['bank_sms', 'upi_screen']);
  });

  test('bank SMS far from any GPay payment are recorded as usual', () async {
    final paidAt = await paidInGPay();

    expect(await bankSms(amountPaise: 2000, at: paidAt.add(const Duration(hours: 3)), reference: '256933333339'), isTrue);
    expect(await bankSms(amountPaise: 2500, at: paidAt, reference: '256933333331'), isTrue);
  });
}
