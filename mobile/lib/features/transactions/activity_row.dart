import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../core/widgets/motion.dart';
import '../../data/local/app_database.dart';
import 'category_style.dart';
import 'transaction_details.dart';
import 'transaction_display.dart';

/// One transaction in a list (`.activity-row`). Tapping it drops down its
/// details - in brief on Home ([compact]), in full elsewhere. An automatic
/// capture with no payee gets a red dot and asks for a merchant name.
class ActivityRow extends StatefulWidget {
  const ActivityRow({
    super.key,
    required this.transaction,
    required this.category,
    required this.aliases,
    required this.now,
    required this.onEdit,
    this.highlighted = false,
    this.compact = false,
  });

  final LocalTransaction transaction;
  final LocalCategory? category;
  final Map<String, String> aliases;
  final DateTime now;

  /// Opens the editor for this transaction's merchant, nickname and
  /// category.
  final VoidCallback onEdit;

  /// Brought here from another screen: opens already dropped down, with a
  /// brief lime wash so it's easy to spot.
  final bool highlighted;

  /// Drops down the brief details (Home) rather than everything.
  final bool compact;

  @override
  State<ActivityRow> createState() => _ActivityRowState();
}

class _ActivityRowState extends State<ActivityRow> {
  late bool _expanded = widget.highlighted;
  late bool _washed = widget.highlighted;
  Timer? _washTimer;

  @override
  void initState() {
    super.initState();
    if (_washed) _fadeWash();
  }

  @override
  void didUpdateWidget(ActivityRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.highlighted && !oldWidget.highlighted) {
      _expanded = true;
      _washed = true;
      _fadeWash();
    }
  }

  void _fadeWash() {
    _washTimer?.cancel();
    _washTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _washed = false);
    });
  }

  @override
  void dispose() {
    _washTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transaction;
    final incoming = !isDebit(t);
    final style = CategoryStyle.of(widget.category, incoming: incoming);
    final flagged = needsMerchant(t);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      decoration: BoxDecoration(
        color: _washed
            ? AppColors.primary.withValues(alpha: 0.08)
            : AppColors.primary.withValues(alpha: 0),
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _expanded,
            child: InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Container(
                constraints: const BoxConstraints(minHeight: 72),
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    CategoryIconBox(style: style),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayName(t, widget.aliases),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _expanded
                                        ? AppColors.primary
                                        : AppColors.foreground,
                                  ),
                                ),
                              ),
                              if (t.note != null) ...[
                                const SizedBox(width: 6),
                                LucideIcon(
                                  Lucide.notepadText,
                                  size: 12,
                                  color: AppColors.mutedForeground,
                                ),
                              ],
                              if (flagged) ...[
                                const SizedBox(width: 6),
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: AppColors.alert,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text.rich(
                            TextSpan(
                              children: [
                                flagged
                                    ? const TextSpan(
                                        text: 'Update merchant',
                                        style: TextStyle(
                                          color: AppColors.alert,
                                        ),
                                      )
                                    : TextSpan(text: style.label),
                                const TextSpan(text: '  ·  '),
                                TextSpan(
                                  text: relativeDay(
                                    t.occurredAt.toLocal(),
                                    widget.now,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                      signedAmount(t),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: incoming
                            ? AppColors.primary
                            : AppColors.foreground,
                      ),
                    ),
                    const SizedBox(width: 5),
                    AnimatedRotation(
                      turns: _expanded ? 0.25 : 0,
                      duration: const Duration(milliseconds: 250),
                      curve: Motion.easeOutQuint,
                      child: LucideIcon(
                        Lucide.chevronRight,
                        size: 15,
                        color: _expanded
                            ? AppColors.primary
                            : AppColors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Motion.easeOutQuint,
            alignment: Alignment.topCenter,
            child: !_expanded
                ? const SizedBox(width: double.infinity)
                : widget.compact
                ? CompactTransactionDetails(
                    transaction: t,
                    onEdit: widget.onEdit,
                  )
                : TransactionDetails(
                    transaction: t,
                    category: widget.category,
                    aliases: widget.aliases,
                    onEdit: widget.onEdit,
                  ),
          ),
        ],
      ),
    );
  }
}
