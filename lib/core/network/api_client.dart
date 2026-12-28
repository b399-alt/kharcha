import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../services/auth_token_store.dart';

/// Shared HTTP client for authenticated API calls. It rotates an expired
/// access token once and retries the original request once.
class ApiClient {
  ApiClient._();

  static final instance = ApiClient._();

  static const _refreshRaceWait = Duration(milliseconds: 700);

  Future<String?>? _refreshInProgress;

  /// Called once the server has definitively ended the session.
  void Function()? onSessionExpired;

  Future<http.Response> get(
    Uri uri, {
    Map<String, String> headers = const {},
    bool authenticated = true,
    Duration timeout = const Duration(seconds: 60),
  }) {
    return request(
      'GET',
      uri,
      headers: headers,
      authenticated: authenticated,
      timeout: timeout,
    );
  }

  Future<http.Response> post(
    Uri uri, {
    Map<String, String> headers = const {},
    Object? body,
    bool authenticated = true,
    Duration timeout = const Duration(seconds: 60),
  }) {
    return request(
      'POST',
      uri,
      headers: headers,
      body: body,
      authenticated: authenticated,
      timeout: timeout,
    );
  }

  Future<http.Response> put(
    Uri uri, {
    Map<String, String> headers = const {},
    Object? body,
    bool authenticated = true,
    Duration timeout = const Duration(seconds: 60),
  }) {
    return request(
      'PUT',
      uri,
      headers: headers,
      body: body,
      authenticated: authenticated,
      timeout: timeout,
    );
  }

  Future<http.Response> delete(
    Uri uri, {
    Map<String, String> headers = const {},
    Object? body,
    bool authenticated = true,
    Duration timeout = const Duration(seconds: 60),
  }) {
    return request(
      'DELETE',
      uri,
      headers: headers,
      body: body,
      authenticated: authenticated,
      timeout: timeout,
    );
  }

  Future<http.Response> request(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    Object? body,
    bool authenticated = true,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final session = authenticated ? await AuthTokenStore.readSession() : null;
    final response = await _send(
      method,
      uri,
      headers: headers,
      body: body,
      token: session?.accessToken,
      timeout: timeout,
    );
    if (!authenticated || response.statusCode != 401) return response;

    final refreshedAccessToken = await _refreshSession();
    if (refreshedAccessToken == null ||
        // Someone else signed in while this request was running: never
        // resend one account's request with another account's token.
        _subject(refreshedAccessToken) != _subject(session?.accessToken)) {
      return response;
    }
    return _send(
      method,
      uri,
      headers: headers,
      body: body,
      token: refreshedAccessToken,
      timeout: timeout,
    );
  }

  static String? _subject(String? token) {
    try {
      final payload = base64Url.normalize(token!.split('.')[1]);
      final claims = jsonDecode(utf8.decode(base64Url.decode(payload)));
      return (claims as Map<String, dynamic>)['sub'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    required Map<String, String> headers,
    required Object? body,
    required String? token,
    required Duration timeout,
  }) {
    final requestHeaders = <String, String>{...headers};
    if (token != null) requestHeaders['Authorization'] = 'Bearer $token';
    switch (method) {
      case 'GET':
        return http.get(uri, headers: requestHeaders).timeout(timeout);
      case 'POST':
        return http
            .post(uri, headers: requestHeaders, body: body)
            .timeout(timeout);
      case 'PUT':
        return http
            .put(uri, headers: requestHeaders, body: body)
            .timeout(timeout);
      case 'DELETE':
        return http
            .delete(uri, headers: requestHeaders, body: body)
            .timeout(timeout);
      default:
        throw ArgumentError.value(method, 'method', 'Unsupported HTTP method');
    }
  }

  Future<String?> _refreshSession() {
    final pending = _refreshInProgress;
    if (pending != null) return pending;

    final refresh = _performRefresh();
    _refreshInProgress = refresh;
    return refresh.whenComplete(() {
      if (identical(_refreshInProgress, refresh)) _refreshInProgress = null;
    });
  }

  Future<String?> _performRefresh() async {
    try {
      final session = await AuthTokenStore.readSession();
      final refreshToken = session?.refreshToken;
      if (refreshToken == null) return null;

      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/refresh'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 401) {
        // The notification isolate may have refreshed at the same moment;
        // give it time to store the new session before giving up on ours.
        for (var attempt = 0; attempt < 3; attempt++) {
          final latest = await AuthTokenStore.readSession();
          if (latest == null) return null;
          if (latest.refreshToken != refreshToken) return latest.accessToken;
          if (attempt < 2) await Future<void>.delayed(_refreshRaceWait);
        }
        await AuthTokenStore.delete();
        onSessionExpired?.call();
        return null;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final accessToken = (data['accessToken'] ?? data['token']) as String?;
      final nextRefreshToken = data['refreshToken'] as String?;
      if (accessToken == null || nextRefreshToken == null) return null;

      await AuthTokenStore.writeSession(
        accessToken: accessToken,
        refreshToken: nextRefreshToken,
      );
      return accessToken;
    } catch (_) {
      // Keep the existing session on transient network/storage failures so
      // the user can retry when connectivity returns.
      return null;
    }
  }
}
