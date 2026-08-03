import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/utils/format.dart';
import '../../../../shared/widgets/transaction_row.dart';
import '../../../manual_expense/presentation/pages/add_manual_expense_screen.dart';

const _dateFilters = ['All', 'Today', 'This Week', 'This Month', 'Custom Range'];
const _typeFilters = ['All Types', 'Personal', 'Work', 'Official', 'Business'];

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _dateFilter = 'All';
  String _typeFilter = 'All Types';
  DateTimeRange? _customRange;

  List<HistoryEntry> _filterEntries(List<HistoryEntry> entries) {
    return entries.where((entry) {
      final matchesDate = switch (_dateFilter) {
        'Today' => isSameDay(entry.date, DateTime.now()),
        'This Week' => isWithinLastDays(entry.date, 7),
        'This Month' => isSameMonth(entry.date, DateTime.now()),
        'Custom Range' => _customRange == null
            ? true
            : !entry.date.isBefore(_customRange!.start) &&
                !entry.date.isAfter(
                  _customRange!.end.add(const Duration(days: 1)),
                ),
        _ => true,
      };
      final matchesType = switch (_typeFilter) {
        'Personal' => entry.transaction.expenseType == 'personal',
        'Work' => entry.transaction.expenseType == 'work',
        'Official' => entry.transaction.expenseType == 'official',
        'Business' => entry.transaction.expenseType == 'business',
        _ => true,
      };
      return matchesDate && matchesType;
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

  Future<void> _onDateFilterTap(String filter) async {
    if (filter == 'Custom Range') {
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year - 1),
        lastDate: now,
        initialDateRange: _customRange ??
            DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
      );
      if (picked == null) return;
      setState(() {
        _dateFilter = filter;
        _customRange = picked;
      });
      return;
    }
    setState(() => _dateFilter = filter);
  }

  Future<void> _deleteEntry(HistoryEntry entry) async {
    // Immediate feedback that the tap registered - without this, a slow
    // request (e.g. the free-tier backend waking from idle sleep) looks
    // identical to the app having frozen, with nothing on screen for
    // however long the network call takes.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Deleting…')),
    );
    try {
      await TransactionStore.instance.delete(entry.transaction.id);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _editEntry(HistoryEntry entry) async {
    final updated = await showAddManualExpenseScreen(
      context,
      existing: entry.transaction,
    );
    if (updated == null) return;
    try {
      await TransactionStore.instance.update(updated);
    } on TransactionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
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
              value:
                  '${groupLabelForDate(entry.date)} · ${t.timeStamp}',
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
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text('History', style: KharchaTypography.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: _FilterPillRow(
                options: _dateFilters,
                selected: _dateFilter,
                onTap: _onDateFilterTap,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _FilterPillRow(
                options: _typeFilters,
                selected: _typeFilter,
                onTap: (f) => setState(() => _typeFilter = f),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: TransactionStore.instance,
                builder: (context, _) {
                  final entries = TransactionStore.instance.transactions
                      .map((t) => HistoryEntry(transaction: t))
                      .toList();
                  final filtered = _filterEntries(entries);
                  final groups = _groupedEntries(filtered);

                  return filtered.isEmpty
                      ? _EmptyState(hasAnyExpenses: entries.isNotEmpty)
                      : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: groups.map((group) {
                        final total = group.value.fold<double>(
                          0,
                          (sum, e) => sum + e.transaction.amount,
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(group.key, style: KharchaTypography.body
                                      .copyWith(fontWeight: FontWeight.w700)),
                                  Text(
                                    formatRs(total),
                                    style: KharchaTypography.caption,
                                  ),
                                ],
                              ),
                            ),
                            ...group.value.map(
                              (entry) => Slidable(
                                key: ValueKey(entry.transaction.id),
                                endActionPane: ActionPane(
                                  motion: const ScrollMotion(),
                                  extentRatio: 0.4,
                                  children: [
                                    SlidableAction(
                                      onPressed: (_) => _editEntry(entry),
                                      backgroundColor: KharchaColors.primary,
                                      foregroundColor: Colors.white,
                                      icon: FeatherIcons.edit2,
                                      label: 'Edit',
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    const SizedBox(width: 6),
                                    SlidableAction(
                                      onPressed: (_) => _deleteEntry(entry),
                                      backgroundColor: KharchaColors.danger,
                                      foregroundColor: Colors.white,
                                      icon: FeatherIcons.trash2,
                                      label: 'Delete',
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ],
                                ),
                                child: TransactionRow(
                                  transaction: entry.transaction,
                                  onTap: () => _showDetail(entry),
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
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

class _FilterPillRow extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onTap;

  const _FilterPillRow({
    required this.options,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final option = options[index];
          final isSelected = option == selected;
          return InkWell(
            onTap: () => onTap(option),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? KharchaColors.primary : KharchaColors.surface,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                option,
                style: KharchaTypography.caption.copyWith(
                  color: isSelected ? Colors.white : KharchaColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          );
        },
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                  ? 'Nothing matches this filter yet. Try a different range or type.'
                  : "They'll show up here once Kharcha detects your first "
                      'visit - or add one manually from the Home tab.',
              style: KharchaTypography.caption,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
