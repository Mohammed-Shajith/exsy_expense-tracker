import 'package:exsy/data/local/app_database.dart';
import 'package:exsy/data/transactions/home_numbers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Wednesday 4 November 2026, 9 pm.
  final now = DateTime(2026, 11, 4, 21);
  var n = 0;

  LocalTransaction tx(int rupees, DateTime at, {String direction = 'debit', String? category, String source = 'bank_sms'}) =>
      LocalTransaction(
        clientId: 't${n++}',
        amountPaise: rupees * 100,
        direction: direction,
        categoryId: category,
        merchant: 'Shop $n',
        source: source,
        occurredAt: at,
        createdAt: at,
        synced: true,
      );

  // Records reach back to 1 October, so last month and last week count.
  final history = [tx(100, DateTime(2026, 10, 1, 10), category: 'food')];

  test('this month: spent, received, pace and the comparison with the same days of last month', () {
    final numbers = HomeNumbers.from([
      ...history,
      tx(400, DateTime(2026, 10, 3, 12), category: 'food'),
      tx(900, DateTime(2026, 10, 20, 12), category: 'bills'),
      tx(300, DateTime(2026, 11, 1, 9), category: 'food'),
      tx(100, DateTime(2026, 11, 4, 20), category: 'travel'),
      tx(1500, DateTime(2026, 11, 2, 13), direction: 'credit'),
      tx(50, DateTime(2026, 11, 4, 8), category: 'food', source: 'manual'),
    ], now: now);

    expect(numbers.spentPaise, 45000);
    expect(numbers.receivedPaise, 150000);
    expect(numbers.paymentCount, 4);
    expect(numbers.movesThisMonth, 3, reason: 'one was added by hand');
    expect(numbers.movesToday, 1);
    expect(numbers.dailyAveragePaise, 11250);
    // 1-4 Oct: ₹500; 1-4 Nov: ₹450.
    expect(numbers.changeVsLastMonth, closeTo(-0.1, 0.0001));
    expect(numbers.pace.projectedPaise, 11250 * 30);
    expect(numbers.pace.lastMonthDailyPaise, (140000 / 31).floor());
  });

  test('the week, day by day, with its biggest day and the category that moved most', () {
    final numbers = HomeNumbers.from([
      ...history,
      // Last week (22-28 Oct): food ₹900.
      tx(900, DateTime(2026, 10, 25, 12), category: 'food'),
      // This week (29 Oct - 4 Nov): food ₹300, Saturday ₹700 over two payments.
      tx(300, DateTime(2026, 11, 2, 12), category: 'food'),
      tx(500, DateTime(2026, 10, 31, 12), category: 'shopping'),
      tx(200, DateTime(2026, 10, 31, 18), category: 'shopping'),
      tx(1500, DateTime(2026, 11, 2, 13), direction: 'credit'),
    ], now: now);

    final week = numbers.periods[GlancePeriod.week]!;
    expect(week.labels, ['Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue', 'Wed']);
    expect(week.values, [0, 0, 70000, 0, 30000, 0, 0]);
    expect(week.totalPaise, 100000);
    expect(week.change, closeTo(100000 / 90000 - 1, 0.0001));

    final food = numbers.insights.whereType<CategoryWeekChange>().single;
    expect(food.categoryId, 'food');
    expect(food.change, closeTo(-2 / 3, 0.0001));
    expect(numbers.insights.whereType<LatestMoneyIn>().single.transaction.amountPaise, 150000);
    final biggest = numbers.insights.whereType<BiggestDay>().single;
    expect(biggest.day, DateTime(2026, 10, 31));
    expect((biggest.paise, biggest.count), (70000, 2));
  });

  test('today in four-hour blocks, picked at the current one', () {
    final numbers = HomeNumbers.from([
      ...history,
      tx(186, DateTime(2026, 11, 4, 9, 40)),
      tx(348, DateTime(2026, 11, 4, 20, 12)),
    ], now: now);
    final day = numbers.periods[GlancePeriod.day]!;
    expect(day.values, [0, 0, 18600, 0, 0, 34800]);
    expect(day.selected, 5);
  });

  test("a new user with a few days of records gets no comparisons it can't back up", () {
    final numbers = HomeNumbers.from([tx(200, DateTime(2026, 11, 3, 12), category: 'food')], now: now);
    expect(numbers.changeVsLastMonth, isNull);
    expect(numbers.periods[GlancePeriod.week]!.change, isNull);
    expect(numbers.pace.lastMonthDailyPaise, isNull);
    expect(numbers.insights.whereType<CategoryWeekChange>(), isEmpty);
  });

  test('no percentage against a figure too thin to compare with (₹146 last month, ₹5 last week)', () {
    final numbers = HomeNumbers.from([
      ...history,
      tx(46, DateTime(2026, 10, 2, 12), category: 'transfers'),
      tx(5, DateTime(2026, 10, 25, 12), category: 'transfers'),
      tx(20133, DateTime(2026, 10, 30, 12), category: 'transfers'),
      tx(821, DateTime(2026, 11, 2, 12), category: 'food'),
    ], now: now);
    expect(numbers.changeVsLastMonth, isNull);
    expect(numbers.periods[GlancePeriod.week]!.change, isNull);
    expect(numbers.insights.whereType<CategoryWeekChange>(), isEmpty);
  });

  test('"where it went" keeps four slices: the three biggest and the rest', () {
    final numbers = HomeNumbers.from([
      for (final (c, r) in [('a', 500), ('b', 300), ('c', 100), ('d', 60), ('e', 40)])
        tx(r, DateTime(2026, 11, 2, 12), category: c),
    ], now: now);
    expect([for (final s in numbers.ring) s.others ? 'rest' : s.categoryId], ['a', 'b', 'c', 'rest']);
    expect(numbers.ring.last.paise, 10000);
    expect(numbers.ring.first.fraction, 0.5);
  });

  test('round tops and short amounts', () {
    expect(niceMax(1073), 1500);
    expect(niceMax(31200), 40000);
    expect(niceMax(100), 100);
    expect(shortRupees(430000), '4.3k');
    expect(shortRupees(98000), '980');
    expect(shortRupees(12000000), '1.2L');
  });
}
