import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../network/api_client.dart';
import 'auth_token_store.dart';

/// Stands in for an account id while someone uses the app without one. Server
/// ids are 24 hexadecimal characters, so it can never match a real account.
const guestUserId = 'guest';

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

  /// Using the app without an account: everything stays on this phone.
  bool get isGuest => id == guestUserId;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      monthlyBudget: (json['monthlyBudget'] as num?)?.toDouble() ?? 0,
      alertThresholdPercent:
          (json['alertThresholdPercent'] as num?)?.toInt() ?? 80,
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

enum _SessionCheck { valid, ended, unreachable }

/// Talks to the Kharcha auth backend (server/) and holds the signed-in
/// session. A `ChangeNotifier` singleton, same pattern as CurrencyController
/// - no provider/riverpod anywhere in this project.
class AuthController extends ChangeNotifier {
  AuthController._();

  static final instance = AuthController._();

  AuthUser? currentUser;

  /// Changes whenever someone signs in or out, so a slow reply about an
  /// earlier session can't alter the current one.
  int _sessionEpoch = 0;

  void _setUser(Map<String, dynamic> json) {
    currentUser = AuthUser.fromJson(json);
    // The photo is large and only decorative, so it isn't kept for offline.
    unawaited(
      AuthTokenStore.writeUser({
        ...json,
        'photoBase64': null,
      }).catchError((Object _) {}),
    );
    notifyListeners();
  }

  static const _guestProfileKey = 'kharcha_guest_profile';

  bool get isGuest => currentUser?.isGuest ?? false;

  /// Starts, or returns to, using the app without an account.
  Future<void> startAsGuest() async {
    _sessionEpoch++;
    final profile =
        await _readGuestJson() ??
        {
          'id': guestUserId,
          'name': 'Guest',
          'email': '',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        };
    await _saveGuestProfile(profile);
    try {
      await AuthTokenStore.delete().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Secure storage unavailable: the app works, but asks again next time.
    }
    _setUser(profile);
  }

  /// Whether the app was last used without an account.
  Future<bool> wasGuest() async {
    try {
      final id = await AuthTokenStore.readUserId().timeout(
        const Duration(seconds: 2),
      );
      return id == guestUserId;
    } catch (_) {
      return false;
    }
  }

  Future<AuthUser?> readGuestProfile() async {
    final json = await _readGuestJson();
    return json == null ? null : AuthUser.fromJson(json);
  }

