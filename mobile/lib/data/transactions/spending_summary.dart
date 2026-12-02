import '../local/app_database.dart';

class CategoryTotal {
  const CategoryTotal({required this.categoryId, required this.paise});

  /// Null for spending that hasn't been given a category.
  final String? categoryId;
  final int paise;
}

/// How this month's spending compares with a normal month, for the
/// "Spending pace" gauge.
class SpendingPace {
  const SpendingPace({
    required this.percent,
    required this.fill,
    required this.caption,
    required this.footer,
  });

  final int percent;

  /// How much of the gauge ring is lit, 0-1.
  final double fill;
  final String caption;
  final String footer;
}

/// Everything the dashboard shows, worked out from the local ledger. Pure
/// computation over the transactions passed in, so it's cheap to rebuild
/// whenever they change.
class SpendingSummary {
  SpendingSummary._({
    required this.month,
    required this.spentPaise,
    required this.debitCount,
    required this.moveCount,
    required this.byCategory,
    required this.recentDaysPaise,
    required this.changeVsLastMonth,
    required this.pace,
    required this.recentMonths,
  });

  /// How many days the spend tile's trend line covers, today last.
  static const recentDayCount = 30;

  factory SpendingSummary.from(
    List<LocalTransaction> transactions, {
    required DateTime now,
  }) {
    final month = DateTime(now.year, now.month);
    final lastMonth = DateTime(now.year, now.month - 1);
    final today = DateTime(now.year, now.month, now.day);

    var spent = 0;
    var debitCount = 0;
    var moveCount = 0;
    var lastMonthTotal = 0;
    var lastMonthToDate = 0;
    DateTime? earliest;
    final byCategory = <String?, int>{};
    final recentDays = List.filled(recentDayCount, 0);
    final recentMonths = List.filled(6, 0);

    for (final t in transactions) {
      final at = t.occurredAt.toLocal();
      if (earliest == null || at.isBefore(earliest)) earliest = at;
      final inThisMonth = at.year == month.year && at.month == month.month;
      if (inThisMonth) moveCount++;
      if (t.direction != 'debit') continue;

      if (inThisMonth) {
        spent += t.amountPaise;
        debitCount++;
        byCategory[t.categoryId] =
            (byCategory[t.categoryId] ?? 0) + t.amountPaise;
      } else if (at.year == lastMonth.year && at.month == lastMonth.month) {
        lastMonthTotal += t.amountPaise;
        if (at.day <= now.day) lastMonthToDate += t.amountPaise;
      }

      final daysAgo = today
          .difference(DateTime(at.year, at.month, at.day))
          .inDays;
      if (daysAgo >= 0 && daysAgo < recentDayCount)
        recentDays[recentDayCount - 1 - daysAgo] += t.amountPaise;

      final monthsAgo = (month.year - at.year) * 12 + month.month - at.month;
      if (monthsAgo >= 0 && monthsAgo < 6)
        recentMonths[5 - monthsAgo] += t.amountPaise;
    }

    // Last month only counts as a baseline when the ledger covers all of it
    // - the first SMS scan backfills 30 days, so the month before a user
    // starts is usually partial and would make any month look like a spree.
    final hasFullLastMonth =
        earliest != null &&
        !earliest.isAfter(DateTime(lastMonth.year, lastMonth.month, 3));
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;

    return SpendingSummary._(
      month: month,
      spentPaise: spent,
      debitCount: debitCount,
      moveCount: moveCount,
      byCategory: [
        for (final e in byCategory.entries)
          CategoryTotal(categoryId: e.key, paise: e.value),
      ]..sort((a, b) => b.paise.compareTo(a.paise)),
      recentDaysPaise: recentDays,
      changeVsLastMonth: hasFullLastMonth && lastMonthToDate > 0
          ? (spent - lastMonthToDate) / lastMonthToDate
          : null,
      pace: _pace(
        spent: spent,
        baseline: hasFullLastMonth && lastMonthTotal > 0
            ? lastMonthTotal
            : null,
        monthElapsed: now.day / daysInMonth,
      ),
      recentMonths: [
        for (var i = 0; i < 6; i++)
          (
            month: DateTime(now.year, now.month - 5 + i),
            paise: recentMonths[i],
          ),
      ],
    );
  }

  static SpendingPace _pace({
    required int spent,
    required int? baseline,
    required double monthElapsed,
  }) {
    if (baseline == null) {
      return SpendingPace(
        percent: (monthElapsed * 100).round(),
        fill: monthElapsed,
        caption: 'OF MONTH GONE',
        footer: 'Learning your pace',
      );
    }
    final used = spent / baseline;
    final (caption, footer) = used > 1
        ? ('OVER LAST MONTH', 'Past last month')
        : used > monthElapsed + 0.1
        ? ('AHEAD OF PACE', 'Spending faster')
        : ('ON TRACK', 'Keep your rhythm');
    return SpendingPace(
      percent: (used * 100).round(),
      fill: used.clamp(0, 1),
      caption: caption,
      footer: footer,
    );
  }

  /// First day of the month being summarised.
  final DateTime month;
  final int spentPaise;
  final int debitCount;

  /// Every transaction this month, money in or out.
  final int moveCount;

  /// This month's spending per category, largest first.
  final List<CategoryTotal> byCategory;

  /// Spending on each of the last [recentDayCount] days, oldest first.
  final List<int> recentDaysPaise;

  /// This month so far against the same days of last month, as a fraction
  /// (0.184 = 18.4% more). Null without a full last month to compare to.
  final double? changeVsLastMonth;
  final SpendingPace pace;

  /// Spending in each of the last six months, oldest first.
  final List<({DateTime month, int paise})> recentMonths;
}
