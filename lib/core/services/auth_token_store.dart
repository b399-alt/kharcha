import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores the access and rotating refresh token together in one encrypted
/// value. Android storage is backed by the platform keystore.
class AuthTokenStore {
  AuthTokenStore._();

  static const _sessionKey = 'kharcha_auth_session';
  static const _legacyTokenKey = 'kharcha_auth_token';
  static const _userKey = 'kharcha_cached_user';
  static const _storage = FlutterSecureStorage();

  static Future<StoredAuthSession?> readSession() async {
    final stored = await _storage.read(key: _sessionKey);
    if (stored != null) {
      final decoded = jsonDecode(stored);
      if (decoded is! Map<String, dynamic> ||
          decoded['accessToken'] is! String ||
          (decoded['refreshToken'] != null &&
              decoded['refreshToken'] is! String)) {
        throw const FormatException(
          'Stored authentication session is invalid.',
        );
      }
      return StoredAuthSession(
        accessToken: decoded['accessToken'] as String,
        refreshToken: decoded['refreshToken'] as String?,
      );
    }

    // Migration path for installations that only had a long-lived JWT.
    final legacyToken = await _storage.read(key: _legacyTokenKey);
    return legacyToken == null
        ? null
        : StoredAuthSession(accessToken: legacyToken);
  }

  static Future<String?> read() async => (await readSession())?.accessToken;

  static Future<void> writeSession({
    required String accessToken,
    required String? refreshToken,
  }) async {
    await _storage.write(
      key: _sessionKey,
      value: jsonEncode({
        'accessToken': accessToken,
        'refreshToken': refreshToken,
      }),
    );
    await _storage.delete(key: _legacyTokenKey);
  }

  /// Drops the tokens but remembers whose they were, so an amount logged
  /// after a session expires can still be kept for that account.
  static Future<void> delete() async {
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _legacyTokenKey);
  }

  /// The profile last confirmed by the server, used to open the app offline.
  static Future<Map<String, dynamic>?> readUser() async {
    final stored = await _storage.read(key: _userKey);
    if (stored == null) return null;
    final decoded = jsonDecode(stored);
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  static Future<String?> readUserId() async =>
      (await readUser())?['id'] as String?;

  static Future<void> writeUser(Map<String, dynamic> user) =>
      _storage.write(key: _userKey, value: jsonEncode(user));

  /// Used when the user signs out.
  static Future<void> deleteUser() => _storage.delete(key: _userKey);
}

class StoredAuthSession {
  final String accessToken;
  final String? refreshToken;

  const StoredAuthSession({required this.accessToken, this.refreshToken});
}
