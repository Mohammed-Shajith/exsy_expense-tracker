import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'category_style.dart';
import 'month_transactions_screen.dart';
import 'transaction_display.dart';
import 'transaction_sheet.dart';
import 'tx_card.dart';

/// Every transaction, newest first, under a heading per month with what
/// went out that month - each dropping down its full details. Searchable.
/// Given [focusClientId], opens with that one dropped down and in view.
class TransactionHistoryScreen extends ConsumerStatefulWidget {
  const TransactionHistoryScreen({super.key, this.focusClientId});

  final String? focusClientId;

  @override
  ConsumerState<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

/// A month heading, or a transaction under it.
typedef _Entry = ({
  DateTime? month,
  int paiseOut,
  int count,
  LocalTransaction? transaction,
});

enum _Filter { all, paid, received, needsName }

class _TransactionHistoryScreenState
    extends ConsumerState<TransactionHistoryScreen> {
  final _query = TextEditingController();
  _Filter _filter = _Filter.all;
  String? _category;
  String? _open;
  bool _closedFocus = false;

  bool _passes(LocalTransaction t, Map<String, LocalCategory> categories) {
    if (_category != null) return t.categoryId == _category;
    return switch (_filter) {
      _Filter.all => true,
      _Filter.paid => isDebit(t),
      _Filter.received => !isDebit(t),
      _Filter.needsName => needsMerchant(t),
    };
  }

  final _listStartKey = GlobalKey();
  final _focusedRowKey = GlobalKey();
  bool _revealed = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(
    LocalTransaction t,
    String query,
    Map<String, LocalCategory> categories,
    Map<String, String> aliases,
  ) {
    final haystack = [
      t.merchant,
      t.note,
      nicknameFor(t, aliases),
      CategoryStyle.of(categories[t.categoryId], incoming: !isDebit(t)).label,
      formatAmount(t.amountPaise),
    ].whereType<String>().join(' ').toLowerCase();
    return haystack.contains(query);
  }

  static List<_Entry> _entries(List<LocalTransaction> transactions) {
    final entries = <_Entry>[];
    DateTime? month;
    var headingAt = -1;
    var paiseOut = 0;
    var count = 0;
    void closeMonth() {
      if (headingAt >= 0)
        entries[headingAt] = (
          month: month,
          paiseOut: paiseOut,
          count: count,
          transaction: null,
        );
    }

    for (final t in transactions) {
      final at = t.occurredAt.toLocal();
      final m = DateTime(at.year, at.month);
      if (m != month) {
        closeMonth();
        month = m;
        paiseOut = 0;
        count = 0;
        headingAt = entries.length;
        entries.add((month: m, paiseOut: 0, count: 0, transaction: null));
      }
      count++;
      if (isDebit(t)) paiseOut += t.amountPaise;
      entries.add((month: null, paiseOut: 0, count: 0, transaction: t));
    }
    closeMonth();
    return entries;
  }

  /// Scrolls to the transaction this was opened for. Rows far down aren't
  /// built yet, so it jumps to about where it is first - folded rows are
  /// about 72px tall - then, once the page has finished opening, settles
  /// it near the top, details and all.
  Future<void> _reveal(int index) async {
    _revealed = true;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final startContext = _listStartKey.currentContext;
    final listStart = startContext?.findRenderObject();
    if (startContext == null || !startContext.mounted || listStart == null)
      return;
    final position = Scrollable.of(startContext).position;
    final top = RenderAbstractViewport.of(listStart)
        .getOffsetToReveal(listStart, 0)
        .offset;
    position.jumpTo(
      (top + index * 76 - 160).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    // The page slides in for ~300ms; scrolling during it lands short.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (var attempt = 0; attempt < 6 && mounted; attempt++) {
      final row = _focusedRowKey.currentContext;
      if (row != null && row.mounted) {
        await Scrollable.ensureVisible(
          row,
          alignment: 0.08,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      // Not built yet: the guess fell short. Step on and look again.
      position.jumpTo(
        (position.pixels + position.viewportDimension * 0.8).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final now = DateTime.now();
    final all =
        ref.watch(spaceTransactionsProvider).value ??
        const <LocalTransaction>[];
    final categories = {
      for (final c
          in ref.watch(categoriesStreamProvider).value ??
              const <LocalCategory>[])
        c.id: c,
    };
    final aliases =
        ref.watch(merchantAliasesProvider).value ?? const <String, String>{};
    final query = _query.text.trim().toLowerCase();
    final filtered = all.where((t) => _passes(t, categories)).toList();
    final shown = query.isEmpty
        ? filtered
        : filtered
              .where((t) => _matches(t, query, categories, aliases))
              .toList();
    final entries = _entries(shown);

    final focus = widget.focusClientId;
    if (focus != null && !_revealed && query.isEmpty) {
      final index = entries.indexWhere((e) => e.transaction?.clientId == focus);
      if (index >= 0)
        WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(index));
    }
    final usedCategories = <String>{
      for (final t in all)
        if (t.categoryId != null) t.categoryId!,
    };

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
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 0, 2, 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'History',
                                style: TextStyle(
                                  fontFamily: AppText.display,
                                  fontSize: 34,
                                  height: 1.05,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: -0.85,
                                  color: p.text,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  '${all.length}',
                                  style: TextStyle(
                                    fontFamily: AppText.sans,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: p.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.line),
                          ),
                          child: Row(
                            children: [
                              LucideIcon(
                                Lucide.search,
                                size: 18,
                                color: p.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _query,
                                  onChanged: (_) => setState(() {}),
                                  style: TextStyle(
                                    fontFamily: AppText.sans,
                                    fontSize: 14,
                                    color: p.text,
                                  ),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Search name, note, category or amount',
                                    hintStyle: TextStyle(
                                      fontFamily: AppText.sans,
                                      fontSize: 14,
                                      color: p.muted,
                                    ),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    isCollapsed: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 34,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            children: [
                              for (final (f, label) in const [
                                (_Filter.all, 'All'),
                                (_Filter.paid, 'Paid'),
                                (_Filter.received, 'Received'),
                                (_Filter.needsName, 'Needs a name'),
                              ])
                                _Chip(
                                  label: label,
                                  on: _filter == f && _category == null,
                                  onTap: () => setState(() {
                                    _filter = f;
                                    _category = null;
                                  }),
                                ),
                              for (final c in categories.values.where(
                                (c) => usedCategories.contains(c.id),
                              ))
                                _Chip(
                                  label: CategoryStyle.of(c).label,
                                  on: _category == c.id,
                                  onTap: () => setState(() {
                                    _filter = _Filter.all;
                                    _category = _category == c.id ? null : c.id;
                                  }),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(key: _listStartKey, height: 4),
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
                sliver: entries.isEmpty
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 28,
                            horizontal: 4,
                          ),
                          child: Text(
                            all.isEmpty
                                ? 'No transactions yet.'
                                : 'No transactions found.',
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              color: p.muted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final t = entry.transaction;
                          if (t == null) {
                            return _MonthHeading(
                              key: ValueKey('month_${entry.month}'),
                              month: entry.month!,
                              paiseOut: entry.paiseOut,
                              count: entry.count,
                            );
                          }
                          final focused = t.clientId == focus;
                          final at = t.occurredAt.toLocal();
                          final day = DateTime(at.year, at.month, at.day);
                          final prev = index > 0
                              ? entries[index - 1].transaction
                              : null;
                          final prevAt = prev?.occurredAt.toLocal();
                          final newDay =
                              prev == null ||
                              DateTime(
                                    prevAt!.year,
                                    prevAt.month,
                                    prevAt.day,
                                  ) !=
                                  day;
                          final card = TxCard(
                            key: focused
                                ? _focusedRowKey
                                : ValueKey(t.clientId),
                            transaction: t,
                            full: true,
                            open:
                                _open == t.clientId ||
                                (focused && _open == null && !_closedFocus),
                            onToggle: () => setState(() {
                              if (focused) _closedFocus = true;
                              _open = _open == t.clientId ? null : t.clientId;
                            }),
                            onEdit: () => showEditTransactionSheet(context, t),
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (newDay)
                                DayLabel(
                                  day: day,
                                  now: now,
                                  first: prev == null,
                                ),
                              card,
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

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});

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

/// "NOVEMBER 2026 · 25" with what went out that month; opens the month's
/// own page. Sticks to the top while its payments scroll under it.
class _MonthHeading extends StatelessWidget {
  const _MonthHeading({
    super.key,
    required this.month,
    required this.paiseOut,
    required this.count,
  });

  final DateTime month;
  final int paiseOut;
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MonthTransactionsScreen(month: month),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${DateFormat('MMMM yyyy').format(month)} · $count',
                style: TextStyle(
                  fontFamily: AppText.display,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                  color: p.text,
                ),
              ),
            ),
            Text(
              '−${formatRupees(paiseOut)}',
              style: TextStyle(
                fontFamily: AppText.display,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.quiet,
              ),
            ),
            const SizedBox(width: 4),
            LucideIcon(Lucide.chevronRight, size: 15, color: p.muted),
          ],
        ),
      ),
    );
  }
}
