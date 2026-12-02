import '../local/app_database.dart';
import 'spending_summary.dart';

/// One month's numbers, for Insights' month by month: what went out and
/// in, how that compares with the month before, where it went, and the
/// biggest payment.
class MonthStats {
  MonthStats._({
    required this.month,
    required this.spentPaise,
    required this.paymentCount,
    required this.receivedPaise,
    required this.previousPaise,
    required this.comparedToDate,
    required this.byCategory,
    required this.biggest,
    required this.days,
  });

  /// [month]'s numbers from [transactions]. The month in progress is
  /// compared with the same days of the month before; a past one with the
  /// whole month before. No comparison when the records don't cover the
  /// month before (the first SMS scan reads back only 30 days).
  factory MonthStats.of(
    List<LocalTransaction> transactions,
    DateTime month, {
    required DateTime now,
  }) {
    final start = DateTime(month.year, month.month);
    final previous = DateTime(month.year, month.month - 1);
    final current = start.year == now.year && start.month == now.month;

    var spent = 0;
    var count = 0;
    var received = 0;
    var previousSpent = 0;
    DateTime? earliest;
    LocalTransaction? biggest;
    final byCategory = <String?, int>{};

    for (final t in transactions) {
      final at = t.occurredAt.toLocal();
      if (earliest == null || at.isBefore(earliest)) earliest = at;
      final inMonth = at.year == start.year && at.month == start.month;
      final debit = t.direction == 'debit';
      if (inMonth && !debit) received += t.amountPaise;
      if (!debit) continue;
      if (inMonth) {
        spent += t.amountPaise;
        count++;
        byCategory[t.categoryId] =
            (byCategory[t.categoryId] ?? 0) + t.amountPaise;
        if (biggest == null || t.amountPaise > biggest.amountPaise) biggest = t;
      } else if (at.year == previous.year &&
          at.month == previous.month &&
          (!current || at.day <= now.day)) {
        previousSpent += t.amountPaise;
      }
    }

    final coversPrevious =
        earliest != null &&
        !earliest.isAfter(DateTime(previous.year, previous.month, 3));
    final daysInMonth = DateTime(start.year, start.month + 1, 0).day;
    return MonthStats._(
      month: start,
      spentPaise: spent,
      paymentCount: count,
      receivedPaise: received,
      previousPaise: coversPrevious ? previousSpent : null,
      comparedToDate: current,
      byCategory: [
        for (final e in byCategory.entries)
          CategoryTotal(categoryId: e.key, paise: e.value),
      ]..sort((a, b) => b.paise.compareTo(a.paise)),
      biggest: biggest,
      days: current ? now.day : daysInMonth,
    );
  }

  final DateTime month;
  final int spentPaise;
  final int paymentCount;
  final int receivedPaise;

  /// What went out the month before - over the same days, when
  /// [comparedToDate]; null when the records don't cover it.
  final int? previousPaise;
  final bool comparedToDate;

  /// Spending by category, largest first.
  final List<CategoryTotal> byCategory;
  final LocalTransaction? biggest;

  /// The days the daily average is over: so far, for the month in progress.
  final int days;

  int get averagePerDayPaise => days == 0 ? 0 : spentPaise ~/ days;

  /// The change against [previousPaise] as a fraction (0.12 is 12% more);
  /// null when there's nothing to compare with.
  double? get change {
    final before = previousPaise;
    if (before == null || before == 0) return null;
    return (spentPaise - before) / before;
  }
}
