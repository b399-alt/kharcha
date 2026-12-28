import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../models/mock_data.dart';

/// Lets the user choose one of the app's expense categories.
class CategoryPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;

  const CategoryPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: kCategories.map((c) {
        final isSelected = c.key == selected;
        final categoryColor = colorForCategory(c.key);
        return Semantics(
          button: true,
          selected: isSelected,
          child: InkWell(
            key: Key('category-${c.key}'),
            onTap: () => onChanged(c.key),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: isSelected
                    ? categoryColor.withValues(alpha: 0.15)
                    : KharchaColors.surface,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(c.icon, size: 14, color: categoryColor),
                  const SizedBox(width: 6),
                  Text(
                    c.label,
                    style: KharchaTypography.caption.copyWith(
                      color: isSelected
                          ? categoryColor
                          : KharchaColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
