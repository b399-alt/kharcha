import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/widgets/auth_text_field.dart';
import '../../../../shared/widgets/avatar_picker.dart';
import 'budget_onboarding_screen.dart';

// Mirrors the backend's EMAIL_PATTERN in server/routes/auth.js - simple
// something@something.tld check, not full RFC 5322.
final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

// Mirrors the backend's RESPECTED_EMAIL_DOMAINS in server/routes/auth.js.
// A format-only check lets through throwaway domains like "@we.com" that
// aren't real inboxes - restricting signup to known major providers is a
// stronger, if imperfect, signal that the address is real and reachable.
const _respectedEmailDomains = {
  'gmail.com',
  'googlemail.com',
  'yahoo.com',
  'yahoo.co.uk',
  'yahoo.co.in',
  'ymail.com',
  'hotmail.com',
  'hotmail.co.uk',
  'outlook.com',
  'outlook.co.uk',
  'live.com',
  'msn.com',
  'icloud.com',
  'me.com',
  'mac.com',
  'aol.com',
  'protonmail.com',
  'proton.me',
  'zoho.com',
  'gmx.com',
  'yandex.com',
  'mail.com',
};

bool _isRespectedEmailDomain(String email) {
  final domain = email.split('@').last.toLowerCase();
  return _respectedEmailDomains.contains(domain);
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String? _photoBase64;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      await AuthController.instance.signUp(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        photoBase64: _photoBase64,
      );
      await TransactionStore.instance.loadForCurrentUser();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const BudgetOnboardingScreen()),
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
      body: Stack(
        children: [
          // Decorative background glow, same treatment as the Login screen.
          Positioned(
            top: -100,
            right: -80,
            child: _BackgroundGlow(color: KharchaColors.primary),
          ),
          Positioned(
            bottom: -100,
            left: -80,
            child: _BackgroundGlow(color: KharchaColors.secondary),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back,
                          color: KharchaColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Create your account',
                            style: KharchaTypography.headlineLgMobile,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your expenses stay on this device - this account is '
                            'just so you can sign in.',
                            style: KharchaTypography.bodyMd.copyWith(
                              color: KharchaColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 32),
                          Center(
                            child: Column(
                              children: [
                                AvatarPicker(
                                  photoBase64: _photoBase64,
                                  onChanged: (v) => setState(() => _photoBase64 = v),
                                  size: 112,
                                ),
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: () => setState(() => _photoBase64 = null),
                                  child: Text(
                                    _photoBase64 == null
                                        ? 'Add a photo (optional)'
                                        : 'Remove photo',
                                    style: KharchaTypography.labelSm.copyWith(
                                      color: KharchaColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          AuthTextField(
                            label: 'Full Name',
                            placeholder: 'John Doe',
                            controller: _nameController,
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Enter your name.'
                                : null,
                          ),
                          const SizedBox(height: 20),
                          AuthTextField(
                            label: 'Email Address',
                            placeholder: 'name@example.com',
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) {
                              final email = v?.trim() ?? '';
                              if (email.isEmpty) return 'Enter your email.';
                              if (!_emailPattern.hasMatch(email)) {
                                return 'Enter a valid email address.';
                              }
                              if (!_isRespectedEmailDomain(email)) {
                                return 'Use a Gmail, Yahoo, Outlook/Hotmail, iCloud, or '
                                    'other major email provider.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),
                          AuthTextField(
                            label: 'Password',
                            placeholder: '••••••••',
                            controller: _passwordController,
                            obscureText: true,
                            validator: (v) {
                              final password = v ?? '';
                              if (password.isEmpty) return 'Enter a password.';
                              if (password.length < 6) {
                                return 'Password must be at least 6 characters.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 32),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isSubmitting ? null : _submit,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: KharchaColors.primaryContainer,
                                foregroundColor: KharchaColors.onPrimaryContainer,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                elevation: 0,
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: KharchaColors.onPrimaryContainer,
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
                          const SizedBox(height: 24),
                          Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Already have an account?',
                                  style: KharchaTypography.bodyMd.copyWith(
                                    color: KharchaColors.onSurfaceVariant,
                                  ),
                                ),
                                TextButton(
                                  onPressed:
                                      _isSubmitting ? null : () => Navigator.of(context).pop(),
                                  child: Text(
                                    'Log in',
                                    style: KharchaTypography.bodyMd.copyWith(
                                      color: KharchaColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundGlow extends StatelessWidget {
  final Color color;

  const _BackgroundGlow({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 300,
      height: 300,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.06),
      ),
    );
  }
}
