import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/transactions/month_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 31, 23);
  var nextId = 0;

  LocalTransaction tx(DateTime at, int rupees, {String direction = 'debit', String? categoryId, String? merchant}) {
    return LocalTransaction(
      clientId: '${nextId++}',
      amountPaise: rupees * 100,
      direction: direction,
      merchant: merchant,
      categoryId: categoryId,
      source: 'manual',
      occurredAt: at,
      createdAt: at,
      synced: true,
    );
  }

  // A slice of Shajith's September and October 2026.
  final ledger = [
    tx(DateTime(2026, 10, 30, 21, 16), 60, categoryId: 'shopping', merchant: 'Corner store'),
    tx(DateTime(2026, 10, 30, 17), 2, direction: 'credit', merchant: 'Google Cloud'),
    tx(DateTime(2026, 10, 29, 9, 53), 45, categoryId: 'food', merchant: 'SRM IST 5'),
    tx(DateTime(2026, 10, 25, 21, 32), 130, categoryId: 'food', merchant: 'I CSK SHAWARMA'),
    tx(DateTime(2026, 10, 16), 2400, categoryId: 'education', merchant: 'SRM INSTITUTE'),
    tx(DateTime(2026, 10, 5, 18), 10000, direction: 'credit', merchant: 'ANITA S'),
    tx(DateTime(2026, 9, 19, 12), 10000, merchant: 'HANUMANTHU KALYA'),
    tx(DateTime(2026, 9, 7, 19), 30, merchant: 'ARJUNKUMARR'),
    tx(DateTime(2026, 9, 1, 10), 49, categoryId: 'bills', merchant: 'MYJIO'),
  ];

  test("a past month: what went out and in, against the whole month before", () {
    final october = MonthStats.of(ledger, DateTime(2026, 10), now: DateTime(2026, 11, 2));
    expect(october.spentPaise, 263500);
    expect(october.paymentCount, 4);
    expect(october.receivedPaise, 1000200);
    expect(october.previousPaise, 1007900);
    expect(october.comparedToDate, isFalse);
    expect(october.change, closeTo(-0.739, 0.001));
    expect(october.biggest?.merchant, 'SRM INSTITUTE');
    expect([for (final c in october.byCategory) c.categoryId], ['education', 'food', 'shopping']);
    expect(october.byCategory[1].paise, 17500);
    expect(october.days, 31);
    expect(october.averagePerDayPaise, 263500 ~/ 31);
  });

  test('the month in progress is compared with the same days of the month before', () {
    final early = [
      tx(DateTime(2026, 10, 3), 100),
      tx(DateTime(2026, 9, 2), 50),
      tx(DateTime(2026, 9, 20), 900),
    ];
    final october = MonthStats.of(early, DateTime(2026, 10), now: DateTime(2026, 10, 3, 12));
    expect(october.comparedToDate, isTrue);
    expect(october.previousPaise, 5000);
    expect(october.change, 1.0);
    expect(october.days, 3);
  });

  test("no comparison when the records start partway through the month before", () {
    final september = MonthStats.of(ledger, DateTime(2026, 9), now: now);
    expect(september.spentPaise, 1007900);
    expect(september.previousPaise, isNull);
    expect(september.change, isNull);
  });

  test('an empty month is all zeroes', () {
    final june = MonthStats.of(ledger, DateTime(2026, 6), now: now);
    expect(june.spentPaise, 0);
    expect(june.paymentCount, 0);
    expect(june.biggest, isNull);
    expect(june.byCategory, isEmpty);
  });
}
