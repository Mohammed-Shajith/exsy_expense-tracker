import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/area_chart.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/mesh_card.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/on_sight.dart';
import '../../core/widgets/parts.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../../data/transactions/home_numbers.dart';
import '../../data/transactions/month_stats.dart';
import '../home/home_cards.dart';
import '../shared/page_title.dart';
import '../transactions/category_style.dart';
import '../transactions/history_screen.dart';
import '../transactions/month_transactions_screen.dart';
import '../transactions/transaction_display.dart';
import 'category_transactions_sheet.dart';

/// Insights: six months as an area chart (tap or drag to choose one), and
/// for the month chosen how it compares with the month before, where it
/// went, and its biggest payment.
class InsightsTab extends ConsumerStatefulWidget {
  const InsightsTab({super.key});

  @override
  ConsumerState<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends ConsumerState<InsightsTab> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final transactions =
        ref.watch(spaceTransactionsProvider).value ??
        const <LocalTransaction>[];
    final categories = {
      for (final c
          in ref.watch(categoriesStreamProvider).value ??
              const <LocalCategory>[])
        c.id: c,
    };
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i),
    ];
    final totals = [
      for (final m in months)
        MonthStats.of(transactions, m, now: now).spentPaise,
    ];
    // Open on the last month that has something in it.
    final firstPick = totals.lastIndexWhere((t) => t > 0);
    final selected =
        (_picked ?? (firstPick < 0 ? 5 : (totals[5] > 0 ? 5 : firstPick)))
            .clamp(0, 5);
    final month = months[selected];
    final stats = MonthStats.of(transactions, month, now: now);
    final monthName = DateFormat('MMMM').format(month);
    final prevName = DateFormat('MMMM')
        .format(DateTime(month.year, month.month - 1));
    // Nothing to say when last month's figure is too thin to compare with.
    final comparable =
        stats.previousPaise != null &&
        stats.previousPaise! >= 50000 &&
        (stats.change?.abs() ?? 99) <= 9.99;
    final change = comparable ? stats.change : null;
    final isCurrent = month.year == now.year && month.month == now.month;
    final top = niceMax(totals.fold(0, (a, b) => a > b ? a : b), floor: 10000);

    return SliverToBoxAdapter(
      child: Reveal.fadeUp(
        duration: const Duration(milliseconds: 500),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTitle('Insights'),
            GlanceCard(
              padding: EdgeInsets.zero,
              glows: [
                Glow(
                  centre: const Offset(0.2, 1.05),
                  size: const Size(0.85, 0.7),
                  colour: ExsyPalette.leaf.withValues(
                    alpha: p.isDark ? 0.45 : 0.18,
                  ),
                ),
                Glow(
                  centre: const Offset(0.95, -0.05),
                  size: const Size(0.75, 0.5),
                  colour: ExsyPalette.leafDeep.withValues(
                    alpha: p.isDark ? 0.16 : 0.08,
                  ),
                ),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'MONTH BY MONTH',
                                style: eyebrowStyle(p, size: 10),
                              ),
                              const SizedBox(height: 10),
                              Amount(
                                NumberFormat.decimalPattern('en_IN')
                                    .format((stats.spentPaise / 100).round()),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'spent in $monthName',
                                style: TextStyle(
                                  fontFamily: AppText.sans,
                                  fontSize: 13,
                                  color: p.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (change != null)
                          DeltaChip(
                            change: change,
                            against:
                                'vs ${DateFormat('MMM').format(DateTime(month.year, month.month - 1))}',
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  OnSight(id: 'insights.chart', 
                    builder: (context, seen) => AreaChart(
                      labels: [
                        for (final m in months) DateFormat('MMM').format(m),
                      ],
                      values: [for (final t in totals) t.toDouble()],
                      max: top.toDouble(),
                      selected: selected,
                      drawn: seen,
                      dottedLast: true,
                      height: 236,
                      onPick: (i) => setState(() => _picked = i),
                      tipText: (i) => formatRupees(totals[i]),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  MonthTransactionsScreen(month: month),
                            ),
                          ),
                          child: Container(
                            height: 50,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: p.line2),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${stats.paymentCount} payment${stats.paymentCount == 1 ? '' : 's'} in $monthName',
                                    style: TextStyle(
                                      fontFamily: AppText.sans,
                                      fontSize: 14,
                                      color: p.quiet,
                                    ),
                                  ),
                                ),
                                LucideIcon(
                                  Lucide.arrowUpRight,
                                  size: 18,
                                  color: p.text,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: p.surface2,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _Fig(
                                  'Received',
                                  formatRupees(stats.receivedPaise),
                                ),
                              ),
                              Container(width: 1, height: 36, color: p.line2),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 14),
                                  child: _Fig(
                                    'A day',
                                    formatRupees(stats.averagePerDayPaise),
                                  ),
                                ),
                              ),
                              Container(width: 1, height: 36, color: p.line2),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 14),
                                  child: _Fig(
                                    'Payments',
                                    '${stats.paymentCount}',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (comparable) ...[
              const SizedBox(height: 12),
              _Comparison(
                from: prevName,
                to: monthName,
                before: stats.previousPaise!,
                after: stats.spentPaise,
                partial: isCurrent,
                fromRange:
                    '1–${DateFormat('d').format(isCurrent ? now : DateTime(month.year, month.month, 0))} ${DateFormat('MMM').format(DateTime(month.year, month.month - 1))}',
                toRange:
                    '1–${isCurrent ? now.day : DateTime(month.year, month.month + 1, 0).day} ${DateFormat('MMM').format(month)}',
              ),
            ],
            SectionHead(eyebrow: monthName, title: 'By category'),
            if (stats.byCategory.isEmpty)
              Text(
                'Nothing spent in $monthName.',
                style: TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 13,
                  color: p.muted,
                ),
              )
            else
              GlanceCard(
                radius: 28,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (final (i, share) in stats.byCategory.indexed) ...[
                      if (i > 0) Divider(height: 1, color: p.line),
                      _CategoryRow(
                        category: share.categoryId == null
                            ? null
                            : categories[share.categoryId],
                        count: transactions
                            .where(
                              (t) =>
                                  isDebit(t) &&
                                  t.categoryId == share.categoryId &&
                                  t.occurredAt.toLocal().year == month.year &&
                                  t.occurredAt.toLocal().month == month.month,
                            )
                            .length,
                        paise: share.paise,
                        fraction: stats.spentPaise == 0
                            ? 0
                            : share.paise / stats.spentPaise,
                        onTap: () => showCategoryTransactionsSheet(
                          context,
                          categoryId: share.categoryId,
                          month: month,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (stats.biggest != null) ...[
              SectionHead(eyebrow: monthName, title: 'Biggest payment'),
              _Biggest(
                transaction: stats.biggest!,
                category: categories[stats.biggest!.categoryId],
                aliases: ref.watch(merchantAliasesProvider).value ?? const {},
                colors: p.meshes.leaf,
              ),
            ],
            const SizedBox(height: 14),
            PillButton(
              label: 'Open $monthName history',
              ghost: true,
              height: 48,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MonthTransactionsScreen(month: month),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TransactionHistoryScreen(),
                  ),
                ),
                child: Text(
                  'All history',
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    color: p.muted,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fig extends StatelessWidget {
  const _Fig(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: AppText.sans,
            fontSize: 12,
            color: p.muted,
          ),
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontFamily: AppText.display,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
        ),
      ],
    );
  }
}