  Future<void> forgetGuestProfile() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestProfileKey);
  }

  Future<Map<String, dynamic>?> _readGuestJson() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_guestProfileKey);
    if (stored == null) return null;
    try {
      final json = jsonDecode(stored) as Map<String, dynamic>;
      AuthUser.fromJson(json);
      return json;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveGuestProfile(Map<String, dynamic> profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_guestProfileKey, jsonEncode(profile));
  }

  /// Restores the stored session, if any. Someone who has signed in on this
  /// phone before gets straight in when the server is unreachable or still
  /// waking up; the session is then checked in the background. Returns false
  /// only if there is no session or the server has ended it.
  Future<bool> tryRestoreSession({
    Duration serverWait = const Duration(seconds: 4),
  }) async {
    final epoch = ++_sessionEpoch;
    AuthUser? cached;
    try {
      // The platform channel behind secure storage has no host-side
      // implementation in a plain widget-test environment and can hang
      // rather than fail fast, so this needs its own timeout - not just
      // the network call below.
      final session = await AuthTokenStore.readSession().timeout(
        const Duration(seconds: 2),
      );
      if (session == null) return false;
      final stored = await AuthTokenStore.readUser().timeout(
        const Duration(seconds: 2),
      );
      if (stored != null) cached = AuthUser.fromJson(stored);
    } catch (_) {
      // Secure storage unavailable or unreadable: ask the user to sign in.
      return false;
    }

    final check = _checkSession(epoch);
    if (cached == null) return await check == _SessionCheck.valid;

    final result = await check.timeout(
      serverWait,
      onTimeout: () => _SessionCheck.unreachable,
    );
    if (result == _SessionCheck.ended) return false;
    if (result == _SessionCheck.unreachable && epoch == _sessionEpoch) {
      currentUser ??= cached;
      notifyListeners();
    }
    return true;
  }

  Future<_SessionCheck> _checkSession(int epoch) async {
    try {
      final response = await ApiClient.instance
          .get(Uri.parse('${ApiConfig.baseUrl}/api/auth/me'))
          .timeout(const Duration(seconds: 60));
      if (epoch != _sessionEpoch) return _SessionCheck.unreachable;

      if (response.statusCode == 401) {
        // ApiClient removes the session if the server refused to renew it.
        // If it is still there, renewing merely failed to get through.
        final session = await AuthTokenStore.readSession();
        if (session?.refreshToken != null) return _SessionCheck.unreachable;
        await AuthTokenStore.delete();
        ApiClient.instance.onSessionExpired?.call();
        return _SessionCheck.ended;
      }
      if (response.statusCode != 200) return _SessionCheck.unreachable;

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      _setUser(body['user'] as Map<String, dynamic>);
      return _SessionCheck.valid;
    } catch (_) {
      return _SessionCheck.unreachable;
    }
  }

  /// The server ended the session: forget who is signed in, but keep the
  /// account's unsent expenses for when they sign back in.
  void markSessionExpired() {
    _sessionEpoch++;
    currentUser = null;
    notifyListeners();
  }

  /// Signup intentionally returns a non-enumerating response without
  /// creating a session; the user signs in afterward.
  Future<void> signUp({
    required String name,
    required String email,
    required String password,
    double monthlyBudget = 0,
    String? photoBase64,
  }) async {
    final http.Response response;
    try {
      response = await ApiClient.instance
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/signup'),
            headers: const {'Content-Type': 'application/json'},
            authenticated: false,
            body: jsonEncode({
              'name': name,
              'email': email,
              'password': password,
              'monthlyBudget': monthlyBudget,
              'photoBase64': photoBase64,
            }),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode >= 400) {
      throw AuthException(
        decoded['error'] as String? ?? 'Something went wrong.',
      );
    }
  }

  Future<void> requestPasswordReset({required String email}) async {
    final http.Response response;
    try {
      response = await ApiClient.instance
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/forgot-password'),
            headers: const {'Content-Type': 'application/json'},
            authenticated: false,
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode >= 400) {
      throw AuthException(
        decoded['error'] as String? ?? 'Could not request a password reset.',
      );
    }
  }

  Future<void> resendEmailVerification({required String email}) async {
    final http.Response response;
    try {
      response = await ApiClient.instance
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/resend-verification'),
            headers: const {'Content-Type': 'application/json'},
            authenticated: false,
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode >= 400) {
      throw AuthException(
        decoded['error'] as String? ?? 'Could not resend verification email.',
      );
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
    return _authorizedRequest('/api/auth/alert-threshold', {
      'alertThresholdPercent': alertThresholdPercent,
    });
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
    if (await AuthTokenStore.read() == null) {
      throw const AuthException(
        'You need to be logged in to change your password.',
      );
    }

    http.Response response;
    try {
      response = await ApiClient.instance
          .put(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/password'),
            headers: const {'Content-Type': 'application/json'},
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

    final decoded = _decodeResponse(response);

    if (response.statusCode >= 400) {
      throw AuthException(
        decoded['error'] as String? ?? 'Something went wrong.',
      );
    }
    _sessionEpoch++;
    await _storeSession(decoded);
    _setUser(decoded['user'] as Map<String, dynamic>);
  }

  Future<void> deleteAccount({required String currentPassword}) async {
    if (await AuthTokenStore.read() == null) {
      throw const AuthException(
        'You need to be logged in to delete your account.',
      );
    }

    final http.Response response;
    try {
      response = await ApiClient.instance
          .delete(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/account'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'currentPassword': currentPassword}),
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Your account was not confirmed deleted.',
      );
    }

    final decoded = _decodeResponse(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(
        decoded['error'] as String? ?? 'Could not delete the account.',
      );
    }
    await _clearLocalSession();
  }

  /// Shared PUT-with-Bearer-token helper for the handful of "update one
  /// field on the signed-in user, get the updated user back" endpoints.
  Future<void> _authorizedRequest(
    String path,
    Map<String, dynamic> body,
  ) async {
    if (isGuest) {
      // Without an account these settings live on this phone.
      final profile = {...?await _readGuestJson(), ...body};
      await _saveGuestProfile(profile);
      _setUser(profile);
      return;
    }
    if (await AuthTokenStore.read() == null) {
      throw const AuthException('You need to be logged in to do that.');
    }

    http.Response response;
    try {
      response = await ApiClient.instance
          .put(
            Uri.parse('${ApiConfig.baseUrl}$path'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    final decoded = _decodeResponse(response);

    if (response.statusCode >= 400) {
      throw AuthException(
        decoded['error'] as String? ?? 'Something went wrong.',
      );
    }

    _setUser(decoded['user'] as Map<String, dynamic>);
  }

  Future<void> _authRequest(String path, Map<String, dynamic> body) async {
    final http.Response response;
    try {
      response = await ApiClient.instance
          .post(
            Uri.parse('${ApiConfig.baseUrl}$path'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
            authenticated: false,
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      throw const AuthException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }

    final decoded = _decodeResponse(response);

    if (response.statusCode >= 400) {
      throw AuthException(
        decoded['error'] as String? ?? 'Something went wrong.',
      );
    }

    _sessionEpoch++;
    await _storeSession(decoded);
    _setUser(decoded['user'] as Map<String, dynamic>);
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    try {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const AuthException('Unexpected response from the server.');
    }
  }

  Future<void> _storeSession(Map<String, dynamic> decoded) async {
    final accessToken = (decoded['accessToken'] ?? decoded['token']) as String?;
    if (accessToken == null) {
      throw const AuthException('The server did not return a valid session.');
    }
    final refreshToken = decoded['refreshToken'] as String?;
    try {
      await AuthTokenStore.writeSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } catch (_) {
      throw const AuthException(
        'Sign-in succeeded, but this device could not securely save the session.',
      );
    }
  }

  Future<void> logOutAllDevices() async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      await _clearLocalSession();
      return;
    }
    try {
      final response = await ApiClient.instance.post(
        Uri.parse('${ApiConfig.baseUrl}/api/auth/logout-all'),
        authenticated: true,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const AuthException('Could not revoke all sessions. Try again.');
      }
    } finally {
      await _clearLocalSession();
    }
  }

  Future<void> logOut() async {
    try {
      final session = await AuthTokenStore.readSession();
      if (session?.refreshToken != null) {
        await ApiClient.instance
            .post(
              Uri.parse('${ApiConfig.baseUrl}/api/auth/logout'),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({'refreshToken': session!.refreshToken}),
              authenticated: false,
            )
            .timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Best-effort - still clear the in-memory session below.
    } finally {
      await _clearLocalSession();
    }
  }

  Future<void> _clearLocalSession() async {
    _sessionEpoch++;
    try {
      await AuthTokenStore.delete();
      await AuthTokenStore.deleteUser();
    } catch (_) {
      // Clear in-memory state even if the platform keystore is unavailable.
    }
    currentUser = null;
    notifyListeners();
  }
}
