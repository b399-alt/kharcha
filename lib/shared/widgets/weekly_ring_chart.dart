import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/typography.dart';
import '../utils/format.dart';

class WeeklyRingChart extends StatelessWidget {
  final double spent;
  final double allowance;

  const WeeklyRingChart({
    super.key,
    required this.spent,
    required this.allowance,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = allowance == 0 ? 0.0 : (spent / allowance).clamp(0.0, 1.0);
    final overBudget = spent > allowance;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            height: 84,
            child: CustomPaint(
              painter: _RingPainter(
                fraction: fraction,
                color: overBudget
                    ? KharchaColors.danger
                    : KharchaColors.primary,
              ),
              child: Center(
                child: Text(
                  '${(fraction * 100).toStringAsFixed(0)}%',
                  style: KharchaTypography.title,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Weekly allowance',
                  style: KharchaTypography.caption,
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatRs(spent)} of ${formatRs(allowance)}',
                  style: KharchaTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;

  _RingPainter({required this.fraction, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 8.0;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = KharchaColors.border
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      2 * pi * fraction,
      false,
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.fraction != fraction || oldDelegate.color != color;
  }
}
