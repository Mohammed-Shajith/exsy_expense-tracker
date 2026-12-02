import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/sheet.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import 'transaction_display.dart';

/// The user's own note on one transaction - "Soap and shampoo for Anil" -
/// opened from the notepad button under it.
Future<void> showNoteSheet(BuildContext context, LocalTransaction transaction) {
  return showExsySheet<void>(
    context,
    builder: (_) => _NoteSheet(transaction: transaction),
  );
}

class _NoteSheet extends ConsumerStatefulWidget {
  const _NoteSheet({required this.transaction});

  final LocalTransaction transaction;

  @override
  ConsumerState<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends ConsumerState<_NoteSheet> {
  late final _note = TextEditingController(text: widget.transaction.note ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await ref
        .read(transactionRepositoryProvider)
        .setNote(clientId: widget.transaction.clientId, note: _note.text);
    if (!mounted) return;
    showToast(
      context,
      _note.text.trim().isEmpty ? 'Note removed' : 'Note saved',
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final aliases =
        ref.watch(merchantAliasesProvider).value ?? const <String, String>{};
    return SheetScaffold(
      eyebrow: 'NOTE · ${signedAmount(t)}',
      title: displayName(t, aliases),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoteField(controller: _note, autofocus: true),
          const SizedBox(height: 20),
          PrimaryButton(label: 'Save note', loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

/// A notepad-marked box for what a payment was really for.
class NoteField extends StatelessWidget {
  const NoteField({
    super.key,
    required this.controller,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      minLines: 2,
      maxLines: 5,
      maxLength: 300,
      textCapitalization: TextCapitalization.sentences,
      style: const TextStyle(fontSize: 13, height: 1.4),
      decoration: InputDecoration(
        hintText: 'What was it for? e.g. Soap and shampoo for Anil',
        prefixIcon: Padding(
          padding: EdgeInsets.only(left: 12, right: 8, bottom: 20),
          child: LucideIcon(
            Lucide.notepadText,
            size: 18,
            color: AppColors.mutedForeground,
          ),
        ),
        prefixIconConstraints: BoxConstraints(minWidth: 38, minHeight: 18),
        counterStyle: TextStyle(color: AppColors.mutedForeground, fontSize: 9),
      ),
    );
  }
}

/// The note under a transaction's details, when it has one.
class NoteLine extends StatelessWidget {
  const NoteLine({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 1),
          child: LucideIcon(
            Lucide.notepadText,
            size: 14,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            note,
            style: TextStyle(
              color: AppColors.foreground,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}
