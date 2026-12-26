import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

class BudgetProgressBar extends StatelessWidget {
  final double spent;
  final double total;

  const BudgetProgressBar({
    super.key,
    required this.spent,
    required this.total,
  });

  Color get _fillColor {
    final percent = total == 0 ? 0 : spent / total * 100;
    if (percent >= 100) return KharchaColors.danger;
    if (percent >= 80) return KharchaColors.warning;
    return KharchaColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final percent = total == 0 ? 0.0 : (spent / total * 100).clamp(0, 999);
    final fraction = total == 0 ? 0.0 : (spent / total).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Monthly budget', style: KharchaTypography.caption),
            ),
            Text(
              '${percent.toStringAsFixed(0)}%',
              style: KharchaTypography.caption.copyWith(
                color: _fillColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 5,
            backgroundColor: KharchaColors.surfaceBright,
            valueColor: AlwaysStoppedAnimation(_fillColor),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              '${formatRs(spent)} spent',
              style: KharchaTypography.caption.copyWith(
                color: KharchaColors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              '${formatRs((total - spent).clamp(0, total))} left',
              style: KharchaTypography.caption,
            ),
          ],
        ),
      ],
    );
  }
}
