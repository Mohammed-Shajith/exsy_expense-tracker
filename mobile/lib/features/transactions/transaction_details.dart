import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import 'category_style.dart';
import 'history_screen.dart';
import 'note_sheet.dart';
import 'source_badge.dart';
import 'transaction_display.dart';

final _detailDateFormat = DateFormat('d MMM yyyy, h:mm a');

/// Everything known about one transaction, shown when its row drops down
/// on the History page and a month's list: category, time, direction,
/// where it came from, whether it's backed up, and the original bank SMS or
/// notification text. Home shows [CompactTransactionDetails] instead.
class TransactionDetails extends StatelessWidget {
  const TransactionDetails({
    super.key,
    required this.transaction,
    required this.category,
    required this.aliases,
    required this.onEdit,
  });

  final LocalTransaction transaction;
  final LocalCategory? category;
  final Map<String, String> aliases;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final incoming = !isDebit(t);
    final raw = t.rawText?.trim() ?? '';
    final merchant = t.merchant?.trim() ?? '';
    final nicknamed = nicknameFor(t, aliases) != null;
    // What's still missing, if anything, becomes the lime call to action.
    final missing = needsMerchant(t)
        ? 'ADD MERCHANT NAME'
        : (!incoming && t.categoryId == null ? 'ADD DETAILS' : null);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailLine(
            label: 'Amount',
            value: Text(signedAmount(t)),
            first: true,
          ),
          // The row shows the nickname; the payee as captured lives here.
          if (nicknamed) DetailLine(label: 'Paid to', value: Text(merchant)),
          DetailLine(
            label: 'Category',
            value: Text(CategoryStyle.of(category, incoming: incoming).label),
          ),
          DetailLine(
            label: 'Date & time',
            value: Text(_detailDateFormat.format(t.occurredAt.toLocal())),
          ),
          DetailLine(
            label: 'Direction',
            value: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LucideIcon(
                  incoming ? Lucide.arrowDownLeft : Lucide.arrowUpRight,
                  size: 14,
                ),
                Text(incoming ? ' Money in' : ' Money out'),
              ],
            ),
          ),
          DetailLine(label: 'Source', value: Text(sourceLabel(t.source))),
          DetailLine(
            label: 'Backup',
            value: _BackupState(transaction: t),
          ),
          if (t.note != null) ...[
            const SizedBox(height: 10),
            NoteLine(note: t.note!),
            const SizedBox(height: 4),
          ],
          if (raw.isNotEmpty) ...[
            const SizedBox(height: 10),
            FieldLabel(
              label: 'Original message',
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.input,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: AppColors.line),
                ),
                child: Text(
                  raw,
                  style: TextStyle(
                    color: AppColors.quiet,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          _Actions(transaction: t, missing: missing, onEdit: onEdit),
        ],
      ),
    );
  }
}

/// "Backed up" once the last backup was made after this was recorded.
class _BackupState extends ConsumerWidget {
  const _BackupState({required this.transaction});

  final LocalTransaction transaction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(backupStatusProvider).value?.lastBackupAt;
    final backedUp =
        last != null && !transaction.createdAt.toLocal().isAfter(last);
    return Text(backedUp ? 'Backed up' : 'Waiting for backup');
  }
}

/// "EDIT DETAILS" (or what's missing), the notepad and - on Home, where
/// the details are brief - the way to this transaction's full record in
/// History.
class _Actions extends StatelessWidget {
  const _Actions({
    required this.transaction,
    required this.missing,
    required this.onEdit,
    this.showHistory = false,
  });

  final LocalTransaction transaction;
  final String? missing;
  final VoidCallback onEdit;
  final bool showHistory;

  @override
  Widget build(BuildContext context) {
    final label = missing;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        label != null
            ? CompactButton(label: label, onPressed: onEdit)
            : CompactButton(
                label: 'EDIT DETAILS',
                onPressed: onEdit,
                filled: false,
              ),
        CompactButton(
          label: transaction.note == null ? 'ADD NOTE' : 'EDIT NOTE',
          icon: Lucide.notepadText,
          filled: false,
          onPressed: () => showNoteSheet(context, transaction),
        ),
        if (showHistory)
          CompactButton(
            label: 'HISTORY',
            icon: Lucide.history,
            filled: false,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TransactionHistoryScreen(
                  focusClientId: transaction.clientId,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A transaction in brief, as its row drops down on Home: where it came
/// from (the app's icon, or SMS) and which way the money went on the left,
/// when on the right - the row above already shows the amount and
/// category. HISTORY opens its full record there.
class CompactTransactionDetails extends StatelessWidget {
  const CompactTransactionDetails({
    super.key,
    required this.transaction,
    required this.onEdit,
  });

  final LocalTransaction transaction;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final incoming = !isDebit(t);
    final missing = needsMerchant(t)
        ? 'ADD MERCHANT NAME'
        : (!incoming && t.categoryId == null ? 'ADD DETAILS' : null);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SourceBadge(transaction: t),
              const SizedBox(width: 8),
              Semantics(
                label: incoming ? 'Money in' : 'Money out',
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: incoming
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: incoming ? AppColors.limeDim : AppColors.line,
                    ),
                  ),
                  child: LucideIcon(
                    incoming ? Lucide.arrowDownLeft : Lucide.arrowUpRight,
                    size: 14,
                    color: incoming ? AppColors.primary : AppColors.foreground,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _detailDateFormat.format(t.occurredAt.toLocal()),
                style: TextStyle(
                  color: AppColors.foreground,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (t.note != null) ...[
            const SizedBox(height: 12),
            NoteLine(note: t.note!),
          ],
          const SizedBox(height: 14),
          _Actions(
            transaction: t,
            missing: missing,
            onEdit: onEdit,
            showHistory: true,
          ),
        ],
      ),
    );
  }
}

/// A label/value row with a hairline above it (`.detail-line`).
class DetailLine extends StatelessWidget {
  const DetailLine({
    super.key,
    required this.label,
    required this.value,
    this.first = false,
  });

  final String label;
  final Widget value;

  /// The first line has no rule above it.
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(color: AppColors.mutedForeground, fontSize: 11),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: AppColors.foreground,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.right,
                child: IconTheme.merge(
                  data: IconThemeData(color: AppColors.foreground),
                  child: value,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
