import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/storage/hive_setup.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/format.dart';

Future<void> showInsightsScreen(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (context) => const InsightsScreen()),
  );
}

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: ValueListenableBuilder<Box<Transaction>>(
          valueListenable:
              Hive.box<Transaction>(HiveBoxes.transactions).listenable(),
          builder: (context, box, _) {
            final combined = [...box.values, ...mockTransactions];

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        FeatherIcons.arrowLeft,
                        color: KharchaColors.textPrimary,
                      ),
                    ),
                    const Text('Insights', style: KharchaTypography.title),
                  ],
                ),
                const SizedBox(height: 8),
                _buildWeekComparison(),
                const SizedBox(height: 24),
                _buildTopLocations(combined),
                const SizedBox(height: 24),
                _buildCategoryDonut(),
                const SizedBox(height: 24),
                _buildBiggestSpend(combined),
                const SizedBox(height: 24),
                _buildWeeklyDigest(),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _sectionCard({required String title, required Widget child}) {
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
          Text(title, style: KharchaTypography.title),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildWeekComparison() {
    final thisWeekTotal = mockWeeklyData.fold<double>(0, (s, p) => s + p.amount);
    final lastWeekTotal = mockLastWeekData.fold<double>(0, (s, p) => s + p.amount);
    final delta = lastWeekTotal == 0
        ? 0.0
        : (thisWeekTotal - lastWeekTotal) / lastWeekTotal * 100;
    final maxAmount = [...mockWeeklyData, ...mockLastWeekData]
        .map((p) => p.amount)
        .fold<double>(0, max);

    return _sectionCard(
      title: 'This week vs last week',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(formatRs(thisWeekTotal), style: KharchaTypography.title),
              const SizedBox(width: 8),
              Icon(
                delta >= 0 ? Icons.arrow_upward : Icons.arrow_downward,
                size: 14,
                color: delta >= 0 ? KharchaColors.danger : KharchaColors.success,
              ),
              Text(
                '${delta.abs().toStringAsFixed(0)}% vs last week',
                style: KharchaTypography.caption.copyWith(
                  color: delta >= 0 ? KharchaColors.danger : KharchaColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 100,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(mockWeeklyData.length, (i) {
                final thisWeek = mockWeeklyData[i];
                final lastWeek = mockLastWeekData[i];
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              width: 6,
                              height: 70 * (lastWeek.amount / maxAmount),
                              decoration: BoxDecoration(
                                color: KharchaColors.border,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Container(
                              width: 6,
                              height: 70 * (thisWeek.amount / maxAmount),
                              decoration: BoxDecoration(
                                color: KharchaColors.primary,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(thisWeek.label, style: KharchaTypography.tagLabel),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopLocations(List<Transaction> combined) {
    final totals = <String, double>{};
    for (final t in combined) {
      totals[t.placeName] = (totals[t.placeName] ?? 0) + t.amount;
    }
    final ranked = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top5 = ranked.take(5).toList();
    final maxTotal = top5.isEmpty ? 1.0 : top5.first.value;

    return _sectionCard(
      title: 'Top 5 spending locations',
      child: Column(
        children: top5.map((entry) {
          final fraction = maxTotal == 0 ? 0.0 : entry.value / maxTotal;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        entry.key,
                        style: KharchaTypography.body,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(formatRs(entry.value), style: KharchaTypography.caption),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 6,
                    backgroundColor: KharchaColors.background,
                    valueColor: const AlwaysStoppedAnimation(KharchaColors.primary),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCategoryDonut() {
    final total = mockCategoryTotals.values.fold<double>(0, (s, v) => s + v);

    return _sectionCard(
      title: 'Spending by category',
      child: Row(
        children: [
          SizedBox(
            width: 100,
            height: 100,
            child: CustomPaint(
              painter: _DonutPainter(mockCategoryTotals),
              child: Center(
                child: Text(formatRs(total), style: KharchaTypography.body.copyWith(
                  fontWeight: FontWeight.w700,
                )),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: mockCategoryTotals.entries.map((entry) {
                final category = kCategories.firstWhere(
                  (c) => c.key == entry.key,
                  orElse: () => kCategories.last,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colorForCategory(entry.key),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(category.label, style: KharchaTypography.caption),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBiggestSpend(List<Transaction> combined) {
    if (combined.isEmpty) return const SizedBox.shrink();
    final biggest = combined.reduce((a, b) => a.amount > b.amount ? a : b);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: const Border(
          left: BorderSide(color: KharchaColors.primary, width: 4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Biggest single spend', style: KharchaTypography.caption),
          const SizedBox(height: 6),
          Text(formatRs(biggest.amount), style: KharchaTypography.title),
          const SizedBox(height: 2),
          Text(
            '${biggest.placeName} · ${biggest.area}',
            style: KharchaTypography.caption,
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyDigest() {
    final total = mockWeeklyData.fold<double>(0, (s, p) => s + p.amount);
    final avg = total / mockWeeklyData.length;
    final busiest = mockWeeklyData.reduce((a, b) => a.amount > b.amount ? a : b);

    return _sectionCard(
      title: 'Weekly digest',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _digestRow('Total this week', formatRs(total)),
          _digestRow('Daily average', formatRs(avg)),
          _digestRow('Busiest day', '${busiest.label} · ${formatRs(busiest.amount)}'),
        ],
      ),
    );
  }

  Widget _digestRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: KharchaTypography.caption),
          Text(
            value,
            style: KharchaTypography.body.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final Map<String, double> categoryTotals;

  _DonutPainter(this.categoryTotals);

  @override
  void paint(Canvas canvas, Size size) {
    final total = categoryTotals.values.fold<double>(0, (s, v) => s + v);
    if (total == 0) return;

    const strokeWidth = 14.0;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    var startAngle = -pi / 2;

    for (final entry in categoryTotals.entries) {
      final sweep = entry.value / total * 2 * pi;
      final paint = Paint()
        ..color = colorForCategory(entry.key)
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweep,
        false,
        paint,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.categoryTotals != categoryTotals;
  }
}
