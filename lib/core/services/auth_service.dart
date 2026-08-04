import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_token_store.dart';

class AuthUser {
  final String id;
  final String name;
  final String email;
  final double monthlyBudget;
  final int alertThresholdPercent;
  final bool alertWhenExceeded;
  final int minDwellMinutes;
  final String? photoBase64;
  final DateTime createdAt;

  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.monthlyBudget,
    this.alertThresholdPercent = 80,
    this.alertWhenExceeded = true,
    this.minDwellMinutes = 5,
    this.photoBase64,
    required this.createdAt,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      monthlyBudget: (json['monthlyBudget'] as num?)?.toDouble() ?? 0,
      alertThresholdPercent: (json['alertThresholdPercent'] as num?)?.toInt() ?? 80,
      alertWhenExceeded: json['alertWhenExceeded'] as bool? ?? true,
      minDwellMinutes: (json['minDwellMinutes'] as num?)?.toInt() ?? 5,
      photoBase64: json['photoBase64'] as String?,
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
      final token = await AuthTokenStore.read().timeout(const Duration(seconds: 2));
      if (token == null) return false;

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/auth/me'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode != 200) {
        await AuthTokenStore.delete();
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

  /// [photoBase64] is uploaded in a second call right after the account is
  /// created (the signup endpoint itself only takes name/email/password/
  /// budget) - if that second call fails, the account still exists and
  /// signup does not throw, since the photo is optional and skippable.
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
    double monthlyBudget = 0,
    String? photoBase64,
  }) async {
    await _authRequest('/api/auth/signup', {
      'name': name,
      'email': email,
      'password': password,
      'monthlyBudget': monthlyBudget,
    });

    if (photoBase64 != null) {
      try {
        await updatePhoto(photoBase64);
      } catch (_) {
        // Non-fatal - the account exists either way; the user can add a
        // photo later from Edit Profile.
      }
    }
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
  /// [alertWhenExceeded]/[minDwellMinutes] are optional so callers that
  /// only care about the budget number (e.g. onboarding) don't need to
  /// know about Budget Setup's other tracking preferences.
  Future<void> updateBudget(
    double monthlyBudget, {
    bool? alertWhenExceeded,
    int? minDwellMinutes,
  }) {
    return _authorizedRequest('/api/auth/budget', {
      'monthlyBudget': monthlyBudget,
      if (alertWhenExceeded != null) 'alertWhenExceeded': alertWhenExceeded,
      if (minDwellMinutes != null) 'minDwellMinutes': minDwellMinutes,
    });
  }

  /// Updates the % of monthlyBudget that triggers the "approaching your
  /// budget" alert (Dashboard banner + push notification).
  Future<void> updateAlertThreshold(int alertThresholdPercent) {
    return _authorizedRequest(
      '/api/auth/alert-threshold',
      {'alertThresholdPercent': alertThresholdPercent},
    );
  }

  /// Updates the signed-in user's display name.
  Future<void> updateProfile({required String name}) {
    return _authorizedRequest('/api/auth/profile', {'name': name});
  }

  /// Sets or clears the signed-in user's profile photo. Pass null to clear
  /// it. The caller is responsible for compressing the image first (see
  /// SignUpScreen/EditProfileScreen's image_picker usage) - this just
  /// forwards whatever data URI string it's given.
  Future<void> updatePhoto(String? photoBase64) {
    return _authorizedRequest('/api/auth/photo', {'photoBase64': photoBase64});
  }

  /// Changes the signed-in user's password. Throws [AuthException] with a
  /// server-provided message if [currentPassword] doesn't match.
  Future<void> updatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      throw const AuthException('You need to be logged in to change your password.');
    }

    http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/password'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'currentPassword': currentPassword,
              'newPassword': newPassword,
            }),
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
    // No user object comes back from this endpoint (password isn't part of
    // AuthUser) - nothing to update in currentUser.
  }

  /// Shared PUT-with-Bearer-token helper for the handful of "update one
  /// field on the signed-in user, get the updated user back" endpoints.
  Future<void> _authorizedRequest(String path, Map<String, dynamic> body) async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      throw const AuthException('You need to be logged in to do that.');
    }

    http.Response response;
    try {
      response = await http
          .put(
            Uri.parse('${ApiConfig.baseUrl}$path'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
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

    currentUser = AuthUser.fromJson(decoded['user'] as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> _authRequest(String path, Map<String, dynamic> body) async {
    http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}$path'),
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
      await AuthTokenStore.write(decoded['token'] as String);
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
      await AuthTokenStore.delete();
    } catch (_) {
      // Best-effort - still clear the in-memory session below.
    }
    currentUser = null;
    notifyListeners();
  }
}
