import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/ambient.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/mesh_card.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/parts.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../capture/capture_access.dart';
import '../home/home_cards.dart';
import '../shared/page_title.dart';
import '../spaces/account_display.dart';
import '../spaces/space_sheets.dart';
import '../spaces/spaces_screen.dart';
import '../transactions/history_screen.dart';
import '../transactions/transaction_display.dart';

/// Accounts: the bank accounts tracked in the space on screen as swipeable
/// cards, and for the one in front what it spent and received this month
/// and where its payments are caught from.
class CardsTab extends ConsumerStatefulWidget {
  const CardsTab({super.key});

  @override
  ConsumerState<CardsTab> createState() => _CardsTabState();
}

class _CardsTabState extends ConsumerState<CardsTab> {
  final _pager = PageController(viewportFraction: 0.88);
  int _page = 0;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _addAccount() async {
    final space = ref.read(currentSpaceProvider);
    final account = await showAddAccountSheet(context);
    if (account == null || space == null || !mounted) return;
    await ref
        .read(accountsServiceProvider)
        .addAccount(account, spaceId: space.id);
    if (mounted)
      showToast(
        context,
        '${accountLabel(account.bank, account.digits)} added to ${space.name}',
      );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final space = ref.watch(currentSpaceProvider);
    final now = DateTime.now();
    final all =
        ref.watch(spaceTransactionsProvider).value ??
        const <LocalTransaction>[];
    final stats = <String, _AccountStats>{};
    for (final t in all) {
      final id = t.bankAccountId;
      if (id == null) continue;
      final s = stats.putIfAbsent(id, _AccountStats.new);
      s.total++;
      final at = t.occurredAt.toLocal();
      if (at.year == now.year && at.month == now.month) {
        s.payments++;
        if (isDebit(t)) {
          s.spent += t.amountPaise;
        } else {
          s.received += t.amountPaise;
        }
      }
      final source = t.source == 'bank_sms'
          ? 'sms'
          : (t.source == 'android_notification' ? 'notification' : 'screen');
      if (s.last[source] == null || at.isAfter(s.last[source]!))
        s.last[source] = at;
    }
    final accounts =
        [
          for (final a
              in ref.watch(bankAccountsProvider).value ?? const <BankAccount>[])
            if (space != null && a.spaceId == space.id && !a.pending) a,
        ]..sort(
          (a, b) =>
              (stats[b.id]?.total ?? 0).compareTo(stats[a.id]?.total ?? 0),
        );
    final page = _page.clamp(0, math.max(0, accounts.length - 1)).toInt();
    final current = accounts.isEmpty ? null : accounts[page];
    final s = current == null ? null : (stats[current.id] ?? _AccountStats());
    final access = ref.watch(captureAccessProvider);
    final capture = ref.read(captureAccessProvider.notifier);
    final month = DateFormat('MMM').format(now);

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Reveal.fadeUp(
            duration: const Duration(milliseconds: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PageTitle('Accounts'),
                // The cards run to the screen's edges.
                Transform.translate(
                  offset: Offset(
                    -(MediaQuery.sizeOf(context).width -
                            (MediaQuery.sizeOf(context).width - 28)) /
                        2,
                    0,
                  ),
                  child: SizedBox(
                    width: MediaQuery.sizeOf(context).width,
                    height: 224,
                    child: PageView.builder(
                      controller: _pager,
                      padEnds: false,
                      clipBehavior: Clip.none,
                      itemCount: accounts.length + 1,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, i) => Padding(
                        padding: EdgeInsets.only(
                          left: i == 0 ? 14 : 0,
                          right: 10,
                        ),
                        child: i == accounts.length
                            ? _AddCard(onTap: _addAccount)
                            : _BankCard(
                                account: accounts[i],
                                colors: p
                                    .meshes
                                    .accounts[i % p.meshes.accounts.length],
                                primary: i == 0,
                                spent: stats[accounts[i].id]?.spent ?? 0,
                                payments: stats[accounts[i].id]?.payments ?? 0,
                                tilt: i.isEven ? 1 : -1,
                                onHistory: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const TransactionHistoryScreen(),
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i <= accounts.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == page ? 22 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: i == page
                              ? LinearGradient(
                                  colors: [
                                    ExsyPalette.leafDeep,
                                    p.isDark
                                        ? ExsyPalette.leafLight
                                        : ExsyPalette.leaf,
                                  ],
                                )
                              : null,
                          color: i == page ? null : p.track,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (current != null && s != null) ...[
                SectionHead(
                  eyebrow:
                      '${current.bank} ••${current.digits} · $month so far',
                  title: 'This account',
                ),
                GlanceCard(
                  radius: 28,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  glows: [
                    Glow(
                      centre: const Offset(0, 1),
                      size: const Size(0.9, 1.6),
                      colour: ExsyPalette.leaf.withValues(
                        alpha: p.isDark ? 0.3 : 0.12,
                      ),
                    ),
                  ],
                  child: Row(
                    children: [
                      Expanded(child: _Stat('Spent', formatRupees(s.spent))),
                      Container(width: 1, height: 38, color: p.line2),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: _Stat('Received', formatRupees(s.received)),
                        ),
                      ),
                      Container(width: 1, height: 38, color: p.line2),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: _Stat('Payments', '${s.payments}'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SectionHead(title: 'Sources'),
                GlanceCard(
                  radius: 28,
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _SourceRow(
                        icon: Lucide.smartphone,
                        title: 'GPay',
                        detail: 'Reads the "Paid to" screen',
                        last: s.last['screen'],
                        on: access.screenReader ?? false,
                        onTap: capture.openScreenReaderSettings,
                      ),
                      Divider(height: 1, color: p.line),
                      _SourceRow(
                        icon: Lucide.messageSquare,
                        title: '${current.bank} bank SMS',
                        detail: 'Debit and credit messages',
                        last: s.last['sms'],
                        on: access.sms ?? false,
                        onTap: capture.enableSms,
                      ),
                      Divider(height: 1, color: p.line),
                      _SourceRow(
                        icon: Lucide.bell,
                        title: 'UPI app notifications',
                        detail: 'Money you receive in GPay, PhonePe, Paytm',
                        last: s.last['notification'],
                        on: access.notifications ?? false,
                        onTap: capture.openNotificationSettings,
                      ),
                    ],
                  ),
                ),
              ] else ...[
                const SectionHead(title: 'No account here yet'),
                Text(
                  'No bank account is tracked in ${space?.name ?? 'this space'} yet. Add one, or move one in from another space.',
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 13,
                    height: 1.5,
                    color: p.muted,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              MeshCard(
                colors: p.meshes.pearl,
                radius: 24,
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: LucideIcon(
                        Lucide.layers,
                        size: 18,
                        color: ExsyPalette.ink,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text.rich(
                        const TextSpan(
                          children: [
                            TextSpan(
                              text: 'Only payment messages are read. ',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(
                              text: 'exsy reads bank SMS and payment notifications from GPay, PhonePe, Paytm and other UPI apps, never your personal chats.',
                            ),
                          ],
                        ),
                        style: const TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 13,
                          height: 1.45,
                          color: ExsyPalette.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              PillButton(
                label: 'Manage accounts',
                ghost: true,
                height: 48,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SpacesScreen()),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AccountStats {
  int total = 0;
  int payments = 0;
  int spent = 0;
  int received = 0;
  final Map<String, DateTime> last = {};
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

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
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
        ),
      ],
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.last,
    required this.on,
    required this.onTap,
  });

  final Lucide icon;
  final String title;
  final String detail;
  final DateTime? last;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final when = last == null
        ? 'nothing caught yet'
        : 'last caught ${relativeDay(last!.toLocal(), DateTime.now()).toLowerCase()}, ${DateFormat('h:mm a').format(last!.toLocal()).toLowerCase()}';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.surface2,
              ),
              child: Center(
                child: LucideIcon(
                  icon,
                  size: 17,
                  color: on ? p.highlight : p.muted,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: on ? p.text : p.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    on ? '$detail · $when' : '$detail · off',
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 12.5,
                      height: 1.35,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            IgnorePointer(
              child: ExsySwitch(value: on, onChanged: (_) {}, label: title),
            ),
          ],
        ),
      ),
    );
  }
}

/// One account as a coloured card (`.bank`): bank badge and name, its
/// role, the masked number, and a frosted strip with the month's figures
/// and a way to History. The exsy X drifts behind it, out of step with the
/// other cards'.
class _BankCard extends StatelessWidget {
  const _BankCard({
    required this.account,
    required this.colors,
    required this.primary,
    required this.spent,
    required this.payments,
    required this.tilt,
    required this.onHistory,
  });

  final BankAccount account;
  final MeshColors colors;
  final bool primary;
  final int spent;
  final int payments;
  final int tilt;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final short = account.bank.split(' ').first.toUpperCase();
    final month = DateFormat('MMM').format(DateTime.now());
    return MeshCard(
      colors: colors,
      radius: 30,
      padding: const EdgeInsets.all(18),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -58,
            top: 12,
            child: _Watermark(direction: tilt, seconds: tilt > 0 ? 5 : 6.5),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      short.length > 4 ? short.substring(0, 4) : short,
                      style: const TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: ExsyPalette.ink,
                        shadows: [],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${account.bank} / UPI',
                          style: const TextStyle(
                            fontFamily: AppText.display,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          account.bank,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppText.sans,
                            fontSize: 12,
                            color: Color(0xCCFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0x2EFFFFFF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0x47FFFFFF)),
                    ),
                    child: Text(
                      primary ? 'Primary' : 'Linked',
                      style: const TextStyle(
                        fontFamily: AppText.sans,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                '•••• •••• ••${account.digits}',
                style: const TextStyle(
                  fontFamily: AppText.display,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 14),
              FrostedPanel(
                blur: 14,
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: _CardStat('Spent in $month', formatRupees(spent)),
                    ),
                    Expanded(child: _CardStat('Payments', '$payments')),
                    GestureDetector(
                      onTap: onHistory,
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
        ],
      ),
    );
  }
}

class _CardStat extends StatelessWidget {
  const _CardStat(this.label, this.value);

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
        Text(
          value,
          style: const TextStyle(
            fontFamily: AppText.display,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// The big faint X behind a card, wiggling slowly.
class _Watermark extends StatefulWidget {
  const _Watermark({required this.direction, required this.seconds});

  final int direction;
  final double seconds;

  @override
  State<_Watermark> createState() => _WatermarkState();
}

class _WatermarkState extends State<_Watermark> with AmbientMotion {
  @override
  Widget build(BuildContext context) {
    final mark = Opacity(
      opacity: 0.2,
      child: ExsyMark(height: 140, color: Colors.white),
    );
    if (!moving) return mark;
    return ListenableBuilder(
      listenable: AmbientClock.instance,
      builder: (context, child) {
        final t = (AmbientClock.instance.seconds / widget.seconds) % 1;
        final d = widget.direction.toDouble();
        // 0 → 25% → 50% → 75% → 100%: translate, rotate and scale as in
        // the prototype's `xwiggle`.
        const keys = [
          (0.0, 0.0, 0.0, 1.0),
          (-16.0, 10.0, -9.0, 1.06),
          (8.0, -12.0, 7.0, 0.97),
          (-10.0, 8.0, -5.0, 1.04),
          (0.0, 0.0, 0.0, 1.0),
        ];
        final f = t * 4;
        final i = f.floor().clamp(0, 3);
        final k = Curves.easeInOut.transform(f - i);
        double mix(double a, double b) => a + (b - a) * k;
        final a = keys[i], b = keys[i + 1];
        return Transform.translate(
          offset: Offset(mix(a.$1, b.$1) * d, mix(a.$2, b.$2)),
          child: Transform.rotate(
            angle: mix(a.$3, b.$3) * d * math.pi / 180,
            child: Transform.scale(scale: mix(a.$4, b.$4), child: child),
          ),
        );
      },
      child: mark,
    );
  }
}

class _AddCard extends StatelessWidget {
  const _AddCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: p.line2),
          color: p.surface,
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.surface2,
              ),
              child: Center(
                child: LucideIcon(Lucide.plus, size: 22, color: p.text),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Add a bank account',
              style: TextStyle(
                fontFamily: AppText.display,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: p.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pick your bank; exsy reads its SMS from then on.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppText.sans,
                fontSize: 12.5,
                color: p.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
