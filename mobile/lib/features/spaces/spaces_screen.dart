import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/headings.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/status_bar_scrim.dart';
import '../../core/widgets/tile.dart';
import '../../core/widgets/toast.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../../data/upi/upi_bridge.dart';
import 'account_display.dart';
import 'space_sheets.dart';

TextStyle get _note =>
    TextStyle(color: AppColors.quiet, fontSize: 11, height: 1.5);

/// Settings → Spaces & accounts: each space and the bank accounts it
/// tracks, the accounts left out, and which account each UPI app's
/// received money is filed under.
class SpacesScreen extends ConsumerWidget {
  const SpacesScreen({super.key});

  Future<void> _newSpace(BuildContext context, WidgetRef ref) async {
    final name = await showSpaceNameSheet(context);
    if (name == null) return;
    await ref.read(accountsServiceProvider).createSpace(name);
    if (context.mounted)
      showToast(context, '$name created - move accounts into it below');
  }

  /// Added to the space on screen; it can be moved from here after.
  Future<void> _addAccount(BuildContext context, WidgetRef ref) async {
    final space = ref.read(currentSpaceProvider);
    final account = await showAddAccountSheet(context);
    if (account == null || space == null) return;
    await ref
        .read(accountsServiceProvider)
        .addAccount(account, spaceId: space.id);
    if (context.mounted)
      showToast(
        context,
        '${accountLabel(account.bank, account.digits)} added to ${space.name}',
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spaces = ref.watch(spacesProvider).value ?? const <Space>[];
    final accounts =
        ref.watch(bankAccountsProvider).value ?? const <BankAccount>[];
    final current = ref.watch(currentSpaceProvider);
    final counts = <String, int>{};
    for (final t
        in ref.watch(transactionsStreamProvider).value ??
            const <LocalTransaction>[]) {
      final id = t.bankAccountId;
      if (id != null) counts[id] = (counts[id] ?? 0) + 1;
    }
    final untracked = [
      for (final a in accounts)
        if (a.spaceId == null) a,
    ];
    final tracked = [
      for (final a in accounts)
        if (a.spaceId != null) a,
    ];

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverSafeArea(
                bottom: false,
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
                  sliver: SliverToBoxAdapter(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SquareIconButton(
                        icon: Lucide.arrowLeft,
                        label: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  25,
                  28,
                  25,
                  40 + MediaQuery.paddingOf(context).bottom,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const PageIntro(
                        eyebrow: 'SPACES & ACCOUNTS',
                        lead: 'Keep money',
                        accent: 'apart.',
                      ),
                      Text(
                        "Each space keeps its own records. A bank account's payments go to the space it's in - move "
                        'the account, and its payments move with it.',
                        style: _note,
                      ),
                      const SizedBox(height: 28),
                      for (final space in spaces) ...[
                        _SpaceSection(
                          space: space,
                          accounts: [
                            for (final a in accounts)
                              if (a.spaceId == space.id) a,
                          ],
                          counts: counts,
                          onScreen: space.id == current?.id,
                        ),
                        const SizedBox(height: 22),
                      ],
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          CompactButton(
                            label: 'NEW SPACE',
                            filled: false,
                            onPressed: () => _newSpace(context, ref),
                          ),
                          CompactButton(
                            label: 'ADD AN ACCOUNT',
                            filled: false,
                            onPressed: () => _addAccount(context, ref),
                          ),
                        ],
                      ),
                      if (untracked.isNotEmpty) ...[
                        const SizedBox(height: 36),
                        TitleWithPeriod('Not tracked', style: _sectionTitle),
                        const SizedBox(height: 6),
                        Text(
                          'Alerts from these are ignored, and their payments stay out of every space.',
                          style: _note,
                        ),
                        const SizedBox(height: 14),
                        for (final account in untracked)
                          _AccountRow(
                            account: account,
                            count: counts[account.id] ?? 0,
                            status: account.pending ? 'NEW' : null,
                          ),
                      ],
                      if (tracked.length > 1) ...[
                        const SizedBox(height: 36),
                        _ReceivingSection(accounts: tracked),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          const StatusBarScrim(),
        ],
      ),
    );
  }
}

TextStyle get _sectionTitle => TextStyle(
  fontFamily: AppText.sans,
  fontSize: 19,
  fontWeight: FontWeight(750),
  letterSpacing: -0.4,
  color: AppColors.foreground,
);

class _SpaceSection extends ConsumerWidget {
  const _SpaceSection({
    required this.space,
    required this.accounts,
    required this.counts,
    required this.onScreen,
  });

  final Space space;
  final List<BankAccount> accounts;
  final Map<String, int> counts;
  final bool onScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: TitleWithPeriod(space.name, style: _sectionTitle)),
            if (onScreen) ...[
              Text(
                'ON SCREEN',
                style: AppText.monoBold(9, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
            ],
            SquareIconButton(
              icon: Lucide.pencil,
              iconSize: 15,
              label: 'Rename ${space.name}',
              onPressed: () async {
                final name = await showSpaceNameSheet(
                  context,
                  current: space.name,
                );
                if (name != null)
                  await ref
                      .read(accountsServiceProvider)
                      .renameSpace(space.id, name);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (accounts.isEmpty)
          Text(
            'No bank accounts here yet - move one in, or add one.',
            style: _note,
          )
        else
          for (final account in accounts)
            _AccountRow(account: account, count: counts[account.id] ?? 0),
      ],
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.count, this.status});

  final BankAccount account;
  final int count;
  final String? status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppColors.line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () async {
            final done = await showAccountSheet(context, account);
            if (done != null && context.mounted) showToast(context, done);
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const IconBadge(icon: Lucide.landmark, iconSize: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '$count payment${count == 1 ? '' : 's'}',
                        style: TextStyle(
                          color: AppColors.mutedForeground,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (status != null) ...[
                  Text(
                    status!,
                    style: AppText.monoBold(9, color: AppColors.primary),
                  ),
                  const SizedBox(width: 8),
                ],
                LucideIcon(
                  Lucide.chevronRight,
                  size: 17,
                  color: AppColors.foreground,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Which account each UPI app's received money is filed under - only asked
/// once there's more than one account it could be.
class _ReceivingSection extends ConsumerWidget {
  const _ReceivingSection({required this.accounts});

  final List<BankAccount> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(installedUpiAppsProvider).value ?? const <UpiApp>[];
    final chosen =
        ref.watch(upiAppAccountsProvider).value ?? const <String, String>{};
    if (apps.isEmpty) return const SizedBox.shrink();
    final byId = {for (final a in accounts) a.id: a};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleWithPeriod('Money received', style: _sectionTitle),
        const SizedBox(height: 6),
        Text(
          "UPI apps' \"money received\" notifications rarely say which account it went to. Pick the one each "
          "app receives into - until you do, it's your busiest account.",
          style: _note,
        ),
        const SizedBox(height: 14),
        for (final app in apps)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: AppColors.line),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () async {
                  final done = await showReceivingAccountSheet(context, app);
                  if (done != null && context.mounted) showToast(context, done);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 16,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          app.name,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          byId[chosen[app.package]]?.label.toUpperCase() ??
                              'BUSIEST ACCOUNT',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.monoBold(
                            9,
                            color: byId.containsKey(chosen[app.package])
                                ? AppColors.primary
                                : AppColors.mutedForeground,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LucideIcon(
                        Lucide.chevronRight,
                        size: 17,
                        color: AppColors.foreground,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
