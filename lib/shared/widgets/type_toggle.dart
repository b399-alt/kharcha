import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';

class ExpenseTypeOption {
  final String key;
  final String label;
  final Color bg;
  final Color fg;

  const ExpenseTypeOption({
    required this.key,
    required this.label,
    required this.bg,
    required this.fg,
  });
}

const kExpenseTypeOptions = [
  ExpenseTypeOption(
    key: 'personal',
    label: 'Personal',
    bg: KharchaColors.tagPersonalBg,
    fg: KharchaColors.tagPersonalText,
  ),
  ExpenseTypeOption(
    key: 'work',
    label: 'Work',
    bg: KharchaColors.tagWorkBg,
    fg: KharchaColors.tagWorkText,
  ),
  ExpenseTypeOption(
    key: 'official',
    label: 'Official',
    bg: KharchaColors.tagOfficialBg,
    fg: KharchaColors.tagOfficialText,
  ),
  ExpenseTypeOption(
    key: 'business',
    label: 'Business',
    bg: KharchaColors.tagBusinessBg,
    fg: KharchaColors.tagBusinessText,
  ),
];

class TypeToggle extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;

  const TypeToggle({super.key, required this.selected, required this.onChanged});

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
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? option.bg : KharchaColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isSelected ? option.bg : KharchaColors.border,
                  ),
                ),
                child: Text(
                  option.label,
                  style: KharchaTypography.caption.copyWith(
                    color: isSelected ? option.fg : KharchaColors.textSecondary,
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
