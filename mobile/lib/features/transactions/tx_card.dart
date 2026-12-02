import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../home/home_cards.dart' show PillButton;
import 'category_style.dart';
import 'history_screen.dart';
import 'note_sheet.dart';
import 'transaction_display.dart';

/// How a row's round icon is tinted (the prototype's `.tx-ico` tones).
enum _Tone { pink, blue, blend, pearl }

_Tone _toneFor(
  LocalCategory? category, {
  required bool incoming,
  required bool unnamed,
}) {
  if (unnamed) return _Tone.pearl;
  if (incoming) return _Tone.blue;
  return switch (category?.name) {
    'Food & Dining' || 'Shopping' => _Tone.pink,
    'Groceries' || 'Entertainment' => _Tone.blue,
    'Bills & Utilities' || 'Health' => _Tone.blend,
    _ => _Tone.pearl,
  };
}

/// One payment as a rounded card (`.tx`): its category's icon in a tinted
/// circle, the name, category and time, the amount. Tapping it drops down
/// where it came from, which way the money went and when, its note, and
/// Edit details / Add note / History.
class TxCard extends ConsumerWidget {
  const TxCard({
    super.key,
    required this.transaction,
    required this.open,
    required this.onToggle,
    required this.onEdit,
    this.full = false,
  });

  final LocalTransaction transaction;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onEdit;

  /// History's drop-down: every fact, and the original message.
  final bool full;

