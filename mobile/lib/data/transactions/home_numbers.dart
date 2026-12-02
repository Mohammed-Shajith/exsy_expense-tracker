import 'package:intl/intl.dart';

import '../local/app_database.dart';

/// The period Home's "At a glance" chart shows.
enum GlancePeriod { day, week, month }

/// One period's spending for the chart: a value per label, the point to
/// pick first, the total, and how it compares with the period before.
class PeriodSeries {
  const PeriodSeries({
    required this.labels,
    required this.values,
    required this.selected,
    required this.totalPaise,
    required this.unit,
    required this.change,
    required this.compareLabel,
    required this.selectedSuffix,
  });

  final List<String> labels;

  /// Paise spent at each label.
  final List<int> values;
  final int selected;
  final int totalPaise;

  /// "spent today", "spent this week", "spent this month".
  final String unit;

  /// Against the period before, as a fraction (-0.18 = 18% less); null
  /// when there's nothing to compare with.
  final double? change;

  /// "vs yesterday", "vs last week", "vs Oct pace".
  final String compareLabel;

  /// Added to the chosen point's bubble when it's the current one: "now",
  /// "today", "so far".
  final String selectedSuffix;
}

/// Something worth saying about the last seven days, for Home's swipeable
/// insight cards.
sealed class WeekInsight {
  const WeekInsight();
}

/// A category's spending this week against last week.
class CategoryWeekChange extends WeekInsight {
  const CategoryWeekChange({
    required this.categoryId,
    required this.thisWeekPaise,
    required this.lastWeekPaise,
  });

  final String categoryId;
  final int thisWeekPaise;
  final int lastWeekPaise;

  double get change => (thisWeekPaise - lastWeekPaise) / lastWeekPaise;
}

/// The latest money received this week.
class LatestMoneyIn extends WeekInsight {
  const LatestMoneyIn(this.transaction);

  final LocalTransaction transaction;
}

/// The day this week with the most spent.
class BiggestDay extends WeekInsight {
  const BiggestDay({
    required this.day,
    required this.paise,
    required this.count,
  });

  final DateTime day;
  final int paise;
  final int count;
}

/// A slice of "Where it went": a category (null: not given one), or every
/// smaller category together ([others]).
class RingSlice {
  const RingSlice({
    required this.categoryId,
    required this.paise,
    required this.fraction,
    this.others = false,
  });

  final String? categoryId;
  final int paise;

  /// Of the month's spending.
  final double fraction;
  final bool others;
}

/// "₹1,073 a day", how the month ends at that pace, and last month's day
/// rate as a mark on the gauge.
class PaceNumbers {
  const PaceNumbers({
    required this.dailyPaise,
    required this.projectedPaise,
    required this.lastMonthDailyPaise,
    required this.lastMonth,
    required this.gaugeMaxPaise,
  });

  final int dailyPaise;
  final int projectedPaise;

  /// Null when the records don't cover all of last month.
  final int? lastMonthDailyPaise;
  final DateTime lastMonth;

  /// The gauge runs from ₹0 to this.
  final int gaugeMaxPaise;
}

/// Everything Home shows, worked out from the space's transactions on the
/// phone. Pure, so it's cheap to redo whenever they change.
class HomeNumbers {
  HomeNumbers._({
    required this.month,
    required this.dayOfMonth,
    required this.daysInMonth,
    required this.spentPaise,
    required this.receivedPaise,
    required this.paymentCount,
    required this.changeVsLastMonth,
    required this.insights,
    required this.periods,
    required this.pace,
    required this.ring,
    required this.movesThisMonth,
    required this.movesToday,
    required this.movesByDay,
  });

  final DateTime month;
  final int dayOfMonth;
  final int daysInMonth;
  final int spentPaise;
  final int receivedPaise;

  /// Payments this month, in and out.
  final int paymentCount;

  /// This month so far against the same days of last month; null without
  /// a whole last month on record.
  final double? changeVsLastMonth;

  final List<WeekInsight> insights;
  final Map<GlancePeriod, PeriodSeries> periods;
  final PaceNumbers pace;
  final List<RingSlice> ring;

  /// Payments this month and today that came through UPI - not ones added
  /// by hand.
  final int movesThisMonth;
  final int movesToday;

  /// UPI payments on each of the last seven days, today last.
  final List<int> movesByDay;

  int get dailyAveragePaise => dayOfMonth == 0 ? 0 : spentPaise ~/ dayOfMonth;

  /// Small changes don't make an insight card.
  static const _minChangePaise = 5000;

  /// A category needs this much last week before a change against it
  /// means anything - "up 402560%" from ₹5 doesn't.
  static const _minBaselinePaise = 20000;

