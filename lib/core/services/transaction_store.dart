import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../../shared/models/transaction.dart';
import 'auth_token_store.dart';

class TransactionException implements Exception {
  final String message;
  const TransactionException(this.message);
}

/// Holds the signed-in user's expenses, backed entirely by the server's
/// MongoDB Transaction collection - there is deliberately no local
/// persistence (Hive or otherwise) left in this app. That used to be a
/// real bug: a single shared local box meant every account on the same
/// device saw the same expenses. An in-memory, per-session list scoped by
/// whichever account is currently logged in has no such sharing problem by
/// construction. A `ChangeNotifier` singleton, same pattern as
/// AuthController/CurrencyController.
class TransactionStore extends ChangeNotifier {
  TransactionStore._();

  static final instance = TransactionStore._();

  List<Transaction> transactions = [];
  bool isLoaded = false;

  /// Fetches the current user's transactions from the server. Called right
  /// after login/signup/session-restore succeeds, and again after Log Out
  /// clears things back to empty.
  Future<void> loadForCurrentUser() async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      clear();
      return;
    }

    try {
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode != 200) {
        clear();
        return;
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final list = body['transactions'] as List<dynamic>;
      transactions = list
          .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
          .toList();
      isLoaded = true;
      notifyListeners();
    } catch (_) {
      // Offline/unreachable - leave whatever was already loaded (if
      // anything) rather than wiping the screen; the user can retry by
      // switching tabs, which re-triggers a load in most call sites.
    }
  }

  /// Clears the in-memory list without touching the server - used on
  /// Log Out so the next account that logs in on this device starts from
  /// nothing until its own [loadForCurrentUser] call completes.
  void clear() {
    transactions = [];
    isLoaded = false;
    notifyListeners();
  }

  /// Test-only: replaces the in-memory list directly and notifies
  /// listeners, bypassing the network entirely. Widget tests have no real
  /// signed-in session to authenticate [loadForCurrentUser] with, so this
  /// is how they seed/mutate fixture data.
  @visibleForTesting
  void debugSetTransactions(List<Transaction> transactions) {
    this.transactions = transactions;
    isLoaded = true;
    notifyListeners();
  }

  Future<void> add(Transaction transaction) async {
    final token = await _requireToken();
    final response = await _send(() => http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(transaction.toJson()),
        )
        .timeout(const Duration(seconds: 30)));

    final decoded = _decodeOrThrow(response);
    final created = Transaction.fromJson(decoded['transaction'] as Map<String, dynamic>);
    transactions = [created, ...transactions];
    notifyListeners();
  }

  Future<void> update(Transaction transaction) async {
    final token = await _requireToken();
    final response = await _send(() => http
        .put(
          Uri.parse('${ApiConfig.baseUrl}/api/transactions/${transaction.id}'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(transaction.toJson()),
        )
        .timeout(const Duration(seconds: 30)));

    final decoded = _decodeOrThrow(response);
    final updated = Transaction.fromJson(decoded['transaction'] as Map<String, dynamic>);
    transactions = [
      for (final t in transactions) if (t.id == updated.id) updated else t,
    ];
    notifyListeners();
  }

  Future<void> delete(String id) async {
    final token = await _requireToken();
    final response = await _send(() => http
        .delete(
          Uri.parse('${ApiConfig.baseUrl}/api/transactions/$id'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 30)));

    _decodeOrThrow(response);
    transactions = transactions.where((t) => t.id != id).toList();
    notifyListeners();
  }

  /// Backs Profile's "Delete all data".
  Future<void> deleteAll() async {
    final token = await _requireToken();
    final response = await _send(() => http
        .delete(
          Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 30)));

    _decodeOrThrow(response);
    transactions = [];
    notifyListeners();
  }

  Future<String> _requireToken() async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      throw const TransactionException('You need to be logged in to do that.');
    }
    return token;
  }

  /// Converts network-level failures (offline, timeout, DNS) into a clean
  /// [TransactionException] so callers only ever need to catch one type,
  /// same as AuthController's error handling.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request();
    } catch (_) {
      throw const TransactionException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }
  }

  Map<String, dynamic> _decodeOrThrow(http.Response response) {
    late final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const TransactionException('Unexpected response from the server.');
    }
    if (response.statusCode >= 400) {
      throw TransactionException(decoded['error'] as String? ?? 'Something went wrong.');
    }
    return decoded;
  }
}
