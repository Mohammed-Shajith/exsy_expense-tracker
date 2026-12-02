import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/parts.dart';
import '../../core/widgets/status_bar_scrim.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import 'transaction_display.dart';
import 'transaction_sheet.dart';
import 'tx_card.dart';

/// Every transaction in a month - this one, opened from the "N
/// TRANSACTIONS" link on the spend card, or [month] (from Insights or the
/// History page) - spending by default, to match that count, or everything
/// including money received. Given a [day] (from the spending calendar),
/// just that day's.
class MonthTransactionsScreen extends ConsumerStatefulWidget {
  const MonthTransactionsScreen({super.key, this.day, this.month});

  final DateTime? day;
  final DateTime? month;

  @override
  ConsumerState<MonthTransactionsScreen> createState() =>
      _MonthTransactionsScreenState();
}

class _MonthTransactionsScreenState
    extends ConsumerState<MonthTransactionsScreen> {
  bool _spendingOnly = true;
  String? _open;

  bool _inPeriod(DateTime at, DateTime now) {
    final day = widget.day;
    if (day != null)
      return at.year == day.year && at.month == day.month && at.day == day.day;
    final month = widget.month ?? now;
    return at.year == month.year && at.month == month.month;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final all =
        ref.watch(spaceTransactionsProvider).value ??
        const <LocalTransaction>[];
    final thisMonth = [
      for (final t in all)
        if (_inPeriod(t.occurredAt.toLocal(), now)) t,
    ];
    final spending = thisMonth.where(isDebit).toList();
    final shown = _spendingOnly ? spending : thisMonth;
    final spentPaise = spending.fold<int>(0, (sum, t) => sum + t.amountPaise);
    final count = spending.length;

    final p = context.palette;
    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: PageBackdrop()),
          CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        RoundIconButton(
                          icon: Lucide.arrowLeft,
                          label: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const Spacer(),
                        const ThemeToggle(),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Reveal.fadeUp(
                    duration: const Duration(milliseconds: 450),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          DateFormat(
                                widget.day == null
                                    ? 'MMMM yyyy'
                                    : 'EEEE, d MMMM',
                              )
                              .format(widget.day ?? widget.month ?? now)
                              .toUpperCase(),
                          style: TextStyle(
                            fontFamily: AppText.sans,
                            fontSize: 10.5,
                            height: 1,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.47,
                            color: p.muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '$count transaction${count == 1 ? '' : 's'}',
                          style: TextStyle(
                            fontFamily: AppText.display,
                            fontSize: 32,
                            height: 1.1,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.8,
                            color: p.text,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${formatRupees(spentPaise)} out',
                          style: TextStyle(
                            fontFamily: AppText.display,
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: p.highlight,
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 34,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            children: [
                              _PeriodChip(
                                label: 'Money out · $count',
                                on: _spendingOnly,
                                onTap: () =>
                                    setState(() => _spendingOnly = true),
                              ),
                              _PeriodChip(
                                label: 'Everything · ${thisMonth.length}',
                                on: !_spendingOnly,
                                onTap: () =>
                                    setState(() => _spendingOnly = false),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: shown.isEmpty
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 25,
                            horizontal: 4,
                          ),
                          child: Text(
                            'Nothing here yet.',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              color: p.muted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final t = shown[index];
                          final at = t.occurredAt.toLocal();
                          final day = DateTime(at.year, at.month, at.day);
                          final prev = index > 0
                              ? shown[index - 1].occurredAt.toLocal()
                              : null;
                          final newDay =
                              prev == null ||
                              DateTime(prev.year, prev.month, prev.day) != day;
                          return Column(
                            key: ValueKey('${_spendingOnly}_${t.clientId}'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (newDay)
                                DayLabel(
                                  day: day,
                                  now: now,
                                  first: prev == null,
                                ),
                              TxCard(
                                transaction: t,
                                full: true,
                                open: _open == t.clientId,
                                onToggle: () => setState(
                                  () => _open = _open == t.clientId
                                      ? null
                                      : t.clientId,
                                ),
                                onEdit: () =>
                                    showEditTransactionSheet(context, t),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
          const StatusBarScrim(),
        ],
      ),
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.on,
    required this.onTap,
  });

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? p.pillBg : p.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: on ? Colors.transparent : p.line2),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AppText.sans,
            fontSize: 13,
            height: 1,
            fontWeight: FontWeight.w600,
            color: on ? p.pillFg : p.quiet,
          ),
        ),
      ),
    );
  }
}
