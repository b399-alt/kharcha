import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../shared/widgets/auth_text_field.dart';
import '../../../../shared/widgets/avatar_picker.dart';

Future<void> showEditProfileScreen(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (context) => const EditProfileScreen()));
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _nameController = TextEditingController(
    text: AuthController.instance.currentUser?.name ?? '',
  );
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isSavingName = false;
  bool _isSavingPassword = false;
  bool _isSavingPhoto = false;

  @override
  void dispose() {
    _nameController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _onPhotoChanged(String? photoBase64) async {
    setState(() => _isSavingPhoto = true);
    try {
      await AuthController.instance.updatePhoto(photoBase64);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSavingPhoto = false);
    }
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Name cannot be empty.')));
      return;
    }

    setState(() => _isSavingName = true);
    try {
      await AuthController.instance.updateProfile(name: name);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Name updated.')));
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSavingName = false);
    }
  }

  Future<void> _savePassword() async {
    final current = _currentPasswordController.text;
    final newPassword = _newPasswordController.text;
    final confirm = _confirmPasswordController.text;

    if (current.isEmpty || newPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your current and new password.')),
      );
      return;
    }
    if (newPassword.length < 12) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('New password must be at least 12 characters.'),
        ),
      );
      return;
    }
    if (utf8.encode(newPassword).length > 256) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('New password must be no more than 256 bytes.'),
        ),
      );
      return;
    }
    if (newPassword != confirm) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("New password and confirmation don't match."),
        ),
      );
      return;
    }

    setState(() => _isSavingPassword = true);
    try {
      await AuthController.instance.updatePassword(
        currentPassword: current,
        newPassword: newPassword,
      );
      if (!mounted) return;
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Password changed.')));
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSavingPassword = false);
    }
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
                  const Text('Edit profile', style: KharchaTypography.title),
                ],
              ),
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 8),
                    Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AvatarPicker(
                            photoBase64: AuthController
                                .instance
                                .currentUser
                                ?.photoBase64,
                            onChanged: _onPhotoChanged,
                            size: 96,
                          ),
                          if (_isSavingPhoto)
                            const SizedBox(
                              width: 96,
                              height: 96,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                        ],
                      ),
                    ),
                    Center(
                      child: Text(
                        AuthController.instance.currentUser?.email ?? '',
                        style: KharchaTypography.caption.copyWith(
                          color: KharchaColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    _sectionTitle('Name'),
                    const SizedBox(height: 8),
                    AuthTextField(label: 'Name', controller: _nameController),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _isSavingName ? null : _saveName,
                        child: _isSavingName
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Save name'),
                      ),
                    ),
                    const SizedBox(height: 28),
                    _sectionTitle('Change password'),
                    const SizedBox(height: 8),
                    AuthTextField(
                      label: 'Current password',
                      controller: _currentPasswordController,
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    AuthTextField(
                      label: 'New password',
                      controller: _newPasswordController,
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    AuthTextField(
                      label: 'Confirm new password',
                      controller: _confirmPasswordController,
                      obscureText: true,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _isSavingPassword ? null : _savePassword,
                        child: _isSavingPassword
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Change password'),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(title, style: KharchaTypography.tagLabel);
  }
}
