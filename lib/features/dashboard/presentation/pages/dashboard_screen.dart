import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import '../../../../shared/widgets/transaction_row.dart';
import '../../../../shared/widgets/transaction_skeleton.dart';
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
  String? _selectedCategory;

  /// Read from the manager rather than held as local state - this pill used
  /// to be a plain bool that flipped a label and did nothing else, so it
  /// would cheerfully say "Tracking on" when nothing was running at all.
  bool get _trackingOn => GeofenceManager.instance.isTracking;

  Future<void> _toggleTracking() async {
    final prefs = await SharedPreferences.getInstance();
    if (_trackingOn) {
      await GeofenceManager.instance.stop();
      await prefs.setBool('kharcha_location_tracking', false);
    } else {
      try {
        await GeofenceManager.instance.start(appNavigatorKey);
        await prefs.setBool('kharcha_location_tracking', true);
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
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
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
            .where(
              (t) => t.expenseType == 'work' || t.expenseType == 'official',
            )
            .toList();
      case 'Family':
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _deleteTransaction(Transaction t) async {
    // Immediate feedback that the tap registered - without this, a slow
    // request (e.g. the free-tier backend waking from idle sleep) looks
    // identical to the app having frozen, with nothing on screen for
    // however long the network call takes.
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Deleting…')));
    try {
      await TransactionStore.instance.delete(t.id);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addManualExpense() async {
    final created = await showAddManualExpenseScreen(context);
    if (created == null) return;
    try {
      await TransactionStore.instance.add(created);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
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
            if (TransactionStore.instance.isLoading && all.isEmpty) {
              return const TransactionSkeleton(count: 7);
            }
            final now = DateTime.now();

            final todayTx = _filteredTransactions(transactionsOn(all, now));
            final todayAmount = sumAmounts(todayTx);
            final yesterdayAmount = sumAmounts(
              _filteredTransactions(
                transactionsOn(all, now.subtract(const Duration(days: 1))),
              ),
            );

            final monthlyBudget =
                AuthController.instance.currentUser?.monthlyBudget ?? 0;
            final monthSpent = sumAmounts(transactionsInMonth(all, now));
            final monthTransactions = _filteredTransactions(
              transactionsInMonth(all, now),
            );
            final monthCategoryTotals = categoryTotals(monthTransactions);
            final monthCategories =
                kCategories
                    .where(
                      (category) =>
                          (monthCategoryTotals[category.key] ?? 0) > 0,
                    )
                    .toList()
                  ..sort(
                    (a, b) => (monthCategoryTotals[b.key] ?? 0).compareTo(
                      monthCategoryTotals[a.key] ?? 0,
                    ),
                  );
            final monthTotal = monthTransactions.fold<double>(
              0,
              (sum, transaction) => sum + transaction.amount,
            );
            final percentUsed = monthlyBudget == 0
                ? 0.0
                : monthSpent / monthlyBudget * 100;

            final week = weeklyPoints(all);

            final showEndOfDay = now.hour >= 18;

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 36),
              children: [
                _buildGreetingRow(),
                const SizedBox(height: 22),
                _buildViewToggle(),
                const SizedBox(height: 12),
                BalanceCard(
                  todayAmount: todayAmount,
                  transactionCount: todayTx.length,
                  topPlace: topPlace(todayTx),
                  yesterdayAmount: yesterdayAmount,
                  highestExpense: todayTx.isEmpty
                      ? null
                      : todayTx
                            .map((transaction) => transaction.amount)
                            .reduce((a, b) => a > b ? a : b),
                ),
                const SizedBox(height: 14),
                _buildBudgetSection(monthSpent, monthlyBudget, percentUsed),
                const SizedBox(height: 22),
                _sectionHeader(
                  'Spending distribution',
                  trailing: _selectedView == 'All'
                      ? 'This month'
                      : _selectedView,
                ),
                const SizedBox(height: 8),
                SpendingDonutChart(
                  key: const ValueKey('homeSpendingDonutWidget'),
                  chartKey: const ValueKey('homeSpendingDonutChart'),
                  categories: monthCategories,
                  totals: monthCategoryTotals,
                  total: monthTotal,
                  transactionCount: monthTransactions.length,
                  selectedCategory: _selectedCategory,
                  dataRevision:
                      '${now.year}-${now.month}|$_selectedView|'
                      '${monthTransactions.length}|$monthTotal',
                  onSelectionChanged: (category) =>
                      setState(() => _selectedCategory = category),
                ),
                const SizedBox(height: 28),
                _sectionHeader('Categories', trailing: 'This month'),
                const SizedBox(height: 10),
                _buildCategoryPills(monthTransactions),
                const SizedBox(height: 26),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Recent transactions',
                      style: KharchaTypography.title,
                    ),
                    InkWell(
                      onTap: widget.onSeeAllTransactions,
                      child: Text(
                        'See all',
                        style: KharchaTypography.caption.copyWith(
                          color: KharchaColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildRecentTransactions(all),
                const SizedBox(height: 24),
                _sectionHeader('This week', trailing: 'Daily spend'),
                const SizedBox(height: 8),
                WeeklyBarChart(points: week),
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
        child: const Icon(FeatherIcons.plus, size: 22),
      ),
    );
  }

  Widget _buildRecentTransactions(List<Transaction> all) {
    final sorted = List<Transaction>.of(all)
      ..sort((a, b) => b.date.compareTo(a.date));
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

  Widget _sectionHeader(String title, {String? trailing}) {
    return Row(
      children: [
        Expanded(child: Text(title, style: KharchaTypography.title)),
        if (trailing != null)
          Text(
            trailing,
            style: KharchaTypography.caption.copyWith(
              color: KharchaColors.textMuted,
            ),
          ),
      ],
    );
  }

  Widget _buildGreetingRow() {
    final user = AuthController.instance.currentUser;
    final name = user?.name ?? 'Guest';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        UserAvatar(name: name, photoBase64: user?.photoBase64, size: 36),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _greeting,
                style: KharchaTypography.caption.copyWith(
                  color: KharchaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 1),
              Text(name, style: KharchaTypography.title),
              const SizedBox(height: 3),
              Text(
                _formattedDate,
                style: KharchaTypography.caption.copyWith(
                  color: KharchaColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        InkWell(
          onTap: () => showInsightsScreen(context),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 34,
            height: 38,
            margin: const EdgeInsets.only(right: 2),
            child: const Icon(
              FeatherIcons.barChart2,
              size: 15,
              color: KharchaColors.textSecondary,
            ),
          ),
        ),
        InkWell(
          onTap: _toggleTracking,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(
              color:
                  (_trackingOn ? KharchaColors.success : KharchaColors.danger)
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
                const SizedBox(width: 4),
                Text(
                  _trackingOn ? 'On' : 'Off',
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _viewFilters.map((filter) {
        final selected = _selectedView == filter;
        return InkWell(
          onTap: () => setState(() {
            _selectedView = filter;
            _selectedCategory = null;
          }),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: selected
                  ? KharchaColors.primaryContainer
                  : KharchaColors.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? KharchaColors.primary.withValues(alpha: 0.6)
                    : KharchaColors.border,
              ),
            ),
            child: Text(
              filter,
              maxLines: 1,
              softWrap: false,
              style: KharchaTypography.caption.copyWith(
                color: selected
                    ? KharchaColors.onPrimaryContainer
                    : KharchaColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildBudgetSection(double spent, double budget, double percentUsed) {
    if (budget == 0) {
      return const Row(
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
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BudgetProgressBar(spent: spent, total: budget),
        if (percentUsed >=
            (AuthController.instance.currentUser?.alertThresholdPercent ??
                80)) ...[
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
    );
  }

  Widget _buildCategoryPills(List<Transaction> monthTx) {
    final totals = categoryTotals(monthTx);
    final sorted =
        kCategories
            .where((category) => (totals[category.key] ?? 0) > 0)
            .toList()
          ..sort((a, b) => (totals[b.key] ?? 0).compareTo(totals[a.key] ?? 0));
    final maxAmount = sorted.isEmpty ? 0.0 : totals[sorted.first.key] ?? 0;
    if (sorted.isEmpty) {
      return Text(
        'Your category breakdown will appear when you log an expense.',
        style: KharchaTypography.caption.copyWith(
          color: KharchaColors.textMuted,
        ),
      );
    }
    return Column(
      children: sorted.take(5).map((category) {
        final amount = totals[category.key] ?? 0;
        final color = colorForCategory(category.key);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(category.icon, size: 17, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            category.label,
                            style: KharchaTypography.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          formatRs(amount),
                          style: KharchaTypography.body.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: maxAmount == 0 ? 0 : amount / maxAmount,
                        minHeight: 3,
                        backgroundColor: KharchaColors.surfaceBright,
                        valueColor: AlwaysStoppedAnimation(color),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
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
                Text(
                  "Today's summary",
                  style: KharchaTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
