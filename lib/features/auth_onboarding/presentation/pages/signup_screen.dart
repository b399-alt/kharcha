import 'dart:convert';

import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../shared/widgets/auth_text_field.dart';
import '../../../../shared/widgets/avatar_picker.dart';

// Mirrors the backend's EMAIL_PATTERN in server/routes/auth.js - simple
// something@something.tld check, not full RFC 5322.
final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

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
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'If registration can be completed for this address, verify the email link before signing in.',
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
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
                        style: KharchaTypography.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Your expenses sync securely to your account.',
                        style: KharchaTypography.body.copyWith(
                          color: KharchaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Center(
                        child: Column(
                          children: [
                            AvatarPicker(
                              photoBase64: _photoBase64,
                              onChanged: (v) =>
                                  setState(() => _photoBase64 = v),
                              size: 112,
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _photoBase64 = null),
                              child: Text(
                                _photoBase64 == null
                                    ? 'Add a photo (optional)'
                                    : 'Remove photo',
                                style: KharchaTypography.tagLabel.copyWith(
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
                          if (password.length < 12) {
                            return 'Password must be at least 12 characters.';
                          }
                          if (utf8.encode(password).length > 256) {
                            return 'Password must be no more than 256 bytes.';
                          }
                          return null;
                        },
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
                              style: KharchaTypography.body.copyWith(
                                color: KharchaColors.textSecondary,
                              ),
                            ),
                            TextButton(
                              onPressed: _isSubmitting
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: Text(
                                'Log in',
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
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
