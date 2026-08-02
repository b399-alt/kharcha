import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../shared/widgets/auth_text_field.dart';
import 'permission_screen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

// Mirrors the backend's EMAIL_PATTERN in server/routes/auth.js - simple
// something@something.tld check, not full RFC 5322.
final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

class _SignUpScreenState extends State<SignUpScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _budgetController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final budgetText = _budgetController.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fill in your name, email, and password.')),
      );
      return;
    }
    if (!_emailPattern.hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email address.')),
      );
      return;
    }
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 6 characters.')),
      );
      return;
    }
    final budget = budgetText.isEmpty ? 0.0 : double.tryParse(budgetText);
    if (budget == null || budget < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid monthly budget, or leave it blank.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await AuthController.instance.signUp(
        name: name,
        email: email,
        password: password,
        monthlyBudget: budget,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const PermissionScreen()),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.arrow_back,
                  color: KharchaColors.textPrimary,
                ),
              ),
              // A fixed-height Column here would overflow on shorter
              // screens now that there are 4 fields instead of 3 - scroll
              // just the form itself, keeping the submit button and footer
              // link always visible below it.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      const Text('Create your account', style: KharchaTypography.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        'Your expenses stay on this device - this account is just '
                        'so you can sign in.',
                        style: KharchaTypography.body.copyWith(
                          color: KharchaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 32),
                      AuthTextField(label: 'Name', controller: _nameController),
                      const SizedBox(height: 16),
                      AuthTextField(
                        label: 'Email',
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 16),
                      AuthTextField(
                        label: 'Password',
                        controller: _passwordController,
                        obscureText: true,
                      ),
                      const SizedBox(height: 16),
                      AuthTextField(
                        label: 'Monthly budget (optional)',
                        controller: _budgetController,
                        keyboardType: const TextInputType.numberWithOptions(),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "You can set or change this later in Profile too - leave it "
                        'blank to skip for now.',
                        style: KharchaTypography.caption.copyWith(
                          color: KharchaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Sign Up'),
                ),
              ),
              if (_isSubmitting) ...[
                const SizedBox(height: 12),
                Text(
                  'The server may take up to a minute to wake up if it has '
                  "been idle - hang tight, it's still working.",
                  textAlign: TextAlign.center,
                  style: KharchaTypography.caption.copyWith(
                    color: KharchaColors.textMuted,
                  ),
                ),
              ],
              Center(
                child: TextButton(
                  onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                  child: const Text('Already have an account? Log in'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
