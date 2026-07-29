import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';

enum BudgetAlertLevel { warning, danger }

class BudgetAlertBanner extends StatelessWidget {
  final BudgetAlertLevel level;
  final String message;
  final VoidCallback? onDismiss;

  const BudgetAlertBanner({
    super.key,
    required this.level,
    required this.message,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final color = level == BudgetAlertLevel.danger
        ? KharchaColors.danger
        : KharchaColors.warning;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(FeatherIcons.alertTriangle, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: KharchaTypography.caption.copyWith(
                color: KharchaColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onDismiss != null)
            InkWell(
              onTap: onDismiss,
              child: const Icon(
                FeatherIcons.x,
                size: 16,
                color: KharchaColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
