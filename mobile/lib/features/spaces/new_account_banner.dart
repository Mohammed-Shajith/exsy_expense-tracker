import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/buttons.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tile.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../../data/sms/sms_capture.dart';
import 'account_display.dart';

/// Asks about a bank account first seen after setup - in a bank text, or
/// named in a UPI app's alert. Until the user answers, its bank texts wait;
/// tracking it brings them in. Money a UPI app said came into it is already
/// in the space on screen, and leaves if the user doesn't track it.
class NewAccountBanner extends ConsumerWidget {
  const NewAccountBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = [
      for (final a
          in ref.watch(bankAccountsProvider).value ?? const <BankAccount>[])
        if (a.pending) a,
    ];
    final space = ref.watch(currentSpaceProvider);
    if (pending.isEmpty || space == null) return const SizedBox.shrink();

    final account = pending.first;
    final service = ref.read(accountsServiceProvider);
    final since = DateFormat('d MMMM')
        .format(SmsCapture.backfillStart(DateTime.now()))
        .replaceAll(' ', '\u00A0');
    final more = pending.length - 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Reveal.fadeUp(
        key: ValueKey(account.id),
        child: NoticeBanner(
          icon: Lucide.landmark,
          title: 'New account: ${account.label}',
          body:
              "exsy saw your ${account.bank} account ending ${account.digits} in an alert, but isn't tracking "
              'it yet. Track it in ${space.name}? Its payments since $since come in.'
              '${more > 0 ? ' ($more more to ask about.)' : ''}',
          actions: [
            CompactButton(
              label: 'Track in ${space.name}',
              onPressed: () => service.trackAccount(account.id, space.id),
            ),
            CompactButton(
              label: "Don't track",
              filled: false,
              onPressed: () => service.ignoreAccount(account.id),
            ),
          ],
        ),
      ),
    );
  }
}
