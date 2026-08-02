import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class AuthUser {
  final String id;
  final String name;
  final String email;
  final double monthlyBudget;
  final DateTime createdAt;

  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.monthlyBudget,
    required this.createdAt,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      monthlyBudget: (json['monthlyBudget'] as num?)?.toDouble() ?? 0,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
}

/// Talks to the Kharcha auth backend (server/) and holds the signed-in
/// session. A `ChangeNotifier` singleton, same pattern as CurrencyController
/// - no provider/riverpod anywhere in this project.
class AuthController extends ChangeNotifier {
  AuthController._();

  static final instance = AuthController._();

  static const _baseUrl = 'https://kharcha-3dlf.onrender.com';
  static const _tokenKey = 'kharcha_auth_token';
  final _storage = const FlutterSecureStorage();

  AuthUser? currentUser;

  /// Reads a stored token (if any) and validates it against the server.
  /// The free-tier server can take up to ~50s to wake from an idle sleep,
  /// so this uses a generous timeout rather than failing fast. Returns
  /// true if a valid session was restored.
  Future<bool> tryRestoreSession() async {
    try {
      // The platform channel behind secure storage has no host-side
      // implementation in a plain widget-test environment and can hang
      // rather than fail fast, so this needs its own timeout - not just
      // the network call below.
      final token = await _storage
          .read(key: _tokenKey)
          .timeout(const Duration(seconds: 2));
      if (token == null) return false;

      final response = await http.get(
        Uri.parse('$_baseUrl/api/auth/me'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode != 200) {
        await _storage.delete(key: _tokenKey);
        return false;
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      currentUser = AuthUser.fromJson(body['user'] as Map<String, dynamic>);
      notifyListeners();
      return true;
    } catch (_) {
      // Offline, server unreachable, or secure storage unavailable (e.g. no
      // platform channel in a widget-test host) - fall back to asking the
      // user to log in again rather than crashing or hanging indefinitely.
      return false;
    }
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
    double monthlyBudget = 0,
  }) {
    return _authRequest('/api/auth/signup', {
      'name': name,
      'email': email,
      'password': password,
      'monthlyBudget': monthlyBudget,
    });
  }

  Future<void> logIn({required String email, required String password}) {
    return _authRequest('/api/auth/login', {
      'email': email,
      'password': password,
    });
  }

  /// Updates the signed-in user's monthly budget on the server and reflects
  /// it in [currentUser] immediately. Throws [AuthException] on failure -
  /// callers (Budget Setup) should keep showing the previous value if this
  /// throws, rather than optimistically assuming it saved.
  Future<void> updateBudget(double monthlyBudget) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null) {
      throw const AuthException('You need to be logged in to update your budget.');
    }

    http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('$_baseUrl/api/auth/budget'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'monthlyBudget': monthlyBudget}),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    late final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const AuthException('Unexpected response from the server.');
    }

    if (response.statusCode >= 400) {
      throw AuthException(decoded['error'] as String? ?? 'Something went wrong.');
    }

    currentUser = AuthUser.fromJson(decoded['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> _authRequest(String path, Map<String, dynamic> body) async {
    http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    late final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const AuthException('Unexpected response from the server.');
    }

    if (response.statusCode >= 400) {
      throw AuthException(decoded['error'] as String? ?? 'Something went wrong.');
    }

    try {
      await _storage.write(key: _tokenKey, value: decoded['token'] as String);
    } catch (_) {
      // If the token can't be persisted (e.g. keystore failure), the user
      // still successfully authenticated for this session - just note that
      // they'll need to log in again next launch rather than failing here.
    }
    currentUser = AuthUser.fromJson(decoded['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> logOut() async {
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {
      // Best-effort - still clear the in-memory session below.
    }
    currentUser = null;
    notifyListeners();
  }
}
