import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/widgets/buttons.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/tile.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import '../transactions/transaction_display.dart';

/// Asks about a payment exsy saw start in GPay (its PIN screen) when it saw
/// nothing after it - no success or failure screen, no going back, no
/// "Paid" line in GPay's chat, no bank alert - a couple of minutes on: the
/// phone had stopped exsy's reader just then, say. Payments whose outcome
/// exsy saw settle by themselves. One question at a time, oldest first.
class PendingPaymentBanner extends ConsumerWidget {
  const PendingPaymentBanner({super.key});

  /// Long enough for GPay's chat or the bank's alert to confirm it first.
  static const _grace = Duration(minutes: 2);

  /// Whether exsy needs the user to say if [attempt] went through.
  static bool needsAnswer(PaymentAttempt attempt, DateTime now) =>
      attempt.seenAfterPin == null &&
      attempt.startedAt.isBefore(now.subtract(_grace));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final waiting = [
      for (final a
          in ref.watch(pendingPaymentsProvider).value ??
              const <PaymentAttempt>[])
        if (needsAnswer(a, now)) a,
    ];
    if (waiting.isEmpty) return const SizedBox.shrink();

    final attempt = waiting.first;
    final processor = ref.read(captureProcessorProvider);
    final to = attempt.payee == null ? '' : ' to ${attempt.payee}';
    final when = DateFormat('d MMM, h:mm a')
        .format(attempt.startedAt.toLocal());
    final from = attempt.bank == null ? '' : ' from ${attempt.bank}';
    final more = waiting.length - 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Reveal.fadeUp(
        key: ValueKey(attempt.id),
        child: NoticeBanner(
          icon: Lucide.arrowUpRight,
          title: 'Did ${formatAmount(attempt.amountPaise)}$to go through?',
          body:
              "exsy saw this payment start in GPay on $when$from, but couldn't see whether it went through."
              '${more > 0 ? ' ($more more to ask about.)' : ''}',
          actions: [
            CompactButton(
              label: 'YES, RECORD IT',
              onPressed: () => processor.confirmAttempt(attempt, by: 'user'),
            ),
            CompactButton(
              label: 'NO',
              filled: false,
              onPressed: () => processor.dismissAttempt(attempt),
            ),
          ],
        ),
      ),
    );
  }
}
