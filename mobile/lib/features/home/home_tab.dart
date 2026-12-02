import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tile.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../../data/transactions/home_numbers.dart';
import '../capture/capture_access.dart';
import '../capture/pending_payment_banner.dart';
import '../spaces/new_account_banner.dart';
import '../transactions/history_screen.dart';
import '../transactions/month_transactions_screen.dart';
import '../transactions/transaction_display.dart';
import '../transactions/transaction_sheet.dart';
import '../transactions/tx_card.dart';
import 'home_cards.dart';
import 'spending_calendar.dart';

/// The Home tab, as the 3.0 redesign lays it out: the greeting; anything
/// that needs the user; the month's spending card; swipeable insight
/// cards; "At a glance" (D/W/M chart, spending pace, where it went, UPI
/// moves); and the last seven days' payments, which drop down in place.
/// Everything older is on the History page.
class HomeTab extends ConsumerStatefulWidget {
  const HomeTab({
    super.key,
    required this.onOpenInsights,
    required this.onOpenCards,
  });

  final VoidCallback onOpenInsights;
  final VoidCallback onOpenCards;

  /// How far back Home's "Recent activity" goes, today included.
  static const recentDays = 7;

  /// The transactions from the last [recentDays] days, in the order given.
  static List<LocalTransaction> recent(
    List<LocalTransaction> transactions,
    DateTime now,
  ) {
    final from = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(days: recentDays - 1));
    return [
      for (final t in transactions)
        if (!t.occurredAt.toLocal().isBefore(from)) t,
    ];
  }

  @override
  ConsumerState<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends ConsumerState<HomeTab> {
  GlancePeriod _period = GlancePeriod.week;

  /// The row dropped down, if any - one at a time.
  String? _open;
  final _rowKeys = <String, GlobalKey>{};

  void _toggle(String id) => setState(() => _open = _open == id ? null : id);

  /// "Name it": brings the row into view and opens it.
  void _reveal(String id) {
    setState(() => _open = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rowKeys[id]?.currentContext;
      if (row != null && row.mounted) {
        Scrollable.ensureVisible(
          row,
          alignment: 0.3,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _openHistory() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const TransactionHistoryScreen()),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final transactionsAsync = ref.watch(spaceTransactionsProvider);
    final transactions = transactionsAsync.value ?? const <LocalTransaction>[];
    final aliases =
        ref.watch(merchantAliasesProvider).value ?? const <String, String>{};
    final now = DateTime.now();
    final numbers = HomeNumbers.from(transactions, now: now);
    final visible = HomeTab.recent(transactions, now);
    final unnamed = visible.where(needsMerchant).toList();

    // Rows grouped by day, newest first, as the list shows them.
    final rows = <Widget>[];
    DateTime? day;
    for (final t in visible) {
      final at = t.occurredAt.toLocal();
      final d = DateTime(at.year, at.month, at.day);
      if (d != day) {
        rows.add(DayLabel(day: d, now: now, first: day == null));
        day = d;
      }
      final key = _rowKeys.putIfAbsent(t.clientId, GlobalKey.new);
      rows.add(
        KeyedSubtree(
          key: key,
          child: TxCard(
            transaction: t,
            open: _open == t.clientId,
            onToggle: () => _toggle(t.clientId),
            onEdit: () => showEditTransactionSheet(context, t),
          ),
        ),
      );
    }

    final top = <Widget>[
      HomeGreeting(now: now),
      if (unnamed.isNotEmpty)
        AttentionBanner(
          title:
              '${unnamed.length} payment${unnamed.length == 1 ? ' needs' : 's need'} a name',
          detail:
              '${formatAmount(unnamed.first.amountPaise)} to ${displayName(unnamed.first, aliases)}'
              ' · ${DateFormat('h:mm a').format(unnamed.first.occurredAt.toLocal()).toLowerCase()}',
          action: 'Name it',
          onPressed: () => _reveal(unnamed.first.clientId),
        ),
      const PendingPaymentBanner(),
      const _SetupBanner(),
      const NewAccountBanner(),
      HeroSpendCard(
        numbers: numbers,
        onOpenMonth: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const MonthTransactionsScreen(),
          ),
        ),
        onOpenCalendar: (anchor) =>
            showSpendingCalendar(context, anchor: anchor),
      ),
    ];

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, w) in top.indexed)
                Reveal.fadeUp(
                  delay: Duration(milliseconds: 70 * i),
                  duration: const Duration(milliseconds: 700),
                  child: w,
                ),
            ],
          ),
        ),
        // The insight cards run edge to edge of the screen.
        SliverLayoutBuilder(
          builder: (context, constraints) => SliverToBoxAdapter(
            child: Transform.translate(
              offset: Offset(
                -(MediaQuery.sizeOf(context).width -
                        constraints.crossAxisExtent) /
                    2,
                0,
              ),
              child: SizedBox(
                width: MediaQuery.sizeOf(context).width,
                child: Reveal.fadeUp(
                  delay: const Duration(milliseconds: 280),
                  child: InsightStrip(insights: numbers.insights, now: now),
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHead(
                title: 'At a glance',
                trailing: PeriodSwitch(
                  value: _period,
                  onChanged: (v) => setState(() => _period = v),
                ),
              ),
              PeriodCard(
                key: ValueKey(_period),
                series: numbers.periods[_period]!,
              ),
              const SizedBox(height: 10),
              PaceCard(pace: numbers.pace),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: WhereItWentCard(slices: numbers.ring)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: UpiMovesCard(
                      thisMonth: numbers.movesThisMonth,
                      today: numbers.movesToday,
                      days: numbers.movesByDay,
                    ),
                  ),
                ],
              ),
              SectionHead(
                eyebrow: 'Last ${HomeTab.recentDays} days',
                title: 'Recent activity',
                trailing: SeeAllPill(onTap: _openHistory),
              ),
            ],
          ),
        ),
        if (transactionsAsync.hasError)
          SliverToBoxAdapter(
            child: _EmptyNote(
              'Something went wrong: ${transactionsAsync.error}',
            ),
          )
        else if (visible.isEmpty)
          SliverToBoxAdapter(
            child: _EmptyNote(
              transactionsAsync.isLoading
                  ? 'Loading…'
                  : transactions.isEmpty
                  ? 'No payments yet. They appear here as they happen - or tap + to add one.'
                  : 'Nothing in the last ${HomeTab.recentDays} days.',
            ),
          )
        else
          SliverList.list(children: rows),
        if (transactions.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GestureDetector(
                onTap: _openHistory,
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.line2),
                  ),
                  child: Text(
                    'See all transactions',
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 13,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      color: p.quiet,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One setup step at a time - SMS first, since that's what captures
/// spending; then notifications, for money received; then running in the
/// background, so the phone doesn't pause capture.
class _SetupBanner extends ConsumerWidget {
  const _SetupBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(captureAccessProvider);
    final controller = ref.read(captureAccessProvider.notifier);

    final Widget banner;
    if (access.sms == false) {
      banner = NoticeBanner(
        icon: Lucide.messageSquare,
        title: 'Auto-capture from bank SMS',
        body:
            "Allow SMS access so exsy records every UPI payment from your bank's alerts. "
            'Only messages from business senders are read - never personal chats.',
        actions: [
          CompactButton(
            label: access.askedForSms ? 'Open settings' : 'Allow SMS',
            onPressed: controller.enableSms,
          ),
        ],
      );
    } else if (access.notifications == false) {
      banner = NoticeBanner(
        icon: Lucide.bell,
        title: 'Catch money you receive',
        body:
            "Many banks don't text for incoming UPI payments. Allow notification access so exsy "
            'records them from GPay, PhonePe, Paytm and other UPI apps - only "money received" '
            'notifications are saved.',
        actions: [
          CompactButton(
            label: 'Allow',
            onPressed: controller.openNotificationSettings,
          ),
        ],
      );
    } else if (access.background == false) {
      banner = NoticeBanner(
        icon: Lucide.zap,
        title: 'Let exsy run in the background',
        body:
            'Your phone pauses exsy when the screen is off, and payment notifications that arrive '
            'meanwhile are missed. Allow it to keep running - it only wakes for payment alerts.',
        actions: [
          CompactButton(label: 'Allow', onPressed: controller.allowBackground),
        ],
      );
    } else if (access.screenReader == false) {
      banner = NoticeBanner(
        icon: Lucide.arrowUpRight,
        title: 'Record what you pay in GPay',
        body:
            "GPay doesn't notify you about payments you make, and your bank doesn't text for every one. "
            'Turn on "exsy payment reader" so exsy reads GPay\'s "Paid to" screen when a payment completes - '
            'only GPay, only that screen, kept on this phone.',
        actions: [
          CompactButton(
            label: 'Turn on',
            onPressed: controller.openScreenReaderSettings,
          ),
        ],
      );
    } else {
      return const SizedBox.shrink();
    }
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: banner);
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 25, horizontal: 4),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppText.sans,
          color: context.palette.muted,
          fontSize: 13,
          height: 1.45,
        ),
      ),
    );
  }
}
