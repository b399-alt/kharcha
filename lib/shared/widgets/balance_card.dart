import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

class BalanceCard extends StatelessWidget {
  final double todayAmount;
  final int transactionCount;
  final String topPlace;
  final double? yesterdayAmount;
  final double? highestExpense;

  const BalanceCard({
    super.key,
    required this.todayAmount,
    required this.transactionCount,
    required this.topPlace,
    this.yesterdayAmount,
    this.highestExpense,
  });

  @override
  Widget build(BuildContext context) {
    double? deltaPercent;
    if (yesterdayAmount != null && yesterdayAmount! > 0) {
      deltaPercent = (todayAmount - yesterdayAmount!) / yesterdayAmount! * 100;
    }
    final isUp = (deltaPercent ?? 0) >= 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Today's spending", style: KharchaTypography.caption),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                formatRs(todayAmount),
                style: KharchaTypography.displayAmount,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '$transactionCount transactions',
                style: KharchaTypography.caption,
              ),
              const Spacer(),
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
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          if (highestExpense != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.north_east_rounded,
                  size: 14,
                  color: KharchaColors.textMuted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Largest · $topPlace',
                    style: KharchaTypography.caption.copyWith(
                      color: KharchaColors.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  formatRs(highestExpense!),
                  style: KharchaTypography.caption.copyWith(
                    color: KharchaColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
