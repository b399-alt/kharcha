import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../models/mock_data.dart';

class WeeklyBarChart extends StatelessWidget {
  final List<WeeklyPoint> points;

  const WeeklyBarChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    final maxAmount = points.fold<double>(
      0,
      (max, p) => p.amount > max ? p.amount : max,
    );

    return SizedBox(
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: points.map((point) {
          final heightFraction = maxAmount == 0
              ? 0.0
              : point.amount / maxAmount;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    height: 96 * heightFraction,
                    decoration: BoxDecoration(
                      color: point.isToday
                          ? KharchaColors.primary
                          : KharchaColors.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: KharchaColors.border),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    point.label,
                    style: KharchaTypography.caption.copyWith(
                      color: point.isToday
                          ? KharchaColors.textPrimary
                          : KharchaColors.textSecondary,
                      fontWeight: point.isToday
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
