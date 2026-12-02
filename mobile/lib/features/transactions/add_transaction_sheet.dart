import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/sheet.dart';
import '../../data/app_providers.dart';
import '../../data/categories/category_suggester.dart';
import '../../data/local/app_database.dart';
import 'category_picker.dart';
import 'note_sheet.dart';

/// Opens the manual add-transaction sheet and returns a confirmation to
/// show once it's saved, or null if it was dismissed. Bank SMS captures
/// save automatically instead of going through this (see SmsCapture) - this
/// is only for entries the user starts themselves.
Future<String?> showAddTransactionSheet(BuildContext context) {
  return showExsySheet<String>(
    context,
    builder: (_) => const _AddTransactionSheet(),
  );
}

class _AddTransactionSheet extends ConsumerStatefulWidget {
  const _AddTransactionSheet();

  @override
  ConsumerState<_AddTransactionSheet> createState() =>
      _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<_AddTransactionSheet> {
  final _amountController = TextEditingController();
  late final _merchantController = TextEditingController()
    ..addListener(_suggestCategory);
  final _noteController = TextEditingController();
  String _direction = 'debit';
  String? _categoryId;
  bool _categoryManuallySelected = false;
  bool _saving = false;
  String? _error;

  bool get _isDebit => _direction == 'debit';

  void _suggestCategory() {
    if (_categoryManuallySelected || !mounted) return;
    final categories = ref.read(categoriesStreamProvider).value ?? [];
    final suggestion = CategorySuggester.suggest(
      _merchantController.text,
      categories,
    );
    if (suggestion?.id != _categoryId) {
      setState(() => _categoryId = suggestion?.id);
    }
  }

  @override
  void dispose() {
    _merchantController.removeListener(_suggestCategory);
    _amountController.dispose();
    _merchantController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', ''),
    );
    if (amount == null || !amount.isFinite || amount <= 0) {
      setState(() => _error = 'Enter an amount above ₹0.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final merchant = _merchantController.text.trim();
    await ref
        .read(transactionRepositoryProvider)
        .addManualTransaction(
          amountPaise: (amount * 100).round(),
          direction: _direction,
          merchant: merchant.isEmpty ? null : merchant,
          categoryId: _categoryId,
          occurredAt: DateTime.now(),
          spaceId: ref.read(currentSpaceProvider)?.id,
          note: _noteController.text,
        );
    if (mounted)
      Navigator.of(context).pop(_isDebit ? 'Expense added' : 'Money in added');
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesStreamProvider).value ?? const <LocalCategory>[];
    // Categories may still be loading (e.g. right after first login) when
    // this sheet opens; catch up once they arrive.
    ref.listen(categoriesStreamProvider, (previous, next) {
      if ((previous?.value ?? const []).isEmpty &&
          (next.value ?? const []).isNotEmpty) {
        _suggestCategory();
      }
    });

    return SheetScaffold(
      eyebrow: 'NEW TRANSACTION',
      title: _isDebit ? 'Add an expense.' : 'Add money in.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChoiceToggle<String>(
            options: const [
              (value: 'debit', label: 'Money out', icon: Lucide.arrowUpRight),
              (value: 'credit', label: 'Money in', icon: Lucide.arrowDownLeft),
            ],
            selected: _direction,
            onChanged: (value) => setState(() => _direction = value),
          ),
          const SizedBox(height: 14),
          FieldLabel(
            label: 'Merchant',
            child: TextField(
              controller: _merchantController,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: _isDebit ? 'Where did you spend?' : 'Who paid you?',
              ),
            ),
          ),
          const SizedBox(height: 14),
          FieldLabel(
            label: 'Amount (₹)',
            child: TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(hintText: '0'),
            ),
          ),
          const SizedBox(height: 14),
          FieldLabel(
            label: 'Category',
            child: CategoryPicker(
              categories: categories,
              value: _categoryId,
              incoming: !_isDebit,
              onChanged: (id) => setState(() {
                _categoryManuallySelected = true;
                _categoryId = id;
              }),
            ),
          ),
          const SizedBox(height: 14),
          FieldLabel(
            label: 'Note',
            child: NoteField(controller: _noteController),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.alert, fontSize: 11),
            ),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: _isDebit ? 'Add expense' : 'Add money in',
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
