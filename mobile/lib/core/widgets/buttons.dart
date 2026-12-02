import 'package:flutter/material.dart';

import '../theme/app_text.dart';
import '../theme/exsy_palette.dart';
import 'lucide_icon.dart';

/// A round 40px outline button (back, close, add) - the header's
/// [RoundIconButton], with a red dot when something is waiting.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconSize = 18,
    this.badge = false,
    this.active = false,
  });

  final Lucide icon;
  final String label;
  final VoidCallback onPressed;
  final double iconSize;
  final bool badge;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: p.surface,
            shape: BoxShape.circle,
            border: Border.all(color: active ? p.highlight : p.line),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              LucideIcon(
                icon,
                size: iconSize,
                color: active ? p.highlight : p.text,
              ),
              if (badge)
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: ExsyPalette.alert,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-width pill action: white (ink in light mode), label centred, arrow
/// after it.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon = Lucide.arrowUpRight,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Lucide icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            color: p.pillBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                CompactButton.sentence(label),
                style: TextStyle(
                  fontFamily: AppText.sans,
                  color: p.pillFg,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              if (loading)
                SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: p.pillFg,
                  ),
                )
              else
                LucideIcon(icon, size: 18, color: p.pillFg),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small mono action - "ALLOW SMS ↗". Lime when it's the thing to do
/// next, outlined otherwise.
class CompactButton extends StatelessWidget {
  const CompactButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = true,
    this.icon = Lucide.arrowUpRight,
  });

  final String label;
  final VoidCallback onPressed;
  final bool filled;

  /// Shown before the label - except the plain arrow, which 3.0's pill
  /// buttons leave out.
  final Lucide icon;

  /// "TRACK IN PERSONAL" → "Track in personal": 3.0's buttons speak in
  /// sentence case.
  static String sentence(String label) {
    if (label != label.toUpperCase() || label.length < 2) return label;
    return label[0] + label.substring(1).toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final foreground = filled ? p.pillFg : p.text;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: filled ? p.pillBg : null,
            borderRadius: BorderRadius.circular(999),
            border: filled ? null : Border.all(color: p.line2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != Lucide.arrowUpRight) ...[
                LucideIcon(icon, size: 15, color: foreground),
                const SizedBox(width: 6),
              ],
              Text(
                sentence(label),
                style: TextStyle(
                  fontFamily: AppText.sans,
                  fontSize: 13,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two-way choice in the sheet style - e.g. money out / money in.
class ChoiceToggle<T> extends StatelessWidget {
  const ChoiceToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<({T value, String label, Lucide icon})> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surface2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(option.value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 40,
                  decoration: BoxDecoration(
                    color: option.value == selected
                        ? p.pillBg
                        : p.pillBg.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      LucideIcon(
                        option.icon,
                        size: 15,
                        color: option.value == selected ? p.pillFg : p.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        option.label,
                        style: TextStyle(
                          fontFamily: AppText.sans,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: option.value == selected ? p.pillFg : p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One of a few side-by-side choices - a UPI app, a space, a bank. A
/// filled pill when picked.
class OptionChip extends StatelessWidget {
  const OptionChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.pillBg : p.surface2,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? Colors.transparent : p.line2),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppText.sans,
              fontSize: 13,
              height: 1,
              fontWeight: FontWeight.w600,
              color: selected ? p.pillFg : p.quiet,
            ),
          ),
        ),
      ),
    );
  }
}

/// A round tickbox - gradient and checked, or an empty outline.
class Tickbox extends StatelessWidget {
  const Tickbox({super.key, required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: checked
            ? const LinearGradient(
                colors: [ExsyPalette.leafLight, ExsyPalette.leafDeep],
              )
            : null,
        border: Border.all(
          color: checked ? Colors.transparent : p.line2,
          width: 1.5,
        ),
      ),
      child: checked
          ? const LucideIcon(
              Lucide.check,
              size: 14,
              strokeWidth: 3,
              color: Colors.white,
            )
          : null,
    );
  }
}