  static const _ease = Cubic(0.2, 0.8, 0.2, 1);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final t = transaction;
    final categories = {
      for (final c
          in ref.watch(categoriesStreamProvider).value ??
              const <LocalCategory>[])
        c.id: c,
    };
    final aliases =
        ref.watch(merchantAliasesProvider).value ?? const <String, String>{};
    final category = categories[t.categoryId];
    final incoming = !isDebit(t);
    final unnamed = needsMerchant(t);
    final style = CategoryStyle.of(category, incoming: incoming);
    final time = DateFormat('h:mm a')
        .format(t.occurredAt.toLocal())
        .toLowerCase();
    final accent = p.isDark ? const Color(0xFFB7CC3E) : const Color(0xFF4F6A10);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: open ? p.surface2 : p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: open ? p.line2 : p.line),
        boxShadow: p.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                child: Row(
                  children: [
                    _TxIcon(
                      icon: unnamed ? Lucide.circleHelp : style.icon,
                      tone: _toneFor(
                        category,
                        incoming: incoming,
                        unnamed: unnamed,
                      ),
                      flagged: unnamed,
                      ringColour: open ? p.surface2 : p.surface,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayName(t, aliases),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppText.sans,
                                    fontSize: 15,
                                    height: 1.2,
                                    fontWeight: FontWeight.w600,
                                    color: p.text,
                                  ),
                                ),
                              ),
                              if (t.note != null) ...[
                                const SizedBox(width: 6),
                                LucideIcon(
                                  Lucide.notepadText,
                                  size: 13,
                                  color: p.muted,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text.rich(
                            TextSpan(
                              children: [
                                unnamed
                                    ? TextSpan(
                                        text: 'Update merchant',
                                        style: TextStyle(
                                          color: accent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      )
                                    : TextSpan(text: style.label),
                                TextSpan(text: ' · $time'),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppText.sans,
                              fontSize: 12.5,
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      signedAmount(t),
                      style: TextStyle(
                        fontFamily: AppText.display,
                        fontSize: 16,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.16,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: incoming ? p.highlight : p.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 380),
            curve: _ease,
            alignment: Alignment.topCenter,
            child: open
                ? _TxDetail(
                    transaction: t,
                    onEdit: onEdit,
                    full: full,
                    category: category,
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _TxIcon extends StatelessWidget {
  const _TxIcon({
    required this.icon,
    required this.tone,
    required this.flagged,
    required this.ringColour,
  });

  final Lucide icon;
  final _Tone tone;
  final bool flagged;
  final Color ringColour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dark = p.isDark;
    final (List<Color> fill, Color ink) = switch (tone) {
      _Tone.pink => (
        [
          Color.fromRGBO(183, 204, 62, dark ? 0.34 : 0.22),
          const Color.fromRGBO(33, 88, 23, 0.06),
        ],
        dark ? const Color(0xFFB7CC3E) : const Color(0xFF4F6A10),
      ),
      _Tone.blue => (
        [
          Color.fromRGBO(201, 219, 90, dark ? 0.34 : 0.3),
          const Color.fromRGBO(59, 144, 26, 0.06),
        ],
        p.highlight,
      ),
      _Tone.blend => (
        [
          Color.fromRGBO(201, 219, 90, dark ? 0.3 : 0.24),
          const Color.fromRGBO(33, 88, 23, 0.22),
        ],
        p.text,
      ),
      _Tone.pearl => (
        dark
            ? const [
                Color.fromRGBO(255, 255, 255, 0.18),
                Color.fromRGBO(195, 211, 176, 0.04),
              ]
            : const [
                Color.fromRGBO(13, 36, 16, 0.1),
                Color.fromRGBO(13, 36, 16, 0.02),
              ],
        p.text,
      ),
    };
    return SizedBox.square(
      dimension: 44,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: const Alignment(-0.6, -1),
                end: const Alignment(0.6, 1),
                colors: fill,
              ),
            ),
            child: Center(child: LucideIcon(icon, size: 20, color: ink)),
          ),
          if (flagged)
            Positioned(
              top: 1,
              right: 1,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [ExsyPalette.leafLight, ExsyPalette.leafDeep],
                  ),
                  boxShadow: [BoxShadow(color: ringColour, spreadRadius: 3)],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The dropped-down part: source and direction pills with the time, the
/// note, and the actions. Lined up under the name, past the icon.
class _TxDetail extends ConsumerWidget {
  const _TxDetail({
    required this.transaction,
    required this.onEdit,
    required this.full,
    required this.category,
  });

  final LocalTransaction transaction;
  final VoidCallback onEdit;
  final bool full;
  final LocalCategory? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final t = transaction;
    final incoming = !isDebit(t);
    final package = t.appPackage;
    final appIcon = package == null
        ? null
        : ref.watch(appIconProvider(package)).value;
    final accent = p.isDark ? const Color(0xFFB7CC3E) : const Color(0xFF4F6A10);
    final when = DateFormat('EEE d MMM · h:mm a')
        .format(t.occurredAt.toLocal())
        .replaceAll('AM', 'am')
        .replaceAll('PM', 'pm');

    return Padding(
      padding: const EdgeInsets.fromLTRB(68, 0, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Pill(
                leading: appIcon != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.memory(
                          appIcon,
                          width: 15,
                          height: 15,
                          gaplessPlayback: true,
                        ),
                      )
                    : LucideIcon(
                        _sourceGlyph(t.source),
                        size: 14,
                        color: p.quiet,
                      ),
                label: sourceShortName(t),
              ),
              _Pill(
                leading: LucideIcon(
                  incoming ? Lucide.arrowDownLeft : Lucide.arrowUpRight,
                  size: 14,
                  color: incoming ? p.highlight : accent,
                ),
                label: incoming ? 'Received' : 'Paid',
              ),
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  when,
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 11.5,
                    color: p.muted,
                  ),
                ),
              ),
            ],
          ),
          if (full) ...[
            const SizedBox(height: 12),
            _Facts(transaction: t, category: category),
          ],
          if (t.note != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: LucideIcon(
                    Lucide.notepadText,
                    size: 15,
                    color: p.muted,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.note!,
                    style: TextStyle(
                      fontFamily: AppText.sans,
                      fontSize: 13,
                      height: 1.4,
                      color: p.quiet,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillButton(
                label: needsMerchant(t) ? 'Name it' : 'Edit details',
                icon: Lucide.pencil,
                onPressed: onEdit,
              ),
              PillButton(
                label: t.note == null ? 'Add note' : 'Edit note',
                icon: Lucide.notepadText,
                ghost: true,
                onPressed: () => showNoteSheet(context, t),
              ),
              if (!full)
                PillButton(
                  label: 'History',
                  icon: Lucide.history,
                  ghost: true,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          TransactionHistoryScreen(focusClientId: t.clientId),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static Lucide _sourceGlyph(String source) => switch (source) {
    'bank_sms' => Lucide.messageSquare,
    'statement_import' => Lucide.fileUp,
    'manual' => Lucide.pencil,
    _ => Lucide.smartphone,
  };
}

class _Pill extends StatelessWidget {
  const _Pill({required this.leading, required this.label});

  final Widget leading;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 28,
      padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
      decoration: BoxDecoration(
        color: p.surface3,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          leading,
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppText.sans,
              fontSize: 12,
              height: 1,
              fontWeight: FontWeight.w500,
              color: p.quiet,
            ),
          ),
        ],
      ),
    );
  }
}

/// A day's heading in a list of payments: "TODAY", "YESTERDAY", "MONDAY",
/// "28 OCT".
class DayLabel extends StatelessWidget {
  const DayLabel({
    super.key,
    required this.day,
    required this.now,
    this.first = false,
  });

  final DateTime day;
  final DateTime now;
  final bool first;

  static String text(DateTime day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final ago = today.difference(DateTime(day.year, day.month, day.day)).inDays;
    if (ago == 0) return 'Today';
    if (ago == 1) return 'Yesterday';
    if (ago < 7) return DateFormat('EEEE').format(day);
    return DateFormat('d MMM').format(day);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(4, first ? 0 : 20, 4, 10),
      child: Text(
        text(day, now).toUpperCase(),
        style: TextStyle(
          fontFamily: AppText.sans,
          fontSize: 10.5,
          height: 1,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.37,
          color: p.muted,
        ),
      ),
    );
  }
}

