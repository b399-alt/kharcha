import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import 'permission_screen.dart';

/// Shown once, right after account creation. Setting a budget here is
/// entirely optional - "Skip for now" leaves it at 0 and it can always be
/// set later from Profile.
class BudgetOnboardingScreen extends StatefulWidget {
  const BudgetOnboardingScreen({super.key});

  @override
  State<BudgetOnboardingScreen> createState() => _BudgetOnboardingScreenState();
}

class _BudgetOnboardingScreenState extends State<BudgetOnboardingScreen> {
  final _budgetController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _budgetController.dispose();
    super.dispose();
  }

  void _goToPermission() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const PermissionScreen()),
    );
  }

  Future<void> _continue() async {
    final text = _budgetController.text.trim();
    if (text.isEmpty) {
      _goToPermission();
      return;
    }

    final budget = double.tryParse(text);
    if (budget == null || budget <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid budget, or skip for now.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await AuthController.instance.updateBudget(budget);
      if (!mounted) return;
      _goToPermission();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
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
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: KharchaColors.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  FeatherIcons.dollarSign,
                  size: 32,
                  color: KharchaColors.primary,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Set your monthly budget',
                style: KharchaTypography.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                "This helps Kharcha show you how much you've got left as you "
                'spend. You can skip this and set it anytime later in Profile.',
                style: KharchaTypography.body.copyWith(
                  color: KharchaColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              const Text('Monthly budget', style: KharchaTypography.caption),
              const SizedBox(height: 6),
              TextField(
                controller: _budgetController,
                keyboardType: const TextInputType.numberWithOptions(),
                autofocus: true,
                style: KharchaTypography.body,
                decoration: InputDecoration(
                  prefixText: 'Rs. ',
                  prefixStyle: KharchaTypography.body,
                  filled: true,
                  fillColor: KharchaColors.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _continue,
                  child: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Continue'),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _isSaving ? null : _goToPermission,
                  child: const Text('Skip for now'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
