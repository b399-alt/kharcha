import 'package:flutter/foundation.dart';

/// Build-time application configuration supplied via `--dart-define`.
class AppConfig {
  AppConfig._();

  static const _configuredPrivacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
  );

  /// The raw configured privacy policy URL, or an empty string if unset.
  static String get privacyPolicyUrl => _configuredPrivacyPolicyUrl.trim();

  /// Returns a validated [Uri] for the published privacy policy, or `null`
  /// when `PRIVACY_POLICY_URL` is missing or invalid. Release builds require
  /// HTTPS and never fall back to a guessed or placeholder URL.
  static Uri? get privacyPolicyUri {
    final value = privacyPolicyUrl;
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !{'http', 'https'}.contains(uri.scheme) ||
        (kReleaseMode && uri.scheme != 'https')) {
      return null;
    }
    return uri;
  }
}