/// History's full facts for one payment, and the message it was read from.
class _Facts extends ConsumerWidget {
  const _Facts({required this.transaction, required this.category});

  final LocalTransaction transaction;
  final LocalCategory? category;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final t = transaction;
    final incoming = !isDebit(t);
    final raw = t.rawText?.trim() ?? '';
    final accounts =
        ref.watch(bankAccountsProvider).value ?? const <BankAccount>[];
    final account = accounts.where((a) => a.id == t.bankAccountId).firstOrNull;
    final last = ref.watch(backupStatusProvider).value?.lastBackupAt;
    final backedUp = last != null && !t.createdAt.toLocal().isAfter(last);
    final rows = <(String, String)>[
      ('Amount', formatAmount(t.amountPaise)),
      ('Category', CategoryStyle.of(category, incoming: incoming).label),
      (
        'Account',
        account == null ? 'Not matched' : '${account.bank} ••${account.digits}',
      ),
      (
        'Status',
        needsMerchant(t)
            ? 'Needs a name'
            : (isAutoCaptured(t) || t.source == 'upi_screen'
                  ? 'Recorded automatically'
                  : 'Added by hand'),
      ),
      ('Backup', backedUp ? 'Backed up' : 'Waiting for backup'),
    ];
    TextStyle k() =>
        TextStyle(fontFamily: AppText.sans, fontSize: 12, color: p.muted);
    TextStyle v() => TextStyle(
      fontFamily: AppText.sans,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: p.text,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Text(r.$1, style: k()),
                const Spacer(),
                Text(r.$2, style: v()),
              ],
            ),
          ),
        if (raw.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'ORIGINAL MESSAGE',
            style: TextStyle(
              fontFamily: AppText.sans,
              fontSize: 10,
              letterSpacing: 1.3,
              fontWeight: FontWeight.w600,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surface3.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              raw,
              style: TextStyle(
                fontFamily: AppText.sans,
                fontSize: 12,
                height: 1.5,
                color: p.quiet,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
