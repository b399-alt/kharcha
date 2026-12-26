import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';

class ExpenseTypeOption {
  final String key;
  final String label;

  const ExpenseTypeOption({required this.key, required this.label});
}

const kExpenseTypeOptions = [
  ExpenseTypeOption(key: 'personal', label: 'Personal'),
  ExpenseTypeOption(key: 'work', label: 'Work'),
  ExpenseTypeOption(key: 'business', label: 'Business'),
  ExpenseTypeOption(key: 'family', label: 'Family'),
];

class TypeToggle extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;

  const TypeToggle({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: kExpenseTypeOptions.map((option) {
        final isSelected = option.key == selected;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              onTap: () => onChanged(option.key),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? KharchaColors.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  option.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: KharchaTypography.caption.copyWith(
                    color: isSelected
                        ? KharchaColors.primary
                        : KharchaColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
