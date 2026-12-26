import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/config/app_config.dart';

/// Opens the configured public Privacy Policy URL in the device's browser.
///
/// Never invents or falls back to a placeholder URL: if `PRIVACY_POLICY_URL`
/// is missing or invalid, or if the device cannot open the link, a clear
/// message is shown to the user.
Future<void> openPrivacyPolicy(
  BuildContext context, {
  Uri? uriOverride,
  Future<bool> Function(Uri uri)? launcher,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uri = uriOverride ?? AppConfig.privacyPolicyUri;
  if (uri == null) {
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Privacy policy URL is not configured for this build.',
        ),
      ),
    );
    return;
  }

  try {
    final launched = launcher != null
        ? await launcher(uri)
        : await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open the privacy policy. Check your browser or internet connection.',
          ),
        ),
      );
    }
  } catch (_) {
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Could not open the privacy policy. Check your browser or internet connection.',
        ),
      ),
    );
  }
}
