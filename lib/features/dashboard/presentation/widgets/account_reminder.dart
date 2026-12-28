import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../auth_onboarding/presentation/pages/login_screen.dart';

/// Suggests an account once someone has expenses worth backing up. Closing
/// it, or following it, means it never comes back.
class AccountReminder extends StatefulWidget {
  const AccountReminder({super.key, required this.expenseCount});

  static const minimumExpenses = 10;

  final int expenseCount;

  @override
  State<AccountReminder> createState() => _AccountReminderState();
}

class _AccountReminderState extends State<AccountReminder> {
  static const _doneKey = 'kharcha_account_reminder_done';

  bool _done = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _done = prefs.getBool(_doneKey) ?? false);
    }, onError: (Object _) {});
  }

  Future<void> _finish() async {
    setState(() => _done = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_doneKey, true);
  }

  @override
  Widget build(BuildContext context) {
    if (_done || widget.expenseCount < AccountReminder.minimumExpenses) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      decoration: BoxDecoration(
        color: KharchaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Back up your ${widget.expenseCount} expenses',
                  style: KharchaTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                onPressed: _finish,
                tooltip: 'Dismiss',
                icon: const Icon(
                  FeatherIcons.x,
                  size: 18,
                  color: KharchaColors.textSecondary,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              'They are only on this phone. A free account keeps them if you '
              'lose it.',
              style: KharchaTypography.body.copyWith(
                color: KharchaColors.textSecondary,
                height: 1.45,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () {
              _finish();
              openSignUp(context);
            },
            child: const Text('Create an account'),
          ),
        ],
      ),
    );
  }
}
