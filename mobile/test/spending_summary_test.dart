import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/transactions/spending_summary.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 9, 15, 20);
  var nextId = 0;

  LocalTransaction tx(DateTime at, int rupees, {String direction = 'debit', String? categoryId}) {
    return LocalTransaction(
      clientId: '${nextId++}',
      amountPaise: rupees * 100,
      direction: direction,
      categoryId: categoryId,
      source: 'manual',
      occurredAt: at,
      createdAt: at,
      synced: true,
    );
  }

  test("totals only this month's spending, largest category first", () {
    final summary = SpendingSummary.from([
      tx(DateTime(2026, 9, 14), 80, categoryId: 'food'),
      tx(DateTime(2026, 9, 10), 1480, categoryId: 'shopping'),
      tx(DateTime(2026, 9, 9), 250, direction: 'credit'),
      tx(DateTime(2026, 9, 2), 2340),
      tx(DateTime(2026, 8, 30), 999),
    ], now: now);

    expect(summary.spentPaise, 390000);
    expect(summary.debitCount, 3);
    expect(summary.moveCount, 4);
    expect([for (final c in summary.byCategory) c.categoryId], [null, 'shopping', 'food']);
  });

  test('buckets the last 30 days of spending, today last', () {
    final summary = SpendingSummary.from([
      tx(DateTime(2026, 9, 15, 9), 100),
      tx(DateTime(2026, 9, 14, 23), 40),
      tx(DateTime(2026, 8, 17), 7),
      tx(DateTime(2026, 8, 16), 5000),
    ], now: now);

    expect(summary.recentDaysPaise.length, SpendingSummary.recentDayCount);
    expect(summary.recentDaysPaise.last, 10000);
    expect(summary.recentDaysPaise[28], 4000);
    expect(summary.recentDaysPaise.first, 700);
  });

  test('without a full last month, pace shows how much of the month has gone', () {
    // History starts mid-August, so August is only partly recorded.
    final summary = SpendingSummary.from([
      tx(DateTime(2026, 8, 20), 50000),
      tx(DateTime(2026, 9, 5), 100),
    ], now: now);

    expect(summary.pace.caption, 'OF MONTH GONE');
    expect(summary.pace.percent, 50);
    expect(summary.changeVsLastMonth, isNull);
  });

  test('with a full last month, pace compares spending against it', () {
    final history = [
      tx(DateTime(2026, 8, 1), 1000),
      tx(DateTime(2026, 8, 10), 1000),
      tx(DateTime(2026, 8, 25), 2000),
    ];

    final onTrack = SpendingSummary.from([...history, tx(DateTime(2026, 9, 3), 1000)], now: now);
    expect(onTrack.pace.caption, 'ON TRACK');
    expect(onTrack.pace.percent, 25);
    // ₹1,000 so far against ₹2,000 by the 15th of August.
    expect(onTrack.changeVsLastMonth, -0.5);

    final ahead = SpendingSummary.from([...history, tx(DateTime(2026, 9, 3), 3000)], now: now);
    expect(ahead.pace.caption, 'AHEAD OF PACE');

    final over = SpendingSummary.from([...history, tx(DateTime(2026, 9, 3), 5000)], now: now);
    expect(over.pace.caption, 'OVER LAST MONTH');
    expect(over.pace.percent, 125);
    expect(over.pace.fill, 1);
  });

  test('keeps six months of totals, oldest first', () {
    final summary = SpendingSummary.from([
      tx(DateTime(2026, 4, 2), 300),
      tx(DateTime(2026, 3, 30), 999),
      tx(DateTime(2026, 9, 1), 100),
    ], now: now);

    expect([for (final m in summary.recentMonths) m.month.month], [4, 5, 6, 7, 8, 9]);
    expect([for (final m in summary.recentMonths) m.paise], [30000, 0, 0, 0, 0, 10000]);
  });
}
