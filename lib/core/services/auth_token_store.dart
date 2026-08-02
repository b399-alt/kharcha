import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Single source of truth for reading/writing the stored JWT, shared by
/// AuthController, TransactionStore, and the background quick-log
/// notification handler (which runs in a fresh isolate with no access to
/// AuthController's in-memory state, but secure storage works fine across
/// isolates since it's backed by the OS keystore, not app memory).
class AuthTokenStore {
  AuthTokenStore._();

  static const _tokenKey = 'kharcha_auth_token';
  static const _storage = FlutterSecureStorage();

  static Future<String?> read() => _storage.read(key: _tokenKey);

  static Future<void> write(String token) =>
      _storage.write(key: _tokenKey, value: token);

  static Future<void> delete() => _storage.delete(key: _tokenKey);
}
