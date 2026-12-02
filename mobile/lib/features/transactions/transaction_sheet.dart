import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/categories/category_suggester.dart';
import '../../data/local/app_database.dart';
import 'category_picker.dart';
import 'note_sheet.dart';
import 'transaction_display.dart';

/// Edits one transaction's nickname, note and category. The payee's name
/// stays as exsy recorded it; it's typed here only when the capture had
/// none, or for a transaction added by hand.
Future<void> showEditTransactionSheet(
  BuildContext context,
  LocalTransaction transaction,
) {
  return showExsySheet<void>(
    context,
    builder: (_) => _EditTransactionSheet(transaction: transaction),
  );
}

class _EditTransactionSheet extends ConsumerStatefulWidget {
  const _EditTransactionSheet({required this.transaction});

  final LocalTransaction transaction;

  @override
  ConsumerState<_EditTransactionSheet> createState() =>
      _EditTransactionSheetState();
}

class _EditTransactionSheetState extends ConsumerState<_EditTransactionSheet> {
  late final _merchantController = TextEditingController(
    text: widget.transaction.merchant ?? '',
  )..addListener(_suggestCategory);
  late final _nicknameController = TextEditingController(
    text:
        nicknameFor(
          widget.transaction,
          ref.read(merchantAliasesProvider).value ?? const {},
        ) ??
        '',
  );
  late final _noteController = TextEditingController(
    text: widget.transaction.note ?? '',
  );
  late String? _categoryId = widget.transaction.categoryId;
  bool _categoryPicked = false;
  bool _saving = false;
  String? _error;

  /// Typing a merchant or note fills in an empty category when it's
  /// recognisable ("swiggy" is Food) - never overriding one already set or
  /// picked here.
  void _suggestCategory() {
    if (_categoryPicked || widget.transaction.categoryId != null || !mounted)
      return;
    final categories =
        ref.read(categoriesStreamProvider).value ?? const <LocalCategory>[];
    final suggestion = CategorySuggester.suggest(
      _merchantController.text,
      categories,
    );
    if (suggestion?.id != _categoryId)
      setState(() => _categoryId = suggestion?.id);
  }

  @override
  void dispose() {
    _merchantController.removeListener(_suggestCategory);
    _merchantController.dispose();
    _nicknameController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = widget.transaction;
    final merchant = canEditName(t)
        ? _merchantController.text.trim()
        : (t.merchant ?? '').trim();
    final nickname = _nicknameController.text.trim();
    if (merchant.isEmpty && nickname.isNotEmpty) {
      setState(
        () => _error =
            'Add the merchant first - the nickname is kept for that name.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final merchantOrNull = merchant.isEmpty ? null : merchant;
      final note = _noteController.text.trim();
      if (note != (t.note ?? '')) {
        await ref
            .read(transactionRepositoryProvider)
            .setNote(clientId: t.clientId, note: note);
      }
      if (merchantOrNull != t.merchant || _categoryId != t.categoryId) {
        await ref
            .read(transactionRepositoryProvider)
            .updateDetails(
              clientId: t.clientId,
              merchant: merchantOrNull,
              categoryId: _categoryId,
            );
      }
      if (merchantOrNull != null) {
        final db = ref.read(databaseProvider);
        final current =
            (ref.read(merchantAliasesProvider).value ??
            const {})[merchantOrNull];
        if (nickname.isNotEmpty && nickname != current) {
          await db.setMerchantAlias(
            rawMerchant: merchantOrNull,
            nickname: nickname,
          );
        } else if (nickname.isEmpty && current != null) {
          await db.removeMerchantAlias(merchantOrNull);
        }
      }
      if (!mounted) return;
      showToast(context, 'Saved');
      Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Saving transaction ${t.clientId} failed: $e');
      if (mounted) {
        setState(() {
          _saving = false;
          _error = "Couldn't save that - try again.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final aliases = ref.watch(merchantAliasesProvider).value ?? const {};
    final categories =
        ref.watch(categoriesStreamProvider).value ?? const <LocalCategory>[];
    final incoming = !isDebit(t);

    return SheetScaffold(
      eyebrow: 'EDIT TRANSACTION',
      title: displayName(t, aliases),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            signedAmount(t),
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 35,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 23),
          FieldLabel(
            label: partyLabel(t),
            child: canEditName(t)
                ? TextField(
                    controller: _merchantController,
                    autofocus: needsMerchant(t),
                    textCapitalization: TextCapitalization.words,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: incoming
                          ? 'Who paid you?'
                          : 'Who was this paid to?',
                    ),
                  )
                : _RecordedName(name: t.merchant ?? ''),
          ),
          if (!canEditName(t)) ...[
            const SizedBox(height: 6),
            Text(
              'As recorded. Say what it was for in the note below.',
              style: TextStyle(color: AppColors.mutedForeground, fontSize: 10),
            ),
          ],
          const SizedBox(height: 14),
          FieldLabel(
            label: 'Nickname',
            child: TextField(
              controller: _nicknameController,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(hintText: 'e.g. Tea money'),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Shown instead of the merchant on every payment to this same account.',
            style: TextStyle(color: AppColors.mutedForeground, fontSize: 10),
          ),
          const SizedBox(height: 14),
          FieldLabel(
            label: 'Note',
            child: NoteField(controller: _noteController),
          ),
          const SizedBox(height: 8),
          FieldLabel(
            label: 'Category',
            child: CategoryPicker(
              categories: categories,
              value: _categoryId,
              incoming: incoming,
              onChanged: (id) => setState(() {
                _categoryPicked = true;
                _categoryId = id;
              }),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.alert, fontSize: 11),
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(
            label: 'Save changes',
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// The payee's name as captured, shown but not editable.
class _RecordedName extends StatelessWidget {
  const _RecordedName({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      decoration: BoxDecoration(
        color: AppColors.input.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.line),
      ),
      child: Text(name, style: TextStyle(color: AppColors.quiet, fontSize: 13)),
    );
  }
}
