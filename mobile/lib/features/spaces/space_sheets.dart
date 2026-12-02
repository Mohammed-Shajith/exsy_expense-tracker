import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/sheet.dart';
import '../../data/accounts/account_matching.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../../data/sms/bank_sms_parser.dart';
import '../../data/sms/sms_capture.dart';
import '../../data/upi/upi_bridge.dart';
import 'account_display.dart';

TextStyle get _note =>
    TextStyle(color: AppColors.quiet, fontSize: 11, height: 1.5);

/// Asks for a space's name: a new space's, or a new one for [current].
Future<String?> showSpaceNameSheet(BuildContext context, {String? current}) {
  return showExsySheet<String>(
    context,
    builder: (_) => _SpaceNameSheet(current: current),
  );
}

class _SpaceNameSheet extends StatefulWidget {
  const _SpaceNameSheet({this.current});

  final String? current;

  @override
  State<_SpaceNameSheet> createState() => _SpaceNameSheetState();
}

class _SpaceNameSheetState extends State<_SpaceNameSheet> {
  late final _name = TextEditingController(text: widget.current);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the space a name.');
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final renaming = widget.current != null;
    return SheetScaffold(
      eyebrow: renaming ? 'RENAME SPACE' : 'NEW SPACE',
      title: renaming ? 'Rename ${widget.current}.' : 'Name the space.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            label: 'Name',
            child: TextField(
              controller: _name,
              autofocus: true,
              maxLength: 24,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                hintText: 'Personal, Shop, Family…',
                counterText: '',
              ),
              onSubmitted: (_) => _save(),
            ),
          ),
          if (!renaming) ...[
            const SizedBox(height: 12),
            Text(
              'A space keeps its own records. Move bank accounts into it from Spaces & accounts in Settings.',
              style: _note,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.alert, fontSize: 11),
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(
            label: renaming ? 'Save' : 'Create space',
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// Asks for an account to add by hand: its bank, and the digits its SMS
/// alerts show - what exsy matches the alerts by.
Future<AccountRef?> showAddAccountSheet(BuildContext context) {
  return showExsySheet<AccountRef>(
    context,
    builder: (_) => const _AddAccountSheet(),
  );
}

class _AddAccountSheet extends StatefulWidget {
  const _AddAccountSheet();

  @override
  State<_AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends State<_AddAccountSheet> {
  final _digits = TextEditingController();
  String? _bank;
  String? _error;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  void _save() {
    final digits = _digits.text.trim();
    if (_bank == null) {
      setState(() => _error = 'Pick your bank.');
      return;
    }
    if (digits.length < 2) {
      setState(() => _error = 'Enter at least the last 2 digits.');
      return;
    }
    Navigator.of(context).pop(AccountRef(bank: _bank!, digits: digits));
  }

  @override
  Widget build(BuildContext context) {
    return SheetScaffold(
      eyebrow: 'ADD AN ACCOUNT',
      title: 'Which account?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel(
            label: 'Bank',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final bank in BankSmsParser.knownBanks)
                  OptionChip(
                    label: bank,
                    selected: bank == _bank,
                    onTap: () => setState(() => _bank = bank),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel(
            label: 'Last digits of the account number',
            child: TextField(
              controller: _digits,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              style: AppText.monoBold(15, color: AppColors.foreground),
              decoration: const InputDecoration(hintText: '0469'),
              onSubmitted: (_) => _save(),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "As your bank's SMS alerts show it: \"A/c XX0469\" is 0469, \"a/c XXXXX42\" is 42.",
            style: _note,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.alert, fontSize: 11),
            ),
          ],
          const SizedBox(height: 24),
          PrimaryButton(label: 'Add account', onPressed: _save),
        ],
      ),
    );
  }
}

/// Moves a bank account to another space, or starts or stops tracking it.
/// Returns a confirmation once something changed.
Future<String?> showAccountSheet(BuildContext context, BankAccount account) {
  return showExsySheet<String>(
    context,
    builder: (_) => _AccountSheet(account: account),
  );
}