/// Month against the month before, laid out like a boarding pass.
class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.from,
    required this.to,
    required this.before,
    required this.after,
    required this.partial,
    required this.fromRange,
    required this.toRange,
  });

  final String from;
  final String to;
  final int before;
  final int after;
  final bool partial;
  final String fromRange;
  final String toRange;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final diff = after - before;
    final percent = before == 0 ? null : (diff.abs() * 100 / before).round();
    return MeshCard(
      colors: p.meshes.blend,
      radius: 28,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  from.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 10.5,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w600,
                    color: Color(0xCCFFFFFF),
                  ),
                ),
              ),
              Text(
                to.toUpperCase(),
                style: const TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 10.5,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w600,
                  color: Color(0xCCFFFFFF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                shortRupees(before).isEmpty ? '' : '₹${shortRupees(before)}',
                style: const TextStyle(
                  fontFamily: AppText.display,
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.8,
                ),
              ),
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x2EFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      percent == null ? '–' : '$percent%',
                      style: const TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              Text(
                '₹${shortRupees(after)}',
                style: const TextStyle(
                  fontFamily: AppText.display,
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  fromRange,
                  style: const TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 11.5,
                    color: Color(0xBFFFFFFF),
                  ),
                ),
              ),
              Text(
                toRange,
                style: const TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 11.5,
                  color: Color(0xBFFFFFFF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FrostedPanel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    diff == 0
                        ? 'The same as'
                        : (diff < 0 ? 'You spent' : 'You spent'),
                    style: const TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 13,
                      color: Color(0xD9FFFFFF),
                    ),
                  ),
                ),
                Text(
                  diff == 0
                      ? from
                      : '${formatRupees(diff.abs())} ${diff < 0 ? 'less' : 'more'}',
                  style: const TextStyle(
                    fontFamily: AppText.display,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.count,
    required this.paise,
    required this.fraction,
    required this.onTap,
  });

  final LocalCategory? category;
  final int count;
  final int paise;
  final double fraction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = category == null
        ? CategoryStyle.uncategorized
        : CategoryStyle.of(category);
    final colours = category == null
        ? p.categories.fallback
        : p.categories.of(category!.name);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colours.last.withValues(alpha: 0.22),
                  ),
                  child: Center(
                    child: LucideIcon(
                      style.icon,
                      size: 18,
                      color: p.isDark ? colours.first : colours.last,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        style.label,
                        style: TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: p.text,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${(fraction * 100).round()}% · $count payment${count == 1 ? '' : 's'}',
                        style: TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 12.5,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatRupees(paise),
                  style: TextStyle(
                    fontFamily: AppText.display,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OnSight(id: 'insights.cat.${category?.id}', 
              builder: (context, seen) => TweenAnimationBuilder<double>(
                tween: Tween(end: seen ? fraction : 0),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 900),
                curve: const Cubic(0.2, 0.8, 0.2, 1),
                builder: (context, f, _) => Container(
                  height: 6,
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: p.track,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: FractionallySizedBox(
                    widthFactor: f.clamp(0.0, 1.0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(colors: colours),
                      ),
                      child: const SizedBox(height: 6),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Biggest extends StatelessWidget {
  const _Biggest({
    required this.transaction,
    required this.category,
    required this.aliases,
    required this.colors,
  });

  final LocalTransaction transaction;
  final LocalCategory? category;
  final Map<String, String> aliases;
  final MeshColors colors;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final style = CategoryStyle.of(category);
    final at = t.occurredAt.toLocal();
    return MeshCard(
      colors: colors,
      radius: 28,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName(t, aliases),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppText.display,
                        fontSize: 28,
                        height: 1.05,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${style.label} · ${sourceShortName(t) == 'SMS' ? 'bank SMS' : 'paid with ${sourceShortName(t)}'}',
                      style: const TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 12.5,
                        color: Color(0xD1FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0x2EFFFFFF),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0x47FFFFFF)),
                ),
                child: Center(
                  child: LucideIcon(style.icon, size: 19, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          FrostedPanel(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: _BigStat(
                    'Paid on',
                    '${DateFormat('d MMM').format(at)} · ${DateFormat('h:mm a').format(at).toLowerCase()}',
                  ),
                ),
                Expanded(
                  child: _BigStat('Amount', formatRupees(t.amountPaise)),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          TransactionHistoryScreen(focusClientId: t.clientId),
                    ),
                  ),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: LucideIcon(
                        Lucide.arrowUpRight,
                        size: 18,
                        color: ExsyPalette.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BigStat extends StatelessWidget {
  const _BigStat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: AppText.sans,
            fontSize: 11,
            color: Color(0xBFFFFFFF),
          ),
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: AppText.display,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }
}
