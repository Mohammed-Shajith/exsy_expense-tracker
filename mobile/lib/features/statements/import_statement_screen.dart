import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../data/app_providers.dart';
import '../../data/statements/statement_parser.dart';
import '../transactions/transaction_display.dart';

final _dateFormat = DateFormat('d MMM yyyy');

class _ReviewRow {
  _ReviewRow({
    required this.row,
    required this.selected,
    required this.isDuplicate,
  });

  final ParsedStatementRow row;
  bool selected;
  final bool isDuplicate;
}

class ImportStatementScreen extends ConsumerStatefulWidget {
  const ImportStatementScreen({super.key});

  @override
  ConsumerState<ImportStatementScreen> createState() =>
      _ImportStatementScreenState();
}

class _ImportStatementScreenState extends ConsumerState<ImportStatementScreen> {
  bool _loading = false;
  bool _importing = false;
  String? _error;
  List<_ReviewRow>? _reviewRows;

  Future<void> _pickFile() async {
    setState(() {
      _loading = true;
      _error = null;
      _reviewRows = null;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (file == null) {
        setState(() => _loading = false);
        return;
      }

      final bytes = await file.readAsBytes();
      final content = utf8.decode(bytes, allowMalformed: true);
      final parsed = StatementParser.parseCsv(content);
      final existing = await ref.read(databaseProvider).allTransactionsOnce();

      final reviewRows = parsed.map((row) {
        final isDuplicate = existing.any(
          (t) =>
              t.direction == row.direction &&
              t.amountPaise == row.amountPaise &&
              _sameDay(t.occurredAt, row.date),
        );
        return _ReviewRow(
          row: row,
          selected: !isDuplicate,
          isDuplicate: isDuplicate,
        );
      }).toList();

      setState(() {
        _reviewRows = reviewRows;
        _loading = false;
      });
    } on StatementParseException catch (e) {
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = "Couldn't read that file. Make sure it's a CSV export.";
        _loading = false;
      });
    }
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _import() async {
    final rows = _reviewRows;
    if (rows == null) return;

    setState(() => _importing = true);
    final repository = ref.read(transactionRepositoryProvider);
    final spaceId = ref.read(currentSpaceProvider)?.id;
    for (final review in rows.where((r) => r.selected)) {
      await repository.addTransaction(
        amountPaise: review.row.amountPaise,
        direction: review.row.direction,
        merchant: review.row.description,
        occurredAt: review.row.date,
        source: 'statement_import',
        spaceId: spaceId,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _reviewRows;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SquareIconButton(
                  icon: Lucide.arrowLeft,
                  label: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(child: rows == null ? _buildPicker() : _buildReview(rows)),
          ],
        ),
      ),
    );
  }

  Widget _buildPicker() {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(25, 28, 25, 32),
      child: Reveal.fadeUp(
        duration: Duration(milliseconds: 350),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageIntro(
              eyebrow: 'BANK STATEMENT',
              lead: 'Bring in',
              accent: 'your history.',
            ),
            Text(
              "Export a transaction history CSV from your bank's net banking or your UPI app, then pick "
              'it here. exsy skips anything that already looks like a transaction it has.',
              style: TextStyle(
                color: AppColors.mutedForeground,
                fontSize: 12,
                height: 1.6,
              ),
            ),
            SizedBox(height: 24),
            PrimaryButton(
              label: 'Choose CSV file',
              icon: Lucide.fileUp,
              loading: _loading,
              onPressed: _pickFile,
            ),
            if (_error != null) ...[
              SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: AppColors.alert, fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReview(List<_ReviewRow> rows) {
    final selected = rows.where((r) => r.selected).toList();
    final selectedTotal = selected.fold<int>(
      0,
      (sum, r) => sum + r.row.amountPaise,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(25, 24, 25, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${rows.length} FOUND · ${selected.length} SELECTED · ${formatRupees(selectedTotal)}',
                style: AppText.label,
              ),
              SizedBox(height: 5),
              TitleWithPeriod('Review'),
              const SizedBox(height: 10),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final review = rows[index];
              return _ReviewTile(
                review: review,
                onToggle: () =>
                    setState(() => review.selected = !review.selected),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
          child: PrimaryButton(
            label:
                'Import ${selected.length} transaction${selected.length == 1 ? '' : 's'}',
            loading: _importing,
            onPressed: selected.isEmpty ? null : _import,
          ),
        ),
      ],
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review, required this.onToggle});

  final _ReviewRow review;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final row = review.row;
    final isDebit = row.direction == 'debit';
    final description = row.description?.trim() ?? '';
    return InkWell(
      onTap: onToggle,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: review.selected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: review.selected ? AppColors.primary : AppColors.line,
                  width: 1.5,
                ),
              ),
              child: review.selected
                  ? LucideIcon(
                      Lucide.check,
                      size: 14,
                      strokeWidth: 3,
                      color: AppColors.onPrimary,
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    description.isEmpty ? 'Unknown' : description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: _dateFormat.format(row.date)),
                        if (review.isDuplicate)
                          const TextSpan(
                            text: '  ·  Possible duplicate',
                            style: TextStyle(color: AppColors.alert),
                          ),
                      ],
                    ),
                    style: TextStyle(
                      color: AppColors.mutedForeground,
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${isDebit ? '−' : '+'}${formatAmount(row.amountPaise)}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isDebit ? AppColors.foreground : AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
