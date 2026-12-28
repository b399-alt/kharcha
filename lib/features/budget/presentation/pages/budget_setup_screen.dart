import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../geofence/data/geofence_manager.dart';

/// Returns true if the budget was actually changed, so Profile knows to
/// refresh its "Set monthly budget" row with the new value.
Future<bool> showBudgetSetupScreen(BuildContext context) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (context) => const BudgetSetupScreen()),
  );
  return result ?? false;
}

const _minTimeOptions = ['2 min', '5 min', '10 min'];
const _minTimeMinutes = [2, 5, 10];

class BudgetSetupScreen extends StatefulWidget {
  const BudgetSetupScreen({super.key});

  @override
  State<BudgetSetupScreen> createState() => _BudgetSetupScreenState();
}

class _BudgetSetupScreenState extends State<BudgetSetupScreen> {
  late final _monthlyController = TextEditingController(
    text: (AuthController.instance.currentUser?.monthlyBudget ?? 0) == 0
        ? ''
        : AuthController.instance.currentUser!.monthlyBudget.toStringAsFixed(0),
  );

  late bool _alertWhenExceeded =
      AuthController.instance.currentUser?.alertWhenExceeded ?? true;
  bool _weeklyDigest = false;
  bool _endOfDaySummary = false;
  late int _minTimeIndex = _minTimeMinutes
      .indexOf(AuthController.instance.currentUser?.minDwellMinutes ?? 5)
      .clamp(0, _minTimeMinutes.length - 1);
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _weeklyDigest = prefs.getBool(weeklyDigestKey) ?? false;
      _endOfDaySummary = prefs.getBool(endOfDaySummaryKey) ?? false;
    });
  }

  /// Applies a reminder choice, and says so if it can't currently appear.
  Future<void> _applyReminder(
    Future<void> Function() apply,
    VoidCallback undo, {
    required bool enabled,
  }) async {
    String? problem;
    try {
      await apply();
      final prefs = await SharedPreferences.getInstance();
      if (enabled &&
          (!(prefs.getBool('kharcha_notifications') ?? true) ||
              !await NotificationService.instance.notificationsEnabled)) {
        problem = 'Turn on Notifications in Profile to receive this reminder.';
      }
    } catch (_) {
      problem = "Couldn't change this reminder. Try again.";
      if (mounted) setState(undo);
    }
    if (problem == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  void dispose() {
    _monthlyController.dispose();
    super.dispose();
  }

  Future<void> _onWeeklyDigestChanged(bool value) async {
    setState(() => _weeklyDigest = value);
    await _applyReminder(
      () => NotificationService.instance.setWeeklyDigestEnabled(value),
      () => _weeklyDigest = !value,
      enabled: value,
    );
  }

  Future<void> _onEndOfDayChanged(bool value) async {
    setState(() => _endOfDaySummary = value);
    await _applyReminder(
      () => NotificationService.instance.setEndOfDaySummaryEnabled(value),
      () => _endOfDaySummary = !value,
      enabled: value,
    );
  }

  Future<void> _save() async {
    final budget = double.tryParse(_monthlyController.text.trim());
    if (budget == null || budget < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid monthly budget.')),
      );
      return;
    }

    final minDwellMinutes = _minTimeMinutes[_minTimeIndex];

    setState(() => _isSaving = true);
    try {
      await AuthController.instance.updateBudget(
        budget,
        alertWhenExceeded: _alertWhenExceeded,
        minDwellMinutes: minDwellMinutes,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }

    // Takes effect immediately rather than waiting for the next app
    // restart/session-resume to pick up the new saved value.
    GeofenceManager.instance.setDwellMinutes(minDwellMinutes);

    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Budget settings saved.')));
    Navigator.of(context).pop(true);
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
                    const SizedBox(height: 4),
                    Text(
                      'Your weekly allowance and category breakdowns are '
                      'calculated from this automatically.',
                      style: KharchaTypography.caption.copyWith(
                        color: KharchaColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text('Alerts', style: KharchaTypography.tagLabel),
                    const SizedBox(height: 8),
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
                    const Text(
                      'Minimum time before prompt',
                      style: KharchaTypography.tagLabel,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: _minTimeOptions.asMap().entries.map((entry) {
                        final selected = entry.key == _minTimeIndex;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _minTimeIndex = entry.key),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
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
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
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
