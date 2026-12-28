import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../shared/widgets/auth_text_field.dart';

/// Asks for an email address and sends a password-reset link to it.
Future<void> showResetPasswordSheet(
  BuildContext context, {
  String initialEmail = '',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ResetPasswordSheet(initialEmail: initialEmail),
  );
}

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

class _ResetPasswordSheet extends StatefulWidget {
  const _ResetPasswordSheet({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ResetPasswordSheet> createState() => _ResetPasswordSheetState();
}

class _ResetPasswordSheetState extends State<_ResetPasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail.trim());
  bool _isSending = false;
  String? _error;

  /// The address the link was requested for, once the server accepted it.
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_isSending || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    setState(() {
      _isSending = true;
      _error = null;
    });
    String? error;
    try {
      await AuthController.instance.requestPasswordReset(email: email);
    } on AuthException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _isSending = false;
      _error = error;
      if (error == null) _sentTo = email;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _sentTo == null ? _buildForm() : _buildSent(_sentTo!),
      ),
    );
  }

  static final _bodyStyle = KharchaTypography.body.copyWith(
    color: KharchaColors.textSecondary,
    height: 1.5,
  );

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reset your password',
            style: KharchaTypography.title.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 8),
          Text(
            "Enter your account's email and we'll send you a link to choose a "
            'new password.',
            style: _bodyStyle,
          ),
          const SizedBox(height: 24),
          AuthTextField(
            label: 'Email',
            placeholder: 'name@example.com',
            prefixIcon: Icons.mail_outline,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            autofocus: widget.initialEmail.trim().isEmpty,
            onSubmitted: _send,
            validator: (value) => _emailPattern.hasMatch(value?.trim() ?? '')
                ? null
                : 'Enter a valid email address.',
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: KharchaTypography.body.copyWith(
                  color: KharchaColors.danger,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _isSending ? null : _send,
            child: _isSending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: KharchaColors.textPrimary,
                      semanticsLabel: 'Sending',
                    ),
                  )
                : const Text('Send reset link'),
          ),
          if (_isSending) ...[
            const SizedBox(height: 12),
            Text(
              'This can take up to a minute if the server has been idle.',
              textAlign: TextAlign.center,
              style: KharchaTypography.caption.copyWith(
                color: KharchaColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSent(String email) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Icon(
            Icons.mark_email_read_outlined,
            size: 40,
            color: KharchaColors.primary,
          ),
        ),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            'Check your email',
            style: KharchaTypography.title.copyWith(fontSize: 24),
          ),
        ),
        const SizedBox(height: 8),
        // The server never says whether an address has an account.
        Text.rich(
          TextSpan(
            style: _bodyStyle,
            children: [
              const TextSpan(text: 'If '),
              TextSpan(
                text: email,
                style: const TextStyle(color: KharchaColors.textPrimary),
              ),
              const TextSpan(
                text:
                    ' has a Kharcha account, a reset link is on its way. It '
                    'works for one hour. Check your spam folder too.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back to log in'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => setState(() => _sentTo = null),
          child: const Text('Send again or change email'),
        ),
      ],
    );
  }
}
