import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../shared/models/mock_data.dart';

Future<void> showBudgetSetupScreen(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute(builder: (context) => const BudgetSetupScreen()),
  );
}

const _minTimeOptions = ['2 min', '5 min', '10 min'];

class BudgetSetupScreen extends StatefulWidget {
  const BudgetSetupScreen({super.key});

  @override
  State<BudgetSetupScreen> createState() => _BudgetSetupScreenState();
}

class _BudgetSetupScreenState extends State<BudgetSetupScreen> {
  final _monthlyController =
      TextEditingController(text: MockBudget.monthly.toStringAsFixed(0));
  final _weeklyController = TextEditingController(
    text: MockBudget.weeklyAllowance.toStringAsFixed(0),
  );
  final _familyController = TextEditingController();

  bool _familyBudgetEnabled = false;
  bool _alertAt80 = true;
  bool _alertWhenExceeded = true;
  bool _weeklyDigest = false;
  bool _endOfDaySummary = false;
  int _minTimeIndex = 1;
  bool _isSaving = false;

  @override
  void dispose() {
    _monthlyController.dispose();
    _weeklyController.dispose();
    _familyController.dispose();
    super.dispose();
  }

  Future<void> _onWeeklyDigestChanged(bool value) async {
    setState(() => _weeklyDigest = value);
    await NotificationService.instance.setWeeklyDigestEnabled(value);
  }

  Future<void> _onEndOfDayChanged(bool value) async {
    setState(() => _endOfDaySummary = value);
    await NotificationService.instance.setEndOfDaySummaryEnabled(value);
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Budget settings saved.')),
    );
    Navigator.of(context).pop();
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
                  const Text('Budget setup', style: KharchaTypography.title),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    _amountField('Monthly budget', _monthlyController),
                    const SizedBox(height: 16),
                    _amountField('Weekly allowance', _weeklyController),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Family budget', style: KharchaTypography.body),
                        Switch(
                          value: _familyBudgetEnabled,
                          onChanged: (v) => setState(() => _familyBudgetEnabled = v),
                          activeTrackColor: KharchaColors.primary,
                        ),
                      ],
                    ),
                    if (_familyBudgetEnabled) ...[
                      const SizedBox(height: 8),
                      _amountField('Family budget amount', _familyController),
                    ],
                    const SizedBox(height: 24),
                    const Text('Alerts', style: KharchaTypography.tagLabel),
                    const SizedBox(height: 8),
                    _toggleRow(
                      'Alert at 80% of monthly budget',
                      _alertAt80,
                      (v) => setState(() => _alertAt80 = v),
                    ),
                    _toggleRow(
                      'Alert when budget exceeded',
                      _alertWhenExceeded,
                      (v) => setState(() => _alertWhenExceeded = v),
                    ),
                    _toggleRow(
                      'Weekly digest every Sunday',
                      _weeklyDigest,
                      _onWeeklyDigestChanged,
                    ),
                    _toggleRow(
                      'End-of-day summary at 8 PM',
                      _endOfDaySummary,
                      _onEndOfDayChanged,
                    ),
                    const SizedBox(height: 24),
                    const Text('Minimum time before prompt', style: KharchaTypography.tagLabel),
                    const SizedBox(height: 8),
                    Row(
                      children: _minTimeOptions.asMap().entries.map((entry) {
                        final selected = entry.key == _minTimeIndex;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              onTap: () => setState(() => _minTimeIndex = entry.key),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? KharchaColors.primary
                                      : KharchaColors.surface,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  entry.value,
                                  style: KharchaTypography.caption.copyWith(
                                    color: selected
                                        ? Colors.white
                                        : KharchaColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Save Budget'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _amountField(String label, TextEditingController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: KharchaTypography.caption),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: KharchaTypography.body,
          decoration: InputDecoration(
            prefixText: 'Rs. ',
            prefixStyle: KharchaTypography.body,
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

  Widget _toggleRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: KharchaTypography.body)),
          Switch(
            value: value,
            onChanged: onChanged,
            activeTrackColor: KharchaColors.primary,
          ),
        ],
      ),
    );
  }
}
