import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/utils/save_feedback.dart';
import '../../../../shared/widgets/transaction_row.dart';
import '../../../../shared/widgets/transaction_skeleton.dart';
import '../../../manual_expense/presentation/pages/add_manual_expense_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchController = TextEditingController();
  Timer? _searchTimer;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _searchQuery = value.trim().toLowerCase());
    });
  }

  List<HistoryEntry> _filterEntries(List<HistoryEntry> entries) {
    return entries.where((entry) {
      final query = _searchQuery;
      final transaction = entry.transaction;
      final matchesSearch =
          query.isEmpty ||
          transaction.placeName.toLowerCase().contains(query) ||
          transaction.area.toLowerCase().contains(query) ||
          transaction.category.toLowerCase().contains(query) ||
          transaction.amount.toString().contains(query);
      return matchesSearch;
    }).toList();
  }

  List<MapEntry<String, List<HistoryEntry>>> _groupedEntries(
    List<HistoryEntry> entries,
  ) {
    final sorted = List.of(entries)..sort((a, b) => b.date.compareTo(a.date));
    final groups = <String, List<HistoryEntry>>{};
    for (final entry in sorted) {
      groups.putIfAbsent(groupLabelForDate(entry.date), () => []).add(entry);
    }
    return groups.entries.toList();
  }

  Future<void> _deleteEntry(HistoryEntry entry) async {
    // The row disappears at once, so only the final result needs saying.
    await saveWithFeedback(
      () => TransactionStore.instance.delete(entry.transaction.id),
      successMessage: 'Expense deleted.',
      queuedMessage: 'Deleted here. The server will be updated later.',
    );
  }

  Future<void> _editEntry(HistoryEntry entry) async {
    final updated = await showAddManualExpenseScreen(
      context,
      existing: entry.transaction,
    );
    if (updated == null) return;
    await saveWithFeedback(() => TransactionStore.instance.update(updated));
  }

  void _showDetail(HistoryEntry entry) {
    final t = entry.transaction;
    showModalBottomSheet(
      context: context,
      backgroundColor: KharchaColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: KharchaColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Text(t.placeName, style: KharchaTypography.title),
            const SizedBox(height: 4),
            Text(t.area, style: KharchaTypography.caption),
            const SizedBox(height: 20),
            _DetailRow(
              label: 'Amount',
              value: formatRs(t.amount),
              valueColor: KharchaColors.textPrimary,
            ),
            _DetailRow(
              label: 'Date',
              value: '${groupLabelForDate(entry.date)} · ${t.timeStamp}',
            ),
            _DetailRow(
              label: 'Category',
              value: kCategories
                  .firstWhere(
                    (c) => c.key == t.category,
                    orElse: () => kCategories.last,
                  )
                  .label,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Type', style: KharchaTypography.caption),
                  ),
                  ExpenseTypeTag(expenseType: t.expenseType),
                ],
              ),
            ),
            _DetailRow(
              label: 'Payment',
              value: t.paymentMethod == 'cash' ? 'Cash' : 'Digital',
            ),
            if (t.clientTag != null)
              _DetailRow(label: 'Client', value: t.clientTag!),
            if (t.isPending)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  t.syncError == null
                      ? TransactionStore.instance.hasAccountProblem
                            ? TransactionStore.accountProblemMessage
                            : 'Stored on this phone. It will upload '
                                  'automatically.'
                      : 'Not uploaded: ${t.syncError} Swipe the expense to '
                            'edit or delete it.',
                  style: KharchaTypography.caption.copyWith(
                    color: t.syncError == null
                        ? KharchaColors.textSecondary
                        : KharchaColors.danger,
                  ),
                ),
              ),
            if (t.hasGpsStamp)
              _DetailRow(label: 'GPS stamp', value: t.gpsStampLabel),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('History', style: KharchaTypography.titleLarge),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: TextField(
                key: const Key('historySearch'),
                controller: _searchController,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search expenses',
                  prefixIcon: const Icon(FeatherIcons.search),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            _onSearchChanged('');
                          },
                          icon: const Icon(FeatherIcons.x),
                        ),
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: TransactionStore.instance,
                builder: (context, _) {
                  final entries = TransactionStore.instance.transactions
                      .map((t) => HistoryEntry(transaction: t))
                      .toList();
                  if (TransactionStore.instance.isLoading && entries.isEmpty) {
                    return const TransactionSkeleton();
                  }
                  if (TransactionStore.instance.loadError != null &&
                      entries.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              TransactionStore.instance.loadError!,
                              textAlign: TextAlign.center,
                              style: KharchaTypography.body,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () => unawaited(
                                TransactionStore.instance.loadForCurrentUser(),
                              ),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final filtered = _filterEntries(entries);
                  final groups = _groupedEntries(filtered);

                  return filtered.isEmpty
                      ? _EmptyState(hasAnyExpenses: entries.isNotEmpty)
                      : CustomScrollView(
                          slivers: groups
                              .expand((group) {
                                final total = group.value.fold<double>(
                                  0,
                                  (sum, e) => sum + e.transaction.amount,
                                );
                                return <Widget>[
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        14,
                                        20,
                                        8,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            group.key,
                                            style: KharchaTypography.body
                                                .copyWith(
                                                  color: KharchaColors
                                                      .textSecondary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          Text(
                                            formatRs(total),
                                            style: KharchaTypography.caption,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SliverPadding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    sliver: SliverList(
                                      delegate: SliverChildBuilderDelegate((
                                        context,
                                        index,
                                      ) {
                                        final entry = group.value[index];
                                        return Slidable(
                                          key: ValueKey(entry.transaction.id),
                                          endActionPane: ActionPane(
                                            motion: const ScrollMotion(),
                                            extentRatio: 0.4,
                                            children: [
                                              SlidableAction(
                                                onPressed: (_) =>
                                                    _editEntry(entry),
                                                backgroundColor:
                                                    KharchaColors.primary,
                                                foregroundColor:
                                                    KharchaColors.background,
                                                icon: FeatherIcons.edit2,
                                                label: 'Edit',
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              const SizedBox(width: 6),
                                              SlidableAction(
                                                onPressed: (_) =>
                                                    _deleteEntry(entry),
                                                backgroundColor:
                                                    KharchaColors.danger,
                                                foregroundColor: Colors.white,
                                                icon: FeatherIcons.trash2,
                                                label: 'Delete',
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ],
                                          ),
                                          child: TransactionRow(
                                            transaction: entry.transaction,
                                            onTap: () => _showDetail(entry),
                                          ),
                                        );
                                      }, childCount: group.value.length),
                                    ),
                                  ),
                                ];
                              })
                              .toList(growable: false),
                        );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: KharchaTypography.caption),
          Text(
            value,
            style: KharchaTypography.body.copyWith(
              color: valueColor ?? KharchaColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool hasAnyExpenses;

  const _EmptyState({required this.hasAnyExpenses});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - 32)
                .clamp(0, double.infinity)
                .toDouble(),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                FeatherIcons.inbox,
                size: 40,
                color: KharchaColors.textMuted,
              ),
              const SizedBox(height: 16),
              Text(
                hasAnyExpenses ? 'No expenses here' : 'No expenses yet',
                style: KharchaTypography.title,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                hasAnyExpenses
                    ? 'Nothing matches your search. Try another name or amount.'
                    : "They'll show up here once Kharcha detects your first "
                          'visit - or add one manually from the Home tab.',
                style: KharchaTypography.caption,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
