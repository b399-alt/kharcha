import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/format.dart';

Future<void> showInsightsScreen(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const InsightsScreen()));
}

const _periods = ['Week', 'Month', 'Year', 'Custom'];

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  String _period = 'Month';
  String _expenseType = 'All';
  String? _selectedCategory;
  DateTimeRange? _customRange;

  static const _expenseTypes = [
    'All',
    'Personal',
    'Work',
    'Official',
    'Business',
    'Family',
  ];

  Future<void> _chooseRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange:
          _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 29)),
            end: now,
          ),
    );
    if (range == null) return;
    setState(() {
      _customRange = range;
      _period = 'Custom';
      _selectedCategory = null;
    });
  }

  DateTimeRange _rangeFor(DateTime now) {
    switch (_period) {
      case 'Week':
        return DateTimeRange(
          start: DateTime(
            now.year,
            now.month,
            now.day,
          ).subtract(Duration(days: now.weekday - 1)),
          end: now,
        );
      case 'Year':
        return DateTimeRange(start: DateTime(now.year), end: now);
      case 'Custom':
        return _customRange ??
            DateTimeRange(start: DateTime(now.year, now.month), end: now);
      default:
        return DateTimeRange(start: DateTime(now.year, now.month), end: now);
    }
  }

  List<Transaction> _withinRange(
    List<Transaction> transactions,
    DateTimeRange range,
  ) {
    final end = DateTime(
      range.end.year,
      range.end.month,
      range.end.day,
      23,
      59,
      59,
      999,
    );
    return transactions
        .where((t) => !t.date.isBefore(range.start) && !t.date.isAfter(end))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: TransactionStore.instance,
          builder: (context, _) {
            final all = TransactionStore.instance.transactions;
            final now = DateTime.now();
            final range = _rangeFor(now);
            final inPeriod = _withinRange(all, range);
            final entries = _expenseType == 'All'
                ? inPeriod
                : inPeriod
                      .where(
                        (t) =>
                            t.expenseType.toLowerCase() ==
                            _expenseType.toLowerCase(),
                      )
                      .toList();
            final total = entries.fold<double>(0, (sum, t) => sum + t.amount);
            final categoryAmounts = <String, double>{
              for (final category in kCategories)
                category.key: entries
                    .where((t) => t.category == category.key)
                    .fold<double>(0, (sum, t) => sum + t.amount),
            };
            final categories =
                kCategories
                    .where((category) => categoryAmounts[category.key]! > 0)
                    .toList()
                  ..sort(
                    (a, b) => categoryAmounts[b.key]!.compareTo(
                      categoryAmounts[a.key]!,
                    ),
                  );
            final spanDays = math.max(
              1,
              range.end.difference(range.start).inDays + 1,
            );
            final previousRange = DateTimeRange(
              start: range.start.subtract(Duration(days: spanDays)),
              end: range.start.subtract(const Duration(days: 1)),
            );
            final previousTotal = _withinRange(all, previousRange)
                .where(
                  (t) =>
                      _expenseType == 'All' ||
                      t.expenseType.toLowerCase() == _expenseType.toLowerCase(),
                )
                .fold<double>(0, (sum, t) => sum + t.amount);
            final averageDaily = total / spanDays;
            final highestDay = _highestDay(entries);

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(FeatherIcons.arrowLeft),
                            tooltip: 'Back',
                          ),
                          const SizedBox(width: 4),
                          const Expanded(
                            child: Text(
                              'Analytics',
                              style: KharchaTypography.titleLarge,
                            ),
                          ),
                          const Icon(
                            FeatherIcons.activity,
                            color: KharchaColors.primary,
                            size: 21,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _PeriodSelector(
                        selected: _period,
                        onSelected: (period) {
                          if (period == 'Custom') {
                            _chooseRange();
                          } else {
                            setState(() {
                              _period = period;
                              _selectedCategory = null;
                            });
                          }
                        },
                      ),
                      if (_period == 'Custom' && _customRange != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            '${_shortDate(_customRange!.start)} — ${_shortDate(_customRange!.end)}',
                            style: KharchaTypography.caption,
                          ),
                        ),
                      const SizedBox(height: 16),
                      _ExpenseTypeSelector(
                        types: _expenseTypes,
                        selected: _expenseType,
                        onSelected: (type) => setState(() {
                          _expenseType = type;
                          _selectedCategory = null;
                        }),
                      ),
                      const SizedBox(height: 28),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Total spending',
                              style: KharchaTypography.caption,
                            ),
                          ),
                          if (previousTotal > 0)
                            _ComparisonBadge(
                              current: total,
                              previous: previousTotal,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatRs(total),
                          key: const ValueKey('analyticsTotalSpending'),
                          style: KharchaTypography.displayAmount.copyWith(
                            fontSize: 42,
                            color: KharchaColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (entries.isEmpty)
                        const _AnalyticsEmptyState()
                      else ...[
                        SpendingDonutChart(
                          categories: categories,
                          totals: categoryAmounts,
                          total: total,
                          selectedCategory: _selectedCategory,
                          transactionCount: entries.length,
                          dataRevision:
                              '${range.start.toIso8601String()}|'
                              '${range.end.toIso8601String()}|$_expenseType',
                          onSelectionChanged: (category) =>
                              setState(() => _selectedCategory = category),
                        ),
                        const SizedBox(height: 24),
                        _SectionHeading(
                          title: 'By category',
                          trailing: '${categories.length} categories',
                        ),
                        const SizedBox(height: 14),
                        _CategoryLegend(
                          categories: categories,
                          totals: categoryAmounts,
                          total: total,
                          selectedCategory: _selectedCategory,
                          onSelected: (category) => setState(
                            () => _selectedCategory =
                                _selectedCategory == category ? null : category,
                          ),
                        ),
                        const SizedBox(height: 26),
                        const _SectionHeading(title: 'Category rings'),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 220,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final diameter = math.min(
                                220.0,
                                constraints.maxWidth,
                              );
                              return Center(
                                child: SizedBox(
                                  width: diameter,
                                  height: diameter,
                                  child: TweenAnimationBuilder<double>(
                                    key: ValueKey(
                                      '${range.start}|${range.end}|$_expenseType',
                                    ),
                                    tween: Tween(begin: 0, end: 1),
                                    duration: const Duration(milliseconds: 700),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, progress, _) =>
                                        CustomPaint(
                                          painter: _SpendingRingsPainter(
                                            categories: categories,
                                            totals: categoryAmounts,
                                            total: total,
                                            progress: progress,
                                          ),
                                        ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 30),
                        const _SectionHeading(title: 'At a glance'),
                        const SizedBox(height: 12),
                        _StatsGrid(
                          averageDaily: averageDaily,
                          highestDay: highestDay,
                          highestCategory: categories.isEmpty
                              ? null
                              : categories.first.label,
                          totalCount: entries.length,
                        ),
                        const SizedBox(height: 30),
                        _SectionHeading(
                          title: _period == 'Year'
                              ? 'Monthly trend'
                              : 'Daily spending',
                        ),
                        const SizedBox(height: 10),
                        if (_period == 'Year')
                          _MonthlySpendingLine(
                            transactions: entries,
                            year: range.start.year,
                            dataRevision:
                                '${range.start.year}|$_expenseType|${entries.length}',
                          )
                        else
                          _SpendingBars(
                            transactions: entries,
                            range: range,
                            yearly: false,
                          ),
                      ],
                    ]),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _shortDate(DateTime value) =>
      '${value.month}/${value.day}/${value.year}';

  String _highestDay(List<Transaction> transactions) {
    if (transactions.isEmpty) return '—';
    final totals = <DateTime, double>{};
    for (final transaction in transactions) {
      final day = DateTime(
        transaction.date.year,
        transaction.date.month,
        transaction.date.day,
      );
      totals[day] = (totals[day] ?? 0) + transaction.amount;
    }
    final top = totals.entries.reduce((a, b) => a.value >= b.value ? a : b);
    return '${top.key.month}/${top.key.day} · ${formatRs(top.value)}';
  }
}

class _PeriodSelector extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const _PeriodSelector({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: _periods.map((period) {
        final active = selected == period;
        return Expanded(
          child: GestureDetector(
            onTap: () => onSelected(period),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(right: 7),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: active ? KharchaColors.primary : KharchaColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                period,
                textAlign: TextAlign.center,
                style: KharchaTypography.caption.copyWith(
                  color: active
                      ? KharchaColors.background
                      : KharchaColors.textSecondary,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _ExpenseTypeSelector extends StatelessWidget {
  final List<String> types;
  final String selected;
  final ValueChanged<String> onSelected;

  const _ExpenseTypeSelector({
    required this.types,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: types.map((type) {
        final active = selected == type;
        return InkWell(
          key: ValueKey('analyticsExpenseType$type'),
          onTap: () => onSelected(type),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: active
                  ? KharchaColors.primaryContainer
                  : KharchaColors.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              type == 'All' ? 'All types' : type,
              style: KharchaTypography.caption.copyWith(
                color: active
                    ? KharchaColors.primary
                    : KharchaColors.textSecondary,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class SpendingDonutChart extends StatefulWidget {
  final List<CategoryInfo> categories;
  final Map<String, double> totals;
  final double total;
  final int transactionCount;
  final String? selectedCategory;
  final Object dataRevision;
  final ValueChanged<String?> onSelectionChanged;
  final Key chartKey;

  const SpendingDonutChart({
    super.key,
    required this.categories,
    required this.totals,
    required this.total,
    required this.transactionCount,
    required this.selectedCategory,
    required this.dataRevision,
    required this.onSelectionChanged,
    this.chartKey = const ValueKey('analyticsDonutChart'),
  });

  @override
  State<SpendingDonutChart> createState() => _SpendingDonutChartState();
}

class _SpendingDonutChartState extends State<SpendingDonutChart>
    with TickerProviderStateMixin {
  late final AnimationController _dataController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  )..forward();
  late final AnimationController _selectionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  @override
  void didUpdateWidget(covariant SpendingDonutChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataRevision != widget.dataRevision ||
        oldWidget.total != widget.total) {
      _dataController.forward(from: 0);
    }
    if (oldWidget.selectedCategory != widget.selectedCategory) {
      if (widget.selectedCategory == null) {
        _selectionController.reverse();
      } else {
        _selectionController.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _dataController.dispose();
    _selectionController.dispose();
    super.dispose();
  }

  void _handleTap(TapUpDetails details, Size size) {
    final center = size.center(Offset.zero);
    final delta = details.localPosition - center;
    final radius = math.min(size.width, size.height) * 0.34;
    final strokeWidth = math.min(size.width, size.height) * 0.16;
    final distance = delta.distance;

    if (distance < radius - strokeWidth / 2) {
      widget.onSelectionChanged(null);
      return;
    }
    if (distance > radius + strokeWidth / 2 || widget.total <= 0) return;

    var angle = (math.atan2(delta.dy, delta.dx) + math.pi / 2) % (math.pi * 2);
    if (angle < 0) angle += math.pi * 2;
    var cursor = 0.0;
    for (final category in widget.categories) {
      final amount = widget.totals[category.key] ?? 0;
      if (amount <= 0) continue;
      final sweep = amount / widget.total * math.pi * 2;
      if (angle >= cursor && angle < cursor + sweep) {
        widget.onSelectionChanged(
          widget.selectedCategory == category.key ? null : category.key,
        );
        return;
      }
      cursor += sweep;
    }
  }

  @override
  Widget build(BuildContext context) {
    CategoryInfo? selected;
    for (final category in widget.categories) {
      if (category.key == widget.selectedCategory) {
        selected = category;
        break;
      }
    }
    final selectedAmount = selected == null
        ? widget.total
        : widget.totals[selected.key] ?? 0;
    final selectedPercent = widget.total == 0
        ? 0.0
        : selectedAmount / widget.total * 100;

    return SizedBox(
      height: 270,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final diameter = math.min(270.0, constraints.maxWidth);
          final size = Size(diameter, diameter);
          return Center(
            child: SizedBox(
              width: diameter,
              height: diameter,
              child: GestureDetector(
                key: widget.chartKey,
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _handleTap(details, size),
                child: AnimatedBuilder(
                  animation: Listenable.merge([
                    _dataController,
                    _selectionController,
                  ]),
                  builder: (context, _) => CustomPaint(
                    painter: _SpendingDonutPainter(
                      categories: widget.categories,
                      totals: widget.totals,
                      total: widget.total,
                      selectedCategory: selected?.key,
                      progress: Curves.easeOutCubic.transform(
                        _dataController.value,
                      ),
                      selectionProgress: Curves.easeOutCubic.transform(
                        _selectionController.value,
                      ),
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(54),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, animation) =>
                                  FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween<Offset>(
                                        begin: const Offset(0, 0.16),
                                        end: Offset.zero,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                              child: FittedBox(
                                key: ValueKey(
                                  '${selected?.key ?? 'total'}|'
                                  '${selectedAmount.toStringAsFixed(2)}',
                                ),
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  formatRs(selectedAmount),
                                  key: const ValueKey(
                                    'analyticsDonutCenterTotal',
                                  ),
                                  maxLines: 1,
                                  style: KharchaTypography.titleLarge.copyWith(
                                    fontSize: 27,
                                    color: KharchaColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              selected?.label.toUpperCase() ?? 'TOTAL SPENDING',
                              key: const ValueKey(
                                'analyticsDonutCenterCategory',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KharchaTypography.tagLabel.copyWith(
                                color: KharchaColors.textSecondary,
                                letterSpacing: 1.15,
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(height: 4),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              child: Text(
                                selected == null
                                    ? '${widget.transactionCount} expenses'
                                    : '${selectedPercent.toStringAsFixed(1)}% of spending',
                                key: ValueKey(
                                  '${selected?.key ?? 'total'}|'
                                  '${selected == null ? widget.transactionCount : selectedPercent}',
                                ),
                                maxLines: 1,
                                style: KharchaTypography.caption.copyWith(
                                  color: KharchaColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SpendingDonutPainter extends CustomPainter {
  final List<CategoryInfo> categories;
  final Map<String, double> totals;
  final double total;
  final String? selectedCategory;
  final double progress;
  final double selectionProgress;

  const _SpendingDonutPainter({
    required this.categories,
    required this.totals,
    required this.total,
    required this.selectedCategory,
    required this.progress,
    required this.selectionProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final diameter = math.min(size.width, size.height);
    final baseRadius = diameter * 0.34;
    final strokeWidth = diameter * 0.16;
    final rect = Rect.fromCircle(center: center, radius: baseRadius);

    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = KharchaColors.surfaceBright,
    );

    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final category in categories) {
      final amount = totals[category.key] ?? 0;
      if (amount <= 0) continue;
      final fullSweep = amount / total * math.pi * 2;
      final sweep = fullSweep * progress;
      final selected = selectedCategory == category.key;
      final emphasis = selected ? selectionProgress : 0.0;
      final radius = baseRadius + emphasis * diameter * 0.014;
      final segmentStroke = strokeWidth + emphasis * diameter * 0.012;
      final arcRect = Rect.fromCircle(center: center, radius: radius);
      final gap = math.min(0.055, fullSweep * 0.18);
      final visibleSweep = math.max(0.0, sweep - gap * progress);
      if (visibleSweep <= 0) {
        start += fullSweep;
        continue;
      }
      final segmentStart = start + gap / 2;
      final segmentRect = Rect.fromCircle(center: center, radius: radius);
      final palette = gradientForCategory(category.key);
      final color = colorForCategory(category.key);
      final dimAlpha = 1 - selectionProgress * 0.68;

      // Soft category-tinted bloom behind the segment, then a crisp gradient
      // stroke with a restrained inset highlight for a little glassy depth.
      canvas.drawArc(
        segmentRect,
        segmentStart,
        visibleSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = segmentStroke + diameter * 0.025
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(
            alpha: (selected ? 0.25 + emphasis * 0.18 : 0.13) * dimAlpha,
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );

      canvas.save();
      canvas.translate(0, diameter * 0.006);
      canvas.drawArc(
        arcRect,
        segmentStart,
        visibleSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = segmentStroke
          ..strokeCap = StrokeCap.round
          ..color = Colors.black.withValues(alpha: 0.52)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.restore();

      final shaderRect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(
        segmentRect,
        segmentStart,
        visibleSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = segmentStroke
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: segmentStart,
            endAngle: segmentStart + visibleSweep,
            colors: palette,
            stops: const [0, 0.52, 1],
          ).createShader(shaderRect)
          ..color = Colors.white.withValues(alpha: dimAlpha),
      );

      canvas.drawArc(
        segmentRect,
        segmentStart,
        visibleSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = segmentStroke * 0.12
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: segmentStart,
            endAngle: segmentStart + visibleSweep,
            colors: [
              Colors.white.withValues(alpha: 0.12 * dimAlpha),
              Colors.white.withValues(alpha: 0.025 * dimAlpha),
              Colors.white.withValues(alpha: 0.08 * dimAlpha),
            ],
          ).createShader(shaderRect),
      );
      start += fullSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _SpendingDonutPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.total != total ||
      oldDelegate.selectedCategory != selectedCategory ||
      oldDelegate.selectionProgress != selectionProgress ||
      oldDelegate.totals != totals ||
      oldDelegate.categories != categories;
}

class _SpendingRingsPainter extends CustomPainter {
  final List<CategoryInfo> categories;
  final Map<String, double> totals;
  final double total;
  final double progress;

  const _SpendingRingsPainter({
    required this.categories,
    required this.totals,
    required this.total,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final shortest = math.min(size.width, size.height);
    final count = math.min(categories.length, 5);
    for (var index = 0; index < count; index++) {
      final category = categories[index];
      final color = colorForCategory(category.key);
      final radius = shortest * 0.42 - index * 18;
      if (radius <= 0) continue;
      final rect = Rect.fromCircle(center: center, radius: radius);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.11);
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, stroke);

      final share = total == 0 ? 0.0 : (totals[category.key] ?? 0) / total;
      if (share <= 0) continue;
      final gradientPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: math.pi * 1.5,
          colors: [
            color.withValues(alpha: 0.55),
            color,
            color.withValues(alpha: 0.9),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(rect);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * share * progress,
        false,
        gradientPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpendingRingsPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.total != total ||
      oldDelegate.totals != totals ||
      oldDelegate.categories != categories;
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final String? trailing;

  const _SectionHeading({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(title, style: KharchaTypography.title)),
        if (trailing != null)
          Text(
            trailing!,
            style: KharchaTypography.caption.copyWith(
              color: KharchaColors.textMuted,
            ),
          ),
      ],
    );
  }
}

class _CategoryLegend extends StatelessWidget {
  final List<CategoryInfo> categories;
  final Map<String, double> totals;
  final double total;
  final String? selectedCategory;
  final ValueChanged<String> onSelected;

  const _CategoryLegend({
    required this.categories,
    required this.totals,
    required this.total,
    required this.selectedCategory,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: categories.map((category) {
        final amount = totals[category.key] ?? 0;
        final color = colorForCategory(category.key);
        final percent = total == 0 ? 0 : amount / total * 100;
        final selected = selectedCategory == category.key;
        final dimmed = selectedCategory != null && !selected;
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: dimmed ? 0.42 : 1,
          child: InkWell(
            key: ValueKey('analyticsCategory${category.key}'),
            onTap: () => onSelected(category.key),
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: selected
                    ? KharchaColors.surfaceBright
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      category.label,
                      style: KharchaTypography.body.copyWith(
                        fontWeight: selected ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                  Text(
                    '${percent.toStringAsFixed(0)}%',
                    style: KharchaTypography.caption.copyWith(
                      color: KharchaColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 18),
                  Text(
                    formatRs(amount),
                    style: KharchaTypography.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _ComparisonBadge extends StatelessWidget {
  final double current;
  final double previous;

  const _ComparisonBadge({required this.current, required this.previous});

  @override
  Widget build(BuildContext context) {
    final change = (current - previous) / previous * 100;
    final increased = change >= 0;
    final color = increased ? KharchaColors.danger : KharchaColors.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          increased ? Icons.trending_up : Icons.trending_down,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(
          '${change.abs().toStringAsFixed(0)}% vs prior',
          style: KharchaTypography.caption.copyWith(color: color),
        ),
      ],
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final double averageDaily;
  final String highestDay;
  final String? highestCategory;
  final int totalCount;

  const _StatsGrid({
    required this.averageDaily,
    required this.highestDay,
    required this.highestCategory,
    required this.totalCount,
  });

  @override
  Widget build(BuildContext context) {
    final metrics = [
      ('Transactions', '$totalCount'),
      ('Daily average', formatRs(averageDaily)),
      ('Highest day', highestDay),
      ('Top category', highestCategory ?? '—'),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: metrics.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 82,
        crossAxisSpacing: 12,
        mainAxisSpacing: 8,
      ),
      itemBuilder: (context, index) {
        final (label, value) = metrics[index];
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
          decoration: BoxDecoration(
            color: KharchaColors.surface,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: KharchaTypography.caption.copyWith(
                  color: KharchaColors.textMuted,
                ),
              ),
              const Spacer(),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KharchaTypography.body.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SpendingBars extends StatelessWidget {
  final List<Transaction> transactions;
  final DateTimeRange range;
  final bool yearly;

  const _SpendingBars({
    required this.transactions,
    required this.range,
    required this.yearly,
  });

  @override
  Widget build(BuildContext context) {
    final points = <(String, double)>[];
    if (yearly) {
      for (var month = 1; month <= 12; month++) {
        final monthTotal = transactions
            .where((t) => t.date.month == month)
            .fold<double>(0, (sum, t) => sum + t.amount);
        points.add((_monthLabel(month), monthTotal));
      }
    } else {
      final days = math.min(
        7,
        math.max(1, range.end.difference(range.start).inDays + 1),
      );
      for (var offset = days - 1; offset >= 0; offset--) {
        final date = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
        ).subtract(Duration(days: offset));
        final amount = transactions
            .where(
              (t) =>
                  t.date.year == date.year &&
                  t.date.month == date.month &&
                  t.date.day == date.day,
            )
            .fold<double>(0, (sum, t) => sum + t.amount);
        points.add((_weekdayLabel(date.weekday), amount));
      }
    }
    final maxAmount = points.fold<double>(
      0,
      (max, point) => point.$2 > max ? point.$2 : max,
    );
    return SizedBox(
      height: 142,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: points.map((point) {
          final height = maxAmount == 0 ? 0.0 : point.$2 / maxAmount * 90;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                        height: height.clamp(3, 90),
                        width: 13,
                        decoration: BoxDecoration(
                          color: point.$2 == 0
                              ? KharchaColors.surfaceBright
                              : KharchaColors.primary,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    point.$1,
                    style: KharchaTypography.caption.copyWith(
                      color: KharchaColors.textMuted,
                      fontSize: 11,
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

  String _monthLabel(int month) => const [
    'J',
    'F',
    'M',
    'A',
    'M',
    'J',
    'J',
    'A',
    'S',
    'O',
    'N',
    'D',
  ][month - 1];

  String _weekdayLabel(int day) =>
      const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1];
}

class _MonthlySpendingLine extends StatelessWidget {
  final List<Transaction> transactions;
  final int year;
  final String dataRevision;

  const _MonthlySpendingLine({
    required this.transactions,
    required this.year,
    required this.dataRevision,
  });

  @override
  Widget build(BuildContext context) {
    final monthlyTotals = List<double>.generate(12, (index) {
      final month = index + 1;
      return transactions
          .where((transaction) => transaction.date.month == month)
          .fold<double>(0, (sum, transaction) => sum + transaction.amount);
    });
    final revision = '$dataRevision|${monthlyTotals.join(',')}';
    return SizedBox(
      height: 176,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(revision),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, progress, _) => CustomPaint(
          key: const ValueKey('analyticsMonthlyTrendChart'),
          painter: _MonthlySpendingLinePainter(
            totals: monthlyTotals,
            year: year,
            progress: progress,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _MonthlySpendingLinePainter extends CustomPainter {
  final List<double> totals;
  final int year;
  final double progress;

  const _MonthlySpendingLinePainter({
    required this.totals,
    required this.year,
    required this.progress,
  });

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || totals.length != 12) return;

    const left = 8.0;
    const right = 8.0;
    const top = 12.0;
    const bottom = 28.0;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final baseline = top + chartHeight;
    final maxTotal = totals.fold<double>(
      0,
      (maximum, amount) => amount > maximum ? amount : maximum,
    );
    final step = chartWidth / (totals.length - 1);
    final points = List<Offset>.generate(totals.length, (index) {
      final amount = maxTotal == 0 ? 0.0 : totals[index] / maxTotal;
      return Offset(
        left + step * index,
        baseline - chartHeight * amount * progress,
      );
    });

    final gridPaint = Paint()
      ..color = KharchaColors.outlineVariant
      ..strokeWidth = 1;
    for (var row = 0; row < 3; row++) {
      final y = top + chartHeight * row / 2;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width - right, y),
        gridPaint,
      );
    }

    if (maxTotal > 0) {
      final linePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        linePath.lineTo(point.dx, point.dy);
      }
      final areaPath = Path.from(linePath)
        ..lineTo(points.last.dx, baseline)
        ..lineTo(points.first.dx, baseline)
        ..close();
      canvas.drawPath(
        areaPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              KharchaColors.primary.withValues(alpha: 0.24),
              KharchaColors.primary.withValues(alpha: 0.01),
            ],
          ).createShader(Rect.fromLTWH(left, top, chartWidth, chartHeight)),
      );
      canvas.drawPath(
        linePath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = KharchaColors.primary,
      );
      for (var index = 0; index < points.length; index++) {
        if (totals[index] <= 0) continue;
        canvas.drawCircle(
          points[index],
          3.5,
          Paint()..color = KharchaColors.primary,
        );
        canvas.drawCircle(
          points[index],
          1.5,
          Paint()..color = KharchaColors.background,
        );
      }
    }

    for (var index = 0; index < _months.length; index++) {
      final painter = TextPainter(
        text: TextSpan(
          text: _months[index],
          style: KharchaTypography.caption.copyWith(
            color: KharchaColors.textMuted,
            fontSize: 10,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: step);
      painter.paint(
        canvas,
        Offset(left + step * index - painter.width / 2, baseline + 7),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlySpendingLinePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.year != year ||
      oldDelegate.totals != totals;
}

class _AnalyticsEmptyState extends StatelessWidget {
  const _AnalyticsEmptyState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 72, horizontal: 24),
      child: Column(
        children: [
          Icon(FeatherIcons.activity, size: 34, color: KharchaColors.textMuted),
          SizedBox(height: 14),
          Text('No spending in this period', style: KharchaTypography.title),
          SizedBox(height: 6),
          Text(
            'Choose another range or log an expense to see your real spending trends.',
            textAlign: TextAlign.center,
            style: KharchaTypography.caption,
          ),
        ],
      ),
    );
  }
}
