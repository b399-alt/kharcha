import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

class CategoryPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final double amount;
  final bool selected;
  final VoidCallback? onTap;

  const CategoryPill({
    super.key,
    required this.icon,
    required this.label,
    required this.amount,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? KharchaColors.primary : KharchaColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? KharchaColors.primary : KharchaColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? Colors.white : KharchaColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: KharchaTypography.caption.copyWith(
                color: selected ? Colors.white : KharchaColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              formatRs(amount),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: KharchaTypography.caption.copyWith(
                color: selected
                    ? Colors.white.withValues(alpha: 0.85)
                    : KharchaColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