class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet({required this.account});

  final BankAccount account;

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  bool _busy = false;

  Future<void> _apply(
    Future<void> Function() change,
    String confirmation,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    await change();
    if (mounted) Navigator.of(context).pop(confirmation);
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final service = ref.read(accountsServiceProvider);
    final spaces = ref.watch(spacesProvider).value ?? const <Space>[];
    final home = spaces.where((s) => s.id == account.spaceId).firstOrNull;
    final others = [
      for (final s in spaces)
        if (s.id != account.spaceId) s,
    ];
    final since = DateFormat('d MMMM')
        .format(SmsCapture.backfillStart(DateTime.now()))
        .replaceAll(' ', '\u00A0');

    return SheetScaffold(
      eyebrow: 'BANK ACCOUNT',
      title: account.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            home != null
                ? 'Tracked in ${home.name}.'
                : account.pending
                ? 'Seen in a new alert - not tracked yet.'
                : 'Not tracked - its alerts are ignored.',
            style: const TextStyle(fontSize: 13),
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 20),
            FieldLabel(
              label: home != null ? 'Move to' : 'Track in',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final space in others)
                    OptionChip(
                      label: space.name,
                      selected: false,
                      onTap: () => _apply(
                        () => service.trackAccount(account.id, space.id),
                        home != null
                            ? '${account.label} moved to ${space.name}'
                            : 'Tracking ${account.label} in ${space.name}',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              home != null
                  ? 'Its payments move with it.'
                  : 'Its payments since $since come in.',
              style: _note,
            ),
          ],
          if (home != null || account.pending) ...[
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerLeft,
              child: CompactButton(
                label: home != null ? 'STOP TRACKING' : "DON'T TRACK",
                filled: false,
                onPressed: () => _apply(
                  () => service.ignoreAccount(account.id),
                  '${account.label} is not tracked',
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Its alerts are ignored from then on. Payments already saved are hidden, not deleted.',
              style: _note,
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: 20),
            LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.primary,
              backgroundColor: AppColors.line,
            ),
          ],
        ],
      ),
    );
  }
}

/// Picks the account [app]'s "money received" notifications are filed
/// under. Returns a confirmation once set.
Future<String?> showReceivingAccountSheet(BuildContext context, UpiApp app) {
  return showExsySheet<String>(
    context,
    builder: (_) => _ReceivingAccountSheet(app: app),
  );
}

class _ReceivingAccountSheet extends ConsumerWidget {
  const _ReceivingAccountSheet({required this.app});

  final UpiApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = [
      for (final a
          in ref.watch(bankAccountsProvider).value ?? const <BankAccount>[])
        if (a.spaceId != null) a,
    ];
    final spaceNames = {
      for (final s in ref.watch(spacesProvider).value ?? const <Space>[])
        s.id: s.name,
    };
    final chosen =
        (ref.watch(upiAppAccountsProvider).value ??
        const <String, String>{})[app.package];

    return SheetScaffold(
      eyebrow: 'MONEY RECEIVED',
      title: app.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Which account does ${app.name} receive money into? Its "money received" notifications rarely say, '
            "so they're filed under the one you pick.",
            style: _note,
          ),
          const SizedBox(height: 16),
          for (final account in accounts)
            ChoiceRow(
              title: account.label,
              subtitle: spaceNames[account.spaceId],
              selected: account.id == chosen,
              onTap: () async {
                await ref
                    .read(accountsServiceProvider)
                    .setReceivingAccount(app.package, account.id);
                if (context.mounted)
                  Navigator.of(context)
                      .pop('${app.name} money goes to ${account.label}');
              },
            ),
        ],
      ),
    );
  }
}

/// One of a list of choices in a sheet - a space, an account - with a check
/// on the one picked.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.08)
              : AppColors.input,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: selected ? AppColors.primary : AppColors.line,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: TextStyle(
                              color: AppColors.mutedForeground,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 10),
                    LucideIcon(
                      Lucide.check,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
