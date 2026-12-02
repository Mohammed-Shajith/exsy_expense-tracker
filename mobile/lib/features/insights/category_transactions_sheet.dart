import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/sheet.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../transactions/category_style.dart';
import '../transactions/history_screen.dart';
import '../transactions/transaction_display.dart';

/// This month's spending in one category, as a sheet over Insights. Each
/// payment opens on the History page, dropped down with its details and
/// editor.
/// A null [categoryId] lists the uncategorized payments.
Future<void> showCategoryTransactionsSheet(
  BuildContext context, {
  required String? categoryId,
  DateTime? month,
}) {
  return showExsySheet<void>(
    context,
    builder: (_) =>
        _CategoryTransactionsSheet(categoryId: categoryId, month: month),
  );
}

class _CategoryTransactionsSheet extends ConsumerWidget {
  const _CategoryTransactionsSheet({required this.categoryId, this.month});

  final String? categoryId;

  /// The month to list; this one when null.
  final DateTime? month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = month ?? DateTime.now();
    final categories =
        ref.watch(categoriesStreamProvider).value ?? const <LocalCategory>[];
    final category = categories.where((c) => c.id == categoryId).firstOrNull;
    final style = categoryId == null
        ? CategoryStyle.uncategorized
        : CategoryStyle.of(category);
    final aliases =
        ref.watch(merchantAliasesProvider).value ?? const <String, String>{};
    final payments = [
      for (final t
          in ref.watch(spaceTransactionsProvider).value ??
              const <LocalTransaction>[])
        if (isDebit(t) &&
            t.categoryId == categoryId &&
            t.occurredAt.toLocal().year == now.year &&
            t.occurredAt.toLocal().month == now.month)
          t,
    ];
    final total = payments.fold<int>(0, (sum, t) => sum + t.amountPaise);

    void openInHistory(LocalTransaction t) {
      final navigator = Navigator.of(context);
      navigator.pop();
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => TransactionHistoryScreen(focusClientId: t.clientId),
        ),
      );
    }

    return SheetScaffold(
      eyebrow:
          'THIS MONTH · ${formatRupees(total)} · ${payments.length} PAYMENT${payments.length == 1 ? '' : 'S'}',
      title: '${style.label}.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (categoryId == null) ...[
            Text(
              'No category has been picked for these yet. Add a note or choose a category and they move '
              'to where they belong.',
              style: TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 11,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (payments.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Nothing left in here.',
                style: TextStyle(
                  color: AppColors.mutedForeground,
                  fontSize: 12,
                ),
              ),
            ),
          for (final t in payments)
            InkWell(
              onTap: () => openInHistory(t),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: Row(
                  children: [
                    CategoryIconBox(style: style),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName(t, aliases),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${relativeDay(t.occurredAt.toLocal(), now)}  ·  ${sourceLabel(t.source)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.mutedForeground,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          signedAmount(t),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Anything still missing its payee or category gets
                        // the lime nudge; the rest just link to their row.
                        needsMerchant(t) || t.categoryId == null
                            ? CompactButton(
                                label: 'ADD DETAILS',
                                onPressed: () => openInHistory(t),
                              )
                            : CompactButton(
                                label: 'VIEW',
                                onPressed: () => openInHistory(t),
                                filled: false,
                              ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
