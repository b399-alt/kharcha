import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

class BalanceCard extends StatelessWidget {
  final double todayAmount;
  final int transactionCount;
  final String topPlace;
  final double? yesterdayAmount;

  const BalanceCard({
    super.key,
    required this.todayAmount,
    required this.transactionCount,
    required this.topPlace,
    this.yesterdayAmount,
  });

  @override
  Widget build(BuildContext context) {
    double? deltaPercent;
    if (yesterdayAmount != null && yesterdayAmount! > 0) {
      deltaPercent =
          (todayAmount - yesterdayAmount!) / yesterdayAmount! * 100;
    }
    final isUp = (deltaPercent ?? 0) >= 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Today's spending",
            style: KharchaTypography.caption,
          ),
          const SizedBox(height: 8),
          Text(formatRs(todayAmount), style: KharchaTypography.displayAmount),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '$transactionCount transactions',
                style: KharchaTypography.caption,
              ),
              const SizedBox(width: 8),
              Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  color: KharchaColors.textMuted,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Top: $topPlace',
                  style: KharchaTypography.caption,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (deltaPercent != null) ...[
                Icon(
                  isUp ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 14,
                  color: isUp ? KharchaColors.danger : KharchaColors.success,
                ),
                Text(
                  '${deltaPercent.abs().toStringAsFixed(0)}%',
                  style: KharchaTypography.caption.copyWith(
                    color: isUp ? KharchaColors.danger : KharchaColors.success,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
