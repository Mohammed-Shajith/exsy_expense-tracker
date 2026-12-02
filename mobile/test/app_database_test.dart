import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:exsy/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> insertSyncedDebit(String clientId) {
    final at = DateTime(2026, 9, 28, 10);
    return db.upsertTransaction(LocalTransactionsCompanion.insert(
      clientId: clientId,
      amountPaise: 18900,
      direction: 'debit',
      source: 'bank_sms',
      occurredAt: at,
      createdAt: at,
      synced: const Value(true),
    ));
  }

  test('updateTransaction changes only the given fields of that row', () async {
    await insertSyncedDebit('a');
    await insertSyncedDebit('b');

    await db.updateTransaction(
      'a',
      const LocalTransactionsCompanion(
        merchant: Value('MYJIO'),
        categoryId: Value('bills'),
        synced: Value(false),
      ),
    );

    final rows = {for (final r in await db.allTransactionsOnce()) r.clientId: r};
    expect(rows['a']!.merchant, 'MYJIO');
    expect(rows['a']!.categoryId, 'bills');
    expect(rows['a']!.amountPaise, 18900);
    expect(rows['a']!.synced, isFalse);
    expect(rows['b']!.merchant, isNull);
    expect(rows['b']!.synced, isTrue);
  });

  test('removeMerchantAlias drops only that nickname', () async {
    await db.setMerchantAlias(rawMerchant: 'ARJUN KUMAR R', nickname: 'Tea money');
    await db.setMerchantAlias(rawMerchant: 'MYJIO', nickname: 'Phone bill');

    await db.removeMerchantAlias('ARJUN KUMAR R');

    expect(await db.watchMerchantAliases().first, {'MYJIO': 'Phone bill'});
  });
}
