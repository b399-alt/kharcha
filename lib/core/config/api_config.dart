import 'package:flutter/foundation.dart';

/// The deployed Kharcha backend (server/), shared by every service that
/// talks to it - auth, budget/profile, and transactions.
class ApiConfig {
  ApiConfig._();

  static const _configuredBaseUrl = String.fromEnvironment('KHARCHA_API_URL');
  static const _defaultBaseUrl = 'https://kharcha-3dlf.onrender.com';

  static String get baseUrl {
    final value = _configuredBaseUrl.trim().isEmpty
        ? _defaultBaseUrl
        : _configuredBaseUrl.trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !{'http', 'https'}.contains(uri.scheme) ||
        (kReleaseMode && uri.scheme != 'https')) {
      throw StateError(
        'KHARCHA_API_URL must be a valid HTTPS URL in release builds.',
      );
    }
    return value.replaceFirst(RegExp(r'/+$'), '');
  }
}
