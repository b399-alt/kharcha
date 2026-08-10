import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../geofence/data/geofence_manager.dart';
import '../../../manual_expense/presentation/pages/add_manual_expense_screen.dart';
import 'insights_screen.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/utils/transaction_stats.dart';
import '../../../../shared/widgets/balance_card.dart';
import '../../../../shared/widgets/budget_alert_banner.dart';
import '../../../../shared/widgets/budget_progress_bar.dart';
import '../../../../shared/widgets/category_pill.dart';
import '../../../../shared/widgets/transaction_row.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../../../../shared/widgets/weekly_bar_chart.dart';

const _viewFilters = ['All', 'Personal', 'Work', 'Family'];

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onSeeAllTransactions;

  const DashboardScreen({super.key, this.onSeeAllTransactions});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _selectedView = 'All';

  /// Read from the manager rather than held as local state - this pill used
  /// to be a plain bool that flipped a label and did nothing else, so it
  /// would cheerfully say "Tracking on" when nothing was running at all.
  bool get _trackingOn => GeofenceManager.instance.isTracking;

  Future<void> _toggleTracking() async {
    if (_trackingOn) {
      await GeofenceManager.instance.stop();
    } else {
      try {
        await GeofenceManager.instance.start(appNavigatorKey);
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Couldn't start tracking ($e).")),
        );
      }
    }
    if (mounted) setState(() {});
  }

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

  List<Transaction> _filteredTransactions(List<Transaction> source) {
    switch (_selectedView) {
      case 'Personal':
        return source.where((t) => t.expenseType == 'personal').toList();
      case 'Work':
        return source
            .where((t) => t.expenseType == 'work' || t.expenseType == 'official')
            .toList();
      case 'Family':
        // No 'family' expenseType exists anywhere in the app yet (only
        // personal/work/official/business) - this stays empty until a
        // shared/household feature adds one.
        return source.where((t) => t.expenseType == 'family').toList();
      default:
        return source;
    }
  }

  Future<void> _editTransaction(Transaction t) async {
    final updated = await showAddManualExpenseScreen(context, existing: t);
    if (updated == null) return;
    try {
      await TransactionStore.instance.update(updated);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _deleteTransaction(Transaction t) async {
    // Immediate feedback that the tap registered - without this, a slow
    // request (e.g. the free-tier backend waking from idle sleep) looks
    // identical to the app having frozen, with nothing on screen for
    // however long the network call takes.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Deleting…')),
    );
    try {
      await TransactionStore.instance.delete(t.id);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addManualExpense() async {
    final created = await showAddManualExpenseScreen(context);
    if (created == null) return;
    try {
      await TransactionStore.instance.add(created);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: TransactionStore.instance,
          builder: (context, _) {
            final all = TransactionStore.instance.transactions;
            final now = DateTime.now();

            final todayTx = transactionsOn(all, now);
            final todayAmount = sumAmounts(todayTx);
            final yesterdayAmount =
                sumAmounts(transactionsOn(all, now.subtract(const Duration(days: 1))));

            final monthlyBudget = AuthController.instance.currentUser?.monthlyBudget ?? 0;
            final monthSpent = sumAmounts(transactionsInMonth(all, now));
            final percentUsed = monthlyBudget == 0 ? 0.0 : monthSpent / monthlyBudget * 100;

            final week = weeklyPoints(all);

            final showEndOfDay = now.hour >= 18;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _buildGreetingRow(),
                const SizedBox(height: 20),
                _buildViewToggle(),
                const SizedBox(height: 16),
                BalanceCard(
                  todayAmount: todayAmount,
                  transactionCount: todayTx.length,
                  topPlace: topPlace(todayTx),
                  yesterdayAmount: yesterdayAmount,
                ),
                const SizedBox(height: 16),
                _buildBudgetSection(monthSpent, monthlyBudget, percentUsed),
                const SizedBox(height: 20),
                const Text('Categories', style: KharchaTypography.title),
                const SizedBox(height: 12),
                _buildCategoryPills(transactionsInMonth(all, now)),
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
                _buildRecentTransactions(all),
                const SizedBox(height: 20),
                const Text('This week', style: KharchaTypography.title),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: KharchaColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: WeeklyBarChart(points: week),
                ),
                if (showEndOfDay) ...[
                  const SizedBox(height: 20),
                  _buildEndOfDayCard(todayAmount, todayTx.length),
                ],
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addManualExpense,
        backgroundColor: KharchaColors.primary,
        child: const Icon(FeatherIcons.plus, color: Colors.white),
      ),
    );
  }

  Widget _buildRecentTransactions(List<Transaction> all) {
    final sorted = List<Transaction>.of(all)..sort((a, b) => b.date.compareTo(a.date));
    final recent = _filteredTransactions(sorted).take(3).toList();

    if (recent.isEmpty) {
      final message = _selectedView == 'Family'
          ? "Family expenses aren't tagged yet."
          : 'No expenses yet. They\'ll show up here once Kharcha detects '
              'your first visit, or tap + below to add one manually.';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(message, style: KharchaTypography.caption),
      );
    }

    return Column(
      children: recent.map((t) {
        return Slidable(
          key: ValueKey(t.id),
          endActionPane: ActionPane(
            motion: const ScrollMotion(),
            extentRatio: 0.4,
            children: [
              SlidableAction(
                onPressed: (_) => _editTransaction(t),
                backgroundColor: KharchaColors.primary,
                foregroundColor: Colors.white,
                icon: FeatherIcons.edit2,
                label: 'Edit',
                borderRadius: BorderRadius.circular(12),
              ),
              const SizedBox(width: 6),
              SlidableAction(
                onPressed: (_) => _deleteTransaction(t),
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
  }

  Widget _buildGreetingRow() {
    final user = AuthController.instance.currentUser;
    final name = user?.name ?? 'Guest';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        UserAvatar(name: name, photoBase64: user?.photoBase64, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_greeting, style: KharchaTypography.titleLarge),
              const SizedBox(height: 2),
              Text(
                name,
                style: KharchaTypography.body.copyWith(fontWeight: FontWeight.w600),
              ),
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
          onTap: _toggleTracking,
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

  Widget _buildBudgetSection(double spent, double budget, double percentUsed) {
    if (budget == 0) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: KharchaColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          children: [
            Icon(FeatherIcons.target, size: 18, color: KharchaColors.primary),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                "You haven't set a monthly budget yet. Add one in Profile to "
                'track how much you have left.',
                style: KharchaTypography.caption,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BudgetProgressBar(spent: spent, total: budget),
          if (percentUsed >= (AuthController.instance.currentUser?.alertThresholdPercent ?? 80)) ...[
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

  Widget _buildCategoryPills(List<Transaction> monthTx) {
    final totals = categoryTotals(monthTx);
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
            amount: totals[category.key] ?? 0,
          );
        },
      ),
    );
  }

  Widget _buildEndOfDayCard(double todayAmount, int todayCount) {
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
                  todayCount == 0
                      ? "Nothing logged today yet."
                      : 'You spent ${formatRs(todayAmount)} across $todayCount '
                          '${todayCount == 1 ? 'place' : 'places'} today.',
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