  factory HomeNumbers.from(
    List<LocalTransaction> transactions, {
    required DateTime now,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final month = DateTime(now.year, now.month);
    final lastMonth = DateTime(now.year, now.month - 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final daysInLastMonth = DateTime(now.year, now.month, 0).day;
    final weekStart = today.subtract(const Duration(days: 6));
    final lastWeekStart = today.subtract(const Duration(days: 13));
    final yesterday = today.subtract(const Duration(days: 1));

    var spent = 0;
    var received = 0;
    var count = 0;
    var lastMonthTotal = 0;
    var lastMonthToDate = 0;
    var yesterdayTotal = 0;
    var moves = 0;
    var movesToday = 0;
    DateTime? earliest;
    final hours = List.filled(6, 0);
    final week = List.filled(7, 0);
    final weekCounts = List.filled(7, 0);
    final movesByDay = List.filled(7, 0);
    var lastWeekTotal = 0;
    final months = List.filled(6, 0);
    final thisWeekByCategory = <String, int>{};
    final lastWeekByCategory = <String, int>{};
    final byCategory = <String?, int>{};
    LocalTransaction? latestIn;

    for (final t in transactions) {
      final at = t.occurredAt.toLocal();
      final day = DateTime(at.year, at.month, at.day);
      if (earliest == null || at.isBefore(earliest)) earliest = at;
      final inMonth = at.year == month.year && at.month == month.month;
      final debit = t.direction == 'debit';
      if (inMonth) {
        count++;
        if (t.source != 'manual') moves++;
        if (debit) {
          spent += t.amountPaise;
          byCategory[t.categoryId] =
              (byCategory[t.categoryId] ?? 0) + t.amountPaise;
        } else {
          received += t.amountPaise;
        }
      }
      if (day == today && t.source != 'manual') movesToday++;
      final movesAgo = today.difference(day).inDays;
      if (t.source != 'manual' && movesAgo >= 0 && movesAgo < 7)
        movesByDay[6 - movesAgo]++;

      if (!debit) {
        if (!day.isBefore(weekStart) &&
            !at.isAfter(now) &&
            (latestIn == null || at.isAfter(latestIn.occurredAt.toLocal()))) {
          latestIn = t;
        }
        continue;
      }

      if (at.year == lastMonth.year && at.month == lastMonth.month) {
        lastMonthTotal += t.amountPaise;
        if (at.day <= now.day) lastMonthToDate += t.amountPaise;
      }
      if (day == today) hours[at.hour ~/ 4] += t.amountPaise;
      if (day == yesterday) yesterdayTotal += t.amountPaise;

      final daysAgo = today.difference(day).inDays;
      if (daysAgo >= 0 && daysAgo < 7) {
        week[6 - daysAgo] += t.amountPaise;
        weekCounts[6 - daysAgo]++;
        if (t.categoryId != null) {
          thisWeekByCategory[t.categoryId!] =
              (thisWeekByCategory[t.categoryId!] ?? 0) + t.amountPaise;
        }
      } else if (daysAgo >= 7 && daysAgo < 14) {
        lastWeekTotal += t.amountPaise;
        if (t.categoryId != null) {
          lastWeekByCategory[t.categoryId!] =
              (lastWeekByCategory[t.categoryId!] ?? 0) + t.amountPaise;
        }
      }
      final monthsAgo = (month.year - at.year) * 12 + month.month - at.month;
      if (monthsAgo >= 0 && monthsAgo < 6)
        months[5 - monthsAgo] += t.amountPaise;
    }

    // Last month and last week only count as a baseline when the records
    // reach back over all of them - the first SMS read goes back to the
    // start of last month, and a partial one would make any period look
    // like a spree.
    final hasLastMonth =
        earliest != null &&
        !earliest.isAfter(DateTime(lastMonth.year, lastMonth.month, 3));
    final hasLastWeek = earliest != null && !earliest.isAfter(lastWeekStart);
    // A comparison only with enough before it, and not when it's beyond
    // ten times: then the earlier figure is too thin to compare with.
    double? change(int now, int before, {required int min}) {
      if (before < min) return null;
      final c = (now - before) / before;
      return c.abs() > 9.99 ? null : c;
    }

    final lastMonthName = DateFormat('MMM').format(lastMonth);
    final weekTotal = week.fold(0, (a, b) => a + b);

    final insights = <WeekInsight>[];
    if (hasLastWeek) {
      CategoryWeekChange? best;
      for (final id in {
        ...thisWeekByCategory.keys,
        ...lastWeekByCategory.keys,
      }) {
        final before = lastWeekByCategory[id] ?? 0;
        final after = thisWeekByCategory[id] ?? 0;
        if (before < _minBaselinePaise ||
            (after - before).abs() < _minChangePaise)
          continue;
        final candidate = CategoryWeekChange(
          categoryId: id,
          thisWeekPaise: after,
          lastWeekPaise: before,
        );
        if (best == null ||
            (after - before).abs() >
                (best.thisWeekPaise - best.lastWeekPaise).abs())
          best = candidate;
      }
      if (best != null) insights.add(best);
    }
    if (latestIn != null) insights.add(LatestMoneyIn(latestIn));
    if (weekTotal > 0) {
      var top = 0;
      for (var i = 1; i < 7; i++) {
        if (week[i] > week[top]) top = i;
      }
      insights.add(
        BiggestDay(
          day: today.subtract(Duration(days: 6 - top)),
          paise: week[top],
          count: weekCounts[top],
        ),
      );
    }

    final daily = now.day == 0 ? 0 : spent ~/ now.day;
    final lastDaily = hasLastMonth && lastMonthTotal > 0
        ? lastMonthTotal ~/ daysInLastMonth
        : null;

    return HomeNumbers._(
      month: month,
      dayOfMonth: now.day,
      daysInMonth: daysInMonth,
      spentPaise: spent,
      receivedPaise: received,
      paymentCount: count,
      changeVsLastMonth: hasLastMonth
          ? change(spent, lastMonthToDate, min: 50000)
          : null,
      insights: insights,
      periods: {
        GlancePeriod.day: PeriodSeries(
          labels: const ['12a', '4a', '8a', '12p', '4p', '8p'],
          values: hours,
          selected: now.hour ~/ 4,
          totalPaise: hours.fold(0, (a, b) => a + b),
          unit: 'spent today',
          change: earliest != null && !earliest.isAfter(yesterday)
              ? change(
                  hours.fold(0, (a, b) => a + b),
                  yesterdayTotal,
                  min: 10000,
                )
              : null,
          compareLabel: 'vs yesterday',
          selectedSuffix: 'now',
        ),
        GlancePeriod.week: PeriodSeries(
          labels: [
            for (var i = 6; i >= 0; i--)
              DateFormat('E').format(today.subtract(Duration(days: i))),
          ],
          values: week,
          selected: 6,
          totalPaise: weekTotal,
          unit: 'spent this week',
          change: hasLastWeek
              ? change(weekTotal, lastWeekTotal, min: 20000)
              : null,
          compareLabel: 'vs last week',
          selectedSuffix: 'today',
        ),
        GlancePeriod.month: PeriodSeries(
          labels: [
            for (var i = 5; i >= 0; i--)
              DateFormat('MMM').format(DateTime(now.year, now.month - i)),
          ],
          values: months,
          selected: 5,
          totalPaise: spent,
          unit: 'spent this month',
          change: hasLastMonth
              ? change(spent, lastMonthToDate, min: 50000)
              : null,
          compareLabel: 'vs $lastMonthName pace',
          selectedSuffix: 'so far',
        ),
      },
      pace: PaceNumbers(
        dailyPaise: daily,
        projectedPaise: daily * daysInMonth,
        lastMonthDailyPaise: lastDaily,
        lastMonth: lastMonth,
        gaugeMaxPaise: niceMax(
          ((daily > (lastDaily ?? 0) ? daily : (lastDaily ?? 0)) * 1.4).round(),
          floor: 50000,
        ),
      ),
      ring: _ring(byCategory, spent),
      movesThisMonth: moves,
      movesToday: movesToday,
      movesByDay: movesByDay,
    );
  }

  /// The four biggest categories - or the three biggest and the rest
  /// together, when there are more.
  static List<RingSlice> _ring(Map<String?, int> byCategory, int total) {
    if (total <= 0) return const [];
    final sorted = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sorted.length <= 4) {
      return [
        for (final e in sorted)
          RingSlice(
            categoryId: e.key,
            paise: e.value,
            fraction: e.value / total,
          ),
      ];
    }
    final rest = sorted.skip(3).fold(0, (sum, e) => sum + e.value);
    return [
      for (final e in sorted.take(3))
        RingSlice(categoryId: e.key, paise: e.value, fraction: e.value / total),
      RingSlice(
        categoryId: null,
        paise: rest,
        fraction: rest / total,
        others: true,
      ),
    ];
  }
}

/// A round top for a chart or gauge: the next 1, 1.5, 2, 2.5, 3, 4, 5, 6 or
/// 8 times a power of ten at or above [value], and at least [floor].
int niceMax(int value, {int floor = 1}) {
  if (value <= floor) return floor;
  var power = 1;
  while (power * 10 <= value) {
    power *= 10;
  }
  for (final step in const [
    1.0,
    1.5,
    2.0,
    2.5,
    3.0,
    4.0,
    5.0,
    6.0,
    8.0,
    10.0,
  ]) {
    final top = (step * power).round();
    if (top >= value) return top;
  }
  return power * 10;
}

/// "4.3k", "1.5k", "980", "1.2L" - an amount kept short for a small space.
String shortRupees(int paise) {
  final rupees = paise / 100;
  String trim(double v) =>
      v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
  if (rupees >= 100000) return '${trim(rupees / 100000)}L';
  if (rupees >= 1000) return '${trim(rupees / 1000)}k';
  return rupees.round().toString();
}
