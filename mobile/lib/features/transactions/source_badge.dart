import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../data/app_providers.dart';
import '../../data/local/app_database.dart';
import 'transaction_display.dart';

/// Where a transaction came from, as a small mark: the icon of the UPI app
/// exsy read it from (GPay's, taken from the phone), a message bubble for a
/// bank SMS, a pencil for one added by hand.
class SourceBadge extends ConsumerWidget {
  const SourceBadge({super.key, required this.transaction, this.size = 26});

  final LocalTransaction transaction;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final package = transaction.appPackage;
    final icon = package == null
        ? null
        : ref.watch(appIconProvider(package)).value;
    final radius = BorderRadius.circular(size * 0.24);
    return Semantics(
      label: sourceLabel(transaction.source),
      child: icon != null
          ? ClipRRect(
              borderRadius: radius,
              child: Image.memory(
                icon,
                width: size,
                height: size,
                gaplessPlayback: true,
              ),
            )
          : Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh,
                borderRadius: radius,
                border: Border.all(color: AppColors.line),
              ),
              child: LucideIcon(
                _glyph(transaction.source),
                size: size * 0.55,
                color: AppColors.foreground,
              ),
            ),
    );
  }

  static Lucide _glyph(String source) => switch (source) {
    'bank_sms' => Lucide.messageSquare,
    'statement_import' => Lucide.fileUp,
    'manual' => Lucide.pencil,
    _ => Lucide.smartphone,
  };
}
