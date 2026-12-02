import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_text.dart';
import '../../core/theme/exsy_palette.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/sheet.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import 'account_display.dart';
import 'space_sheets.dart';
import 'spaces_screen.dart';

/// The space on screen, as a small pill with a green swatch; tapping it
/// switches spaces.
class SpacePill extends ConsumerWidget {
  const SpacePill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final space = ref.watch(currentSpaceProvider);
    if (space == null) return const SizedBox.shrink();
    final p = context.palette;
    return Semantics(
      button: true,
      label: 'Space: ${space.name}. Switch space',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => showSpaceSwitcher(context),
        child: Container(
          height: 28,
          padding: const EdgeInsets.fromLTRB(5, 0, 8, 0),
          decoration: BoxDecoration(
            color: p.surface2,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [p.gold[0], p.gold[1], p.gold[2]],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Text(
                  space.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppText.sans,
                    fontSize: 12,
                    height: 1,
                    fontWeight: FontWeight.w500,
                    color: p.quiet,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              LucideIcon(Lucide.chevronDown, size: 14, color: p.quiet),
            ],
          ),
        ),
      ),
    );
  }
}

/// Switches which space's records are on screen, or starts a new space.
Future<void> showSpaceSwitcher(BuildContext context) {
  return showExsySheet<void>(context, builder: (_) => const _SpaceSwitcher());
}

class _SpaceSwitcher extends ConsumerWidget {
  const _SpaceSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spaces = ref.watch(spacesProvider).value ?? const <Space>[];
    final current = ref.watch(currentSpaceProvider);
    final accounts =
        ref.watch(bankAccountsProvider).value ?? const <BankAccount>[];
    final service = ref.read(accountsServiceProvider);

    return SheetScaffold(
      eyebrow: 'SPACES',
      title: 'Which records?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final space in spaces)
            ChoiceRow(
              title: space.name,
              subtitle: _accountsIn(space, accounts),
              selected: space.id == current?.id,
              onTap: () {
                service.setCurrentSpace(space.id);
                Navigator.of(context).pop();
              },
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CompactButton(
                label: 'NEW SPACE',
                filled: false,
                onPressed: () async {
                  final name = await showSpaceNameSheet(context);
                  if (name == null) return;
                  await service.setCurrentSpace(
                    await service.createSpace(name),
                  );
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
              CompactButton(
                label: 'SPACES & ACCOUNTS',
                filled: false,
                onPressed: () {
                  final navigator = Navigator.of(context);
                  navigator.pop();
                  navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SpacesScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _accountsIn(Space space, List<BankAccount> accounts) {
    final names = [
      for (final a in accounts)
        if (a.spaceId == space.id) a.label,
    ];
    return names.isEmpty ? 'No bank accounts yet' : names.join('  ·  ');
  }
}
