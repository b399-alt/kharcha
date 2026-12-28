import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../shared/utils/privacy_policy.dart';
import '../pages/permission_screen.dart';

/// Explains what using Kharcha without an account means, then starts it if
/// the user agrees.
Future<void> startWithoutAccount(BuildContext context) async {
  final navigator = Navigator.of(context);
  final agreed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _GuestStartSheet(),
  );
  if (agreed != true) return;

  await AuthController.instance.startAsGuest();
  TransactionStore.instance.clear();
  await TransactionStore.instance.loadForCurrentUser();
  if (!navigator.mounted) return;
  await navigator.pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const PermissionScreen()),
    (route) => false,
  );
}

class _GuestStartSheet extends StatelessWidget {
  const _GuestStartSheet();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Before you start',
            style: KharchaTypography.title.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 20),
          const _Point(
            icon: FeatherIcons.smartphone,
            title: 'Your expenses stay on this phone',
            body:
                'If you uninstall Kharcha or lose this phone, they are gone '
                'for good. A free account backs them up.',
          ),
          const _Point(
            icon: FeatherIcons.mapPin,
            title: 'You type the place names',
            body:
                'Kharcha can still remind you after a visit. Finding shop '
                'names and categories for you needs an account.',
          ),
          const _Point(
            icon: FeatherIcons.userPlus,
            title: 'You can log in later',
            body:
                "We'll ask before adding anything from this phone to an "
                'account.',
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue without an account'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => openPrivacyPolicy(context),
            child: const Text('Privacy Policy'),
          ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 20, color: KharchaColors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: KharchaTypography.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: KharchaTypography.body.copyWith(
                    color: KharchaColors.textSecondary,
                    height: 1.45,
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
