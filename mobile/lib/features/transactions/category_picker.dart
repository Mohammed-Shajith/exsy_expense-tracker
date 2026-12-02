import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/widgets/lucide_icon.dart';
import '../../data/local/app_database.dart';
import 'category_style.dart';

/// A select-style category dropdown matching the sheet's inputs. Null means
/// no category.
class CategoryPicker extends StatelessWidget {
  const CategoryPicker({
    super.key,
    required this.categories,
    required this.value,
    required this.onChanged,
    this.incoming = false,
  });

  final List<LocalCategory> categories;
  final String? value;
  final ValueChanged<String?> onChanged;

  /// Money received: no category reads "Money in" rather than
  /// "Uncategorized".
  final bool incoming;

  static const _order = [
    'Food & Dining',
    'Groceries',
    'Transport',
    'Shopping',
    'Bills & Utilities',
    'Entertainment',
    'Health',
    'Transfers',
    'Other',
  ];

  @override
  Widget build(BuildContext context) {
    int rank(LocalCategory c) {
      final index = _order.indexOf(c.name);
      return index < 0 ? _order.length : index;
    }

    final sorted = [...categories]..sort((a, b) => rank(a).compareTo(rank(b)));
    // A category that isn't in the list (still loading) can't be selected.
    final selected = sorted.any((c) => c.id == value) ? value : null;

    Widget option(CategoryStyle style) => Row(
      children: [
        LucideIcon(style.icon, size: 15, strokeWidth: 1.8, color: style.tint),
        const SizedBox(width: 10),
        Text(style.label),
      ],
    );

    return InputDecorator(
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: selected,
          isExpanded: true,
          isDense: true,
          dropdownColor: AppColors.sheet,
          borderRadius: BorderRadius.circular(7),
          icon: LucideIcon(
            Lucide.chevronDown,
            size: 16,
            color: AppColors.mutedForeground,
          ),
          style: TextStyle(
            fontFamily: AppText.sans,
            fontSize: 13,
            color: AppColors.foreground,
          ),
          onChanged: onChanged,
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: option(
                incoming ? CategoryStyle.moneyIn : CategoryStyle.uncategorized,
              ),
            ),
            for (final category in sorted)
              DropdownMenuItem<String?>(
                value: category.id,
                child: option(CategoryStyle.of(category)),
              ),
          ],
        ),
      ),
    );
  }
}
