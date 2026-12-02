import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../data/local/app_database.dart';

/// How a category looks: a short name, a Lucide icon and a tint from the
/// design's lime family. Keyed by the backend's default category names.
class CategoryStyle {
  const CategoryStyle({
    required this.label,
    required this.icon,
    required this.tint,
    required this.fill,
  });

  final String label;
  final Lucide icon;
  final Color tint;
  final Color fill;

  static Map<String, CategoryStyle> get _byName => {
    'Food & Dining': CategoryStyle(
      label: 'Food',
      icon: Lucide.utensilsCrossed,
      tint: AppColors.primary,
      fill: Color(0xFF223F28),
    ),
    'Groceries': CategoryStyle(
      label: 'Groceries',
      icon: Lucide.shoppingCart,
      tint: Color(0xFFD6E887),
      fill: Color(0xFF27452D),
    ),
    'Shopping': CategoryStyle(
      label: 'Shopping',
      icon: Lucide.shoppingBag,
      tint: Color(0xFFD6E887),
      fill: Color(0xFF27452D),
    ),
    'Bills & Utilities': CategoryStyle(
      label: 'Bills',
      icon: Lucide.receiptText,
      tint: Color(0xFFB9D473),
      fill: Color(0xFF25422B),
    ),
    'Transport': CategoryStyle(
      label: 'Transport',
      icon: Lucide.car,
      tint: Color(0xFFC9E46A),
      fill: Color(0xFF24412A),
    ),
    'Entertainment': CategoryStyle(
      label: 'Entertainment',
      icon: Lucide.clapperboard,
      tint: Color(0xFFD8EE91),
      fill: Color(0xFF26442C),
    ),
    'Health': CategoryStyle(
      label: 'Health',
      icon: Lucide.heartPulse,
      tint: Color(0xFFA9D160),
      fill: Color(0xFF213D27),
    ),
    'Transfers': CategoryStyle(
      label: 'Transfers',
      icon: Lucide.arrowLeftRight,
      tint: Color(0xFF98BD69),
      fill: Color(0xFF203A26),
    ),
    'Other': other,
  };

  static const other = CategoryStyle(
    label: 'Other',
    icon: Lucide.sparkles,
    tint: Color(0xFF98BD69),
    fill: Color(0xFF203A26),
  );

  static CategoryStyle get uncategorized => CategoryStyle(
    label: 'Uncategorized',
    icon: Lucide.sparkles,
    tint: AppColors.mutedForeground,
    fill: Color(0xFF1E3524),
  );

  /// Money received that nobody has filed under a category.
  static CategoryStyle get moneyIn => CategoryStyle(
    label: 'Money in',
    icon: Lucide.arrowDownLeft,
    tint: AppColors.primary,
    fill: Color(0xFF223F28),
  );

  static CategoryStyle of(LocalCategory? category, {bool incoming = false}) {
    if (category == null) return incoming ? moneyIn : uncategorized;
    return _byName[category.name] ??
        CategoryStyle(
          label: category.name,
          icon: other.icon,
          tint: other.tint,
          fill: other.fill,
        );
  }

  /// Segment colours for a spending breakdown, largest share first - by
  /// rank rather than category, so neighbouring segments always contrast.
  static List<Color> get shareColors => [
    AppColors.primary,
    Color(0xFFD6E887),
    Color(0xFF7D9860),
    Color(0xFF5F6D4C),
    Color(0xFF4B5640),
  ];

  static Color shareColor(int rank) =>
      shareColors[rank.clamp(0, shareColors.length - 1)];
}

/// The 42px rounded square holding a category icon (`.activity-icon`).
class CategoryIconBox extends StatelessWidget {
  const CategoryIconBox({super.key, required this.style});

  final CategoryStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: style.fill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF4C5540)),
      ),
      child: LucideIcon(
        style.icon,
        size: 19,
        strokeWidth: 1.8,
        color: style.tint,
      ),
    );
  }
}
