import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/storage/hive_setup.dart';
import '../../../geofence/presentation/widgets/spend_prompt_sheet.dart';
import '../../../manual_expense/presentation/pages/add_manual_expense_screen.dart';
import 'insights_screen.dart';
import '../../../../shared/data/transaction_repository.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/widgets/balance_card.dart';
import '../../../../shared/widgets/budget_alert_banner.dart';
import '../../../../shared/widgets/budget_progress_bar.dart';
import '../../../../shared/widgets/category_pill.dart';
import '../../../../shared/widgets/transaction_row.dart';
import '../../../../shared/widgets/weekly_bar_chart.dart';
import '../../../../shared/widgets/weekly_ring_chart.dart';

const _viewFilters = ['All', 'Personal', 'Work', 'Family'];

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onSeeAllTransactions;

  const DashboardScreen({super.key, this.onSeeAllTransactions});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _selectedView = 'All';
  bool _trackingOn = true;
  final _repository = TransactionRepository();

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String get _formattedDate {
    const weekdays = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday',
    ];
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final now = DateTime.now();
    return '${weekdays[now.weekday - 1]}, ${now.day} ${months[now.month - 1]}';
  }

  final List<Transaction> _mockRecent = List.of(mockTransactions);

  List<Transaction> _filteredTransactions(List<Transaction> source) {
    switch (_selectedView) {
      case 'Personal':
        return source.where((t) => t.expenseType == 'personal').toList();
      case 'Work':
        return source
            .where((t) => t.expenseType == 'work' || t.expenseType == 'official')
            .toList();
      case 'Family':
        return const [];
      default:
        return source;
    }
  }

  Future<void> _editTransaction(Transaction t, bool isPersisted) async {
    if (!isPersisted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Demo entries can't be edited.")),
      );
      return;
    }
    final updated = await showAddManualExpenseScreen(context, existing: t);
    if (updated != null) await _repository.add(updated);
  }

  void _deleteTransaction(Transaction t, bool isPersisted) {
    if (isPersisted) {
      _repository.delete(t.id);
    } else {
      setState(() => _mockRecent.remove(t));
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayEntry = mockWeeklyData.firstWhere((p) => p.isToday);
    final yesterdayIndex = mockWeeklyData.indexOf(todayEntry) - 1;
    final yesterdayAmount = yesterdayIndex >= 0
        ? mockWeeklyData[yesterdayIndex].amount
        : null;
    final percentUsed = MockBudget.percentUsed;
    final showEndOfDay = DateTime.now().hour >= 18;

    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _buildGreetingRow(),
            const SizedBox(height: 20),
            _buildViewToggle(),
            const SizedBox(height: 16),
            BalanceCard(
              todayAmount: todayEntry.amount,
              transactionCount: mockTransactions.length,
              topPlace: 'Civil Mall',
              yesterdayAmount: yesterdayAmount,
            ),
            const SizedBox(height: 16),
            _buildBudgetSection(percentUsed),
            const SizedBox(height: 16),
            const WeeklyRingChart(
              spent: MockBudget.weeklyAllowanceSpent,
              allowance: MockBudget.weeklyAllowance,
            ),
            const SizedBox(height: 20),
            const Text('Categories', style: KharchaTypography.title),
            const SizedBox(height: 12),
            _buildCategoryPills(),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Recent transactions', style: KharchaTypography.title),
                InkWell(
                  onTap: widget.onSeeAllTransactions,
                  child: Text('See all', style: KharchaTypography.caption.copyWith(
                    color: KharchaColors.primary,
                  )),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ValueListenableBuilder<Box<Transaction>>(
              valueListenable:
                  Hive.box<Transaction>(HiveBoxes.transactions).listenable(),
              builder: (context, box, _) {
                final combined = [...box.values, ..._mockRecent];
                final recent = _filteredTransactions(combined).take(3).toList();

                if (recent.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      "Family expenses aren't tagged yet.",
                      style: KharchaTypography.caption,
                    ),
                  );
                }

                return Column(
                  children: recent.map((t) {
                    final isPersisted = box.containsKey(t.id);
                    return Slidable(
                      key: ValueKey(t.id),
                      endActionPane: ActionPane(
                        motion: const ScrollMotion(),
                        extentRatio: 0.4,
                        children: [
                          SlidableAction(
                            onPressed: (_) => _editTransaction(t, isPersisted),
                            backgroundColor: KharchaColors.primary,
                            foregroundColor: Colors.white,
                            icon: FeatherIcons.edit2,
                            label: 'Edit',
                            borderRadius: BorderRadius.circular(12),
                          ),
                          const SizedBox(width: 6),
                          SlidableAction(
                            onPressed: (_) => _deleteTransaction(t, isPersisted),
                            backgroundColor: KharchaColors.danger,
                            foregroundColor: Colors.white,
                            icon: FeatherIcons.trash2,
                            label: 'Delete',
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ],
                      ),
                      child: TransactionRow(transaction: t),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 20),
            const Text('This week', style: KharchaTypography.title),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: KharchaColors.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const WeeklyBarChart(points: mockWeeklyData),
            ),
            if (showEndOfDay) ...[
              const SizedBox(height: 20),
              _buildEndOfDayCard(todayEntry.amount),
            ],
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _simulateGeoExit(context),
        backgroundColor: KharchaColors.primary,
        icon: const Icon(FeatherIcons.mapPin, size: 18),
        label: const Text('Simulate geo-exit'),
      ),
    );
  }

  Future<void> _simulateGeoExit(BuildContext context) async {
    const place = VisitedPlace(
      placeName: 'Nanglo Cafe',
      area: 'Durbar Marg, Kathmandu',
      category: 'food',
      exitTime: '5:42 PM',
      visitMinutes: 18,
    );
    final result = await showSpendPromptSheet(context, place: place);

    if (!context.mounted || result == null) return;

    final now = DateTime.now();
    await _repository.add(
      Transaction(
        id: now.millisecondsSinceEpoch.toString(),
        placeName: place.placeName,
        area: place.area,
        category: place.category,
        amount: result.amount,
        timeStamp: formatTime12h(now),
        expenseType: result.expenseType,
        paymentMethod: result.paymentMethod,
        clientTag: result.clientTag,
        date: now,
      ),
    );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved ${formatRs(result.amount)} at Nanglo Cafe'),
      ),
    );
  }

  Widget _buildGreetingRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_greeting, style: KharchaTypography.titleLarge),
              const SizedBox(height: 4),
              Text(_formattedDate, style: KharchaTypography.caption),
            ],
          ),
        ),
        InkWell(
          onTap: () => showInsightsScreen(context),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: KharchaColors.surface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Icon(
              FeatherIcons.barChart2,
              size: 16,
              color: KharchaColors.textSecondary,
            ),
          ),
        ),
        InkWell(
          onTap: () => setState(() => _trackingOn = !_trackingOn),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: (_trackingOn ? KharchaColors.success : KharchaColors.danger)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: _trackingOn
                        ? KharchaColors.success
                        : KharchaColors.danger,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _trackingOn ? 'Tracking on' : 'Tracking off',
                  style: KharchaTypography.tagLabel.copyWith(
                    color: _trackingOn
                        ? KharchaColors.success
                        : KharchaColors.danger,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildViewToggle() {
    return Row(
      children: _viewFilters.map((filter) {
        final selected = _selectedView == filter;
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            onTap: () => setState(() => _selectedView = filter),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? KharchaColors.primary : KharchaColors.surface,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                filter,
                style: KharchaTypography.caption.copyWith(
                  color: selected ? Colors.white : KharchaColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBudgetSection(double percentUsed) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BudgetProgressBar(spent: MockBudget.spent, total: MockBudget.monthly),
          if (percentUsed >= 80) ...[
            const SizedBox(height: 12),
            BudgetAlertBanner(
              level: percentUsed >= 100
                  ? BudgetAlertLevel.danger
                  : BudgetAlertLevel.warning,
              message: percentUsed >= 100
                  ? 'Budget exceeded'
                  : '${percentUsed.toStringAsFixed(0)}% of your monthly budget used',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryPills() {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: kCategories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = kCategories[index];
          return CategoryPill(
            icon: category.icon,
            label: category.label,
            amount: mockCategoryTotals[category.key] ?? 0,
          );
        },
      ),
    );
  }

  Widget _buildEndOfDayCard(double todayAmount) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KharchaColors.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: KharchaColors.border),
      ),
      child: Row(
        children: [
          const Icon(FeatherIcons.moon, size: 20, color: KharchaColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Today's summary", style: KharchaTypography.body.copyWith(
                  fontWeight: FontWeight.w600,
                )),
                const SizedBox(height: 4),
                Text(
                  'You spent ${formatRs(todayAmount)} across ${mockTransactions.length} places today.',
                  style: KharchaTypography.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
