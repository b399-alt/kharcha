import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/utils/privacy_policy.dart';
import '../../../../shared/widgets/auth_text_field.dart';
import '../../../../main_navigation.dart';
import '../../../geofence/data/geofence_manager.dart';
import '../widgets/guest_data_prompt.dart';
import '../widgets/guest_start_sheet.dart';
import '../widgets/reset_password_sheet.dart';
import 'permission_screen.dart';
import 'signup_screen.dart';

void openLogin(BuildContext context) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));

/// Opens sign-up on top of the login screen, which is needed next once the
/// new address is verified.
void openSignUp(BuildContext context) {
  final navigator = Navigator.of(context);
  navigator.push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));
  navigator.push(MaterialPageRoute<void>(builder: (_) => const SignUpScreen()));
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    // Someone already using the app has been through the location setup.
    final wasGuest = AuthController.instance.isGuest;
    setState(() => _isSubmitting = true);
    try {
      await AuthController.instance.logIn(email: email, password: password);
      TransactionStore.instance.clear();
      GeofenceManager.instance.setDwellMinutes(
        AuthController.instance.currentUser?.minDwellMinutes ?? 5,
      );
      if (!mounted) return;
      final added = await offerGuestData(context);
      if (!added) await TransactionStore.instance.loadForCurrentUser();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) =>
              wasGuest ? const MainNavigation() : const PermissionScreen(),
        ),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (e.message.contains('Verify your email')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: KharchaColors.danger,
            action: SnackBarAction(
              label: 'Resend',
              textColor: Colors.white,
              onPressed: () async {
                try {
                  await AuthController.instance.resendEmailVerification(
                    email: email,
                  );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'If an unverified account exists, a verification link was sent.',
                      ),
                    ),
                  );
                } on AuthException catch (error) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(error.message)));
                }
              },
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: KharchaColors.danger,
          ),
        );
      }
    }
  }

  void _goToSignUp() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const SignUpScreen()));
  }

  void _forgotPassword() {
    showResetPasswordSheet(context, initialEmail: _emailController.text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40.0),
          child: Column(
            children: [
              if (Navigator.of(context).canPop())
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    tooltip: 'Back',
                    icon: const Icon(
                      Icons.arrow_back,
                      color: KharchaColors.primary,
                    ),
                  ),
                )
              else
                const SizedBox(height: 20),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: KharchaColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: KharchaColors.border),
                ),
                child: const Icon(
                  Icons.account_balance_wallet,
                  color: KharchaColors.primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Welcome back',
                style: KharchaTypography.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Log in to pick up right where you left off.',
                style: KharchaTypography.body.copyWith(
                  color: KharchaColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AuthTextField(
                      label: 'Email',
                      placeholder: 'name@example.com',
                      prefixIcon: Icons.mail_outline,
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      validator: (v) {
                        final email = v?.trim() ?? '';
                        if (email.isEmpty) return 'Enter your email.';
                        if (!_emailPattern.hasMatch(email)) {
                          return 'Enter a valid email address.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(left: 4.0),
                          child: Text(
                            'PASSWORD',
                            style: KharchaTypography.tagLabel,
                          ),
                        ),
                        TextButton(
                          onPressed: _forgotPassword,
                          child: Text(
                            'Forgot?',
                            style: KharchaTypography.tagLabel.copyWith(
                              color: KharchaColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    AuthTextField(
                      label: '', // Label handled above for the "Forgot?" row
                      placeholder: '••••••••',
                      prefixIcon: Icons.lock_outline,
                      controller: _passwordController,
                      obscureText: true,
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Enter your password.'
                          : null,
                    ),
                    const SizedBox(height: 32),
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
                            : const Text('Log In'),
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
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Center(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      "Don't have an account?",
                      style: KharchaTypography.body.copyWith(
                        color: KharchaColors.textSecondary,
                      ),
                    ),
                    TextButton(
                      onPressed: _isSubmitting ? null : _goToSignUp,
                      child: Text(
                        'Sign up',
                        style: KharchaTypography.body.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: KharchaColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!AuthController.instance.isGuest)
                TextButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => startWithoutAccount(context),
                  child: const Text('Continue without an account'),
                ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () => openPrivacyPolicy(context),
                  child: Text(
                    'Privacy Policy',
                    style: KharchaTypography.caption.copyWith(
                      color: KharchaColors.textMuted,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
