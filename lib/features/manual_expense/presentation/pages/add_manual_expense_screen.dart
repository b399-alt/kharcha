import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../shared/models/mock_data.dart';
import '../../../../shared/models/transaction.dart';
import '../../../../shared/utils/date_format.dart';
import '../../../../shared/widgets/type_toggle.dart';

/// Opens the manual add/edit form. Pass [existing] to edit a transaction in
/// place (id and GPS stamp are preserved); omit it to create a new one.
/// Returns the resulting [Transaction], or null if the user backed out.
Future<Transaction?> showAddManualExpenseScreen(
  BuildContext context, {
  Transaction? existing,
}) {
  return Navigator.of(context).push<Transaction>(
    MaterialPageRoute(
      builder: (context) => AddManualExpenseScreen(existing: existing),
    ),
  );
}

class AddManualExpenseScreen extends StatefulWidget {
  final Transaction? existing;

  const AddManualExpenseScreen({super.key, this.existing});

  @override
  State<AddManualExpenseScreen> createState() => _AddManualExpenseScreenState();
}

class _AddManualExpenseScreenState extends State<AddManualExpenseScreen> {
  late final _placeController =
      TextEditingController(text: widget.existing?.placeName ?? '');
  late final _areaController =
      TextEditingController(text: widget.existing?.area ?? '');
  late final _amountController = TextEditingController(
    text: widget.existing == null
        ? ''
        : widget.existing!.amount.toStringAsFixed(0),
  );
  late final _clientTagController =
      TextEditingController(text: widget.existing?.clientTag ?? '');

  late String _category = widget.existing?.category ?? kCategories.first.key;
  late String _expenseType = widget.existing?.expenseType ?? 'personal';
  late String _paymentMethod = widget.existing?.paymentMethod ?? 'cash';
  late DateTime _date = widget.existing?.date ?? DateTime.now();

  bool get _isEditing => widget.existing != null;

  @override
  void dispose() {
    _placeController.dispose();
    _areaController.dispose();
    _amountController.dispose();
    _clientTagController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 1),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  bool get _canSave =>
      _placeController.text.trim().isNotEmpty &&
      (double.tryParse(_amountController.text) ?? 0) > 0;

  void _save() {
    final amount = double.tryParse(_amountController.text) ?? 0;
    final now = DateTime.now();
    final result = Transaction(
      id: widget.existing?.id ?? now.millisecondsSinceEpoch.toString(),
      placeName: _placeController.text.trim(),
      area: _areaController.text.trim(),
      category: _category,
      amount: amount,
      timeStamp: widget.existing?.timeStamp ?? formatTime12h(now),
      expenseType: _expenseType,
      paymentMethod: _paymentMethod,
      clientTag: _expenseType == 'business' && _clientTagController.text.isNotEmpty
          ? _clientTagController.text
          : null,
      date: _date,
      latitude: widget.existing?.latitude,
      longitude: widget.existing?.longitude,
    );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                  Text(
                    _isEditing ? 'Edit expense' : 'Add expense',
                    style: KharchaTypography.title,
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    _field('Place name', _placeController, autofocus: !_isEditing),
                    const SizedBox(height: 16),
                    _field('Area', _areaController),
                    const SizedBox(height: 16),
                    _field(
                      'Amount',
                      _amountController,
                      keyboardType: const TextInputType.numberWithOptions(),
                      prefixText: 'Rs. ',
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: KharchaColors.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              FeatherIcons.calendar,
                              size: 16,
                              color: KharchaColors.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              groupLabelForDate(_date),
                              style: KharchaTypography.body,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text('Category', style: KharchaTypography.tagLabel),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: kCategories.map((c) {
                        final selected = c.key == _category;
                        return InkWell(
                          onTap: () => setState(() => _category = c.key),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? KharchaColors.primary
                                  : KharchaColors.surface,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  c.icon,
                                  size: 14,
                                  color: selected
                                      ? Colors.white
                                      : KharchaColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  c.label,
                                  style: KharchaTypography.caption.copyWith(
                                    color: selected
                                        ? Colors.white
                                        : KharchaColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                    const Text('Type', style: KharchaTypography.tagLabel),
                    const SizedBox(height: 8),
                    TypeToggle(
                      selected: _expenseType,
                      onChanged: (v) => setState(() => _expenseType = v),
                    ),
                    if (_expenseType == 'business') ...[
                      const SizedBox(height: 12),
                      _field('Client tag', _clientTagController),
                    ],
                    const SizedBox(height: 20),
                    const Text('Payment', style: KharchaTypography.tagLabel),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _paymentPill('cash', 'Cash', FeatherIcons.dollarSign),
                        const SizedBox(width: 8),
                        _paymentPill('digital', 'Digital', FeatherIcons.creditCard),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _canSave ? _save : null,
                  child: Text(_isEditing ? 'Save changes' : 'Add expense'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    String? prefixText,
    bool autofocus = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: KharchaTypography.caption),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          autofocus: autofocus,
          onChanged: (_) => setState(() {}),
          style: KharchaTypography.body,
          decoration: InputDecoration(
            prefixText: prefixText,
            filled: true,
            fillColor: KharchaColors.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _paymentPill(String key, String label, IconData icon) {
    final selected = _paymentMethod == key;
    return InkWell(
      onTap: () => setState(() => _paymentMethod = key),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? KharchaColors.primary : KharchaColors.surface,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: selected ? Colors.white : KharchaColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: KharchaTypography.caption.copyWith(
                color: selected ? Colors.white : KharchaColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
