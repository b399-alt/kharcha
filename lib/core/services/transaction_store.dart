import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../network/api_client.dart';
import '../../shared/models/transaction.dart';
import '../../shared/utils/format.dart';
import '../../shared/utils/transaction_stats.dart';
import 'auth_service.dart';
import 'auth_token_store.dart';
import 'notification_service.dart';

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
  bool isLoading = false;
  String? loadError;
  int _loadGeneration = 0;

  /// Fetches the current user's transactions from the server. Called right
  /// after login/signup/session-restore succeeds, and again after Log Out
  /// clears things back to empty.
  Future<void> loadForCurrentUser() async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      clear();
      return;
    }

    final generation = _loadGeneration;
    isLoading = !isLoaded;
    loadError = null;
    notifyListeners();
    try {
      const pageSize = 100;
      String? cursor;
      final allTransactions = <Transaction>[];
      while (true) {
        if (generation != _loadGeneration) return;
        final query = <String, String>{'limit': '$pageSize'};
        if (cursor != null) query['after'] = cursor;
        final uri = Uri.parse(
          '${ApiConfig.baseUrl}/api/transactions',
        ).replace(queryParameters: query);
        final response = await ApiClient.instance.get(uri);
        if (generation != _loadGeneration) return;
        if (response.statusCode != 200) {
          if (response.statusCode == 401) clear();
          if (generation == _loadGeneration) {
            loadError = 'Could not refresh expenses. Try again.';
          }
          break;
        }

        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final list = body['transactions'] as List<dynamic>;
        allTransactions.addAll(
          list.map((e) => Transaction.fromJson(e as Map<String, dynamic>)),
        );
        final pagination = body['pagination'] as Map<String, dynamic>?;
        if (pagination?['hasMore'] != true || list.isEmpty) {
          transactions = allTransactions;
          isLoaded = true;
          break;
        }
        final nextCursor = pagination?['nextCursor'] as String?;
        if (nextCursor == null || nextCursor.isEmpty || nextCursor == cursor) {
          throw const FormatException(
            'The server returned an invalid page cursor.',
          );
        }
        cursor = nextCursor;
      }
    } catch (error) {
      if (generation == _loadGeneration) {
        loadError = 'Could not refresh expenses. Try again.';
        debugPrint('Failed to load transactions: $error');
      }
    } finally {
      if (generation == _loadGeneration) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Clears the in-memory list without touching the server - used on
  /// Log Out so the next account that logs in on this device starts from
  /// nothing until its own [loadForCurrentUser] call completes.
  void clear() {
    _loadGeneration++;
    transactions = [];
    isLoaded = false;
    isLoading = false;
    loadError = null;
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
    await _requireToken();
    final before = List<Transaction>.of(transactions);
    final optimistic = transaction.copyWithPending(true);
    transactions = [
      optimistic,
      ...transactions.where((item) => item.id != transaction.id),
    ];
    notifyListeners();
    try {
      final response = await _send(
        () => ApiClient.instance
            .post(
              Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
              headers: {
                'Content-Type': 'application/json',
                'Idempotency-Key': transaction.id,
              },
              body: jsonEncode(transaction.toJson()),
            )
            .timeout(const Duration(seconds: 60)),
      );

      final decoded = _decodeOrThrow(response);
      final created = Transaction.fromJson(
        decoded['transaction'] as Map<String, dynamic>,
      );
      transactions = [
        created,
        ...transactions.where(
          (item) => item.id != transaction.id && item.id != created.id,
        ),
      ];
      notifyListeners();
      await _maybeNotifyBudgetThreshold(before: before, after: transactions);
    } catch (_) {
      transactions = transactions
          .where((item) => item.id != transaction.id)
          .toList();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> update(Transaction transaction) async {
    await _requireToken();
    final before = List<Transaction>.of(transactions);
    final optimistic = transaction.copyWithPending(true);
    transactions = [
      for (final item in transactions)
        if (item.id == transaction.id) optimistic else item,
    ];
    notifyListeners();
    try {
      final response = await _send(
        () => ApiClient.instance
            .put(
              Uri.parse(
                '${ApiConfig.baseUrl}/api/transactions/${transaction.id}',
              ),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode(transaction.toJson()),
            )
            .timeout(const Duration(seconds: 60)),
      );

      final decoded = _decodeOrThrow(response);
      final updated = Transaction.fromJson(
        decoded['transaction'] as Map<String, dynamic>,
      );
      transactions = [
        for (final item in transactions)
          if (item.id == updated.id) updated else item,
      ];
      notifyListeners();
      await _maybeNotifyBudgetThreshold(before: before, after: transactions);
    } catch (_) {
      transactions = [
        for (final item in transactions)
          if (item.id == optimistic.id &&
              identical(item, optimistic) &&
              before.any((previous) => previous.id == item.id))
            before.firstWhere((previous) => previous.id == item.id)
          else
            item,
      ];
      notifyListeners();
      rethrow;
    }
  }

  Future<void> delete(String id) async {
    await _requireToken();
    final index = transactions.indexWhere((item) => item.id == id);
    final removed = index == -1 ? null : transactions[index];
    transactions = transactions.where((item) => item.id != id).toList();
    notifyListeners();
    try {
      final response = await _send(
        () => ApiClient.instance
            .delete(Uri.parse('${ApiConfig.baseUrl}/api/transactions/$id'))
            .timeout(const Duration(seconds: 60)),
      );
      _decodeOrThrow(response);
    } catch (_) {
      if (removed != null && !transactions.any((item) => item.id == id)) {
        final restored = List<Transaction>.of(transactions);
        restored.insert(index.clamp(0, restored.length), removed);
        transactions = restored;
      }
      notifyListeners();
      rethrow;
    }
  }

  /// Backs Profile's "Delete all data".
  Future<void> deleteAll() async {
    await _requireToken();
    final before = List<Transaction>.of(transactions);
    transactions = [];
    notifyListeners();
    try {
      final response = await _send(
        () => ApiClient.instance
            .delete(Uri.parse('${ApiConfig.baseUrl}/api/transactions'))
            .timeout(const Duration(seconds: 60)),
      );
      _decodeOrThrow(response);
    } catch (_) {
      final present = transactions.map((item) => item.id).toSet();
      transactions = [
        ...transactions,
        ...before.where((item) => !present.contains(item.id)),
      ];
      notifyListeners();
      rethrow;
    }
  }

  /// Fires a local notification the moment this month's spend crosses the
  /// user's alert threshold (or 100%, "exceeded") - compares [before] and
  /// [after] rather than just checking [after] in isolation, so it fires
  /// once at the crossing instead of on every add/update while already
  /// over. Best-effort: a notification failure must never surface as if
  /// the save itself failed, so this never throws.
  Future<void> _maybeNotifyBudgetThreshold({
    required List<Transaction> before,
    required List<Transaction> after,
  }) async {
    try {
      final user = AuthController.instance.currentUser;
      if (user == null || user.monthlyBudget <= 0) return;

      final now = DateTime.now();
      final spentBefore = sumAmounts(transactionsInMonth(before, now));
      final spentAfter = sumAmounts(transactionsInMonth(after, now));
      final percentBefore = spentBefore / user.monthlyBudget * 100;
      final percentAfter = spentAfter / user.monthlyBudget * 100;
      final threshold = user.alertThresholdPercent.toDouble();

      if (user.alertWhenExceeded &&
          percentBefore < 100 &&
          percentAfter >= 100) {
        await NotificationService.instance.showBudgetAlert(
          title: 'Budget exceeded',
          body:
              "You've spent ${formatRs(spentAfter)} this month - over your "
              '${formatRs(user.monthlyBudget)} budget.',
        );
      } else if (percentBefore < threshold && percentAfter >= threshold) {
        await NotificationService.instance.showBudgetAlert(
          title: 'Approaching your budget',
          body:
              "You've used ${percentAfter.toStringAsFixed(0)}% of your "
              'monthly budget (${formatRs(spentAfter)} of ${formatRs(user.monthlyBudget)}).',
        );
      }
    } catch (_) {
      // Best-effort only - the transaction itself already saved fine.
    }
  }

  Future<void> _requireToken() async {
    final token = await AuthTokenStore.read();
    if (token == null) {
      throw const TransactionException('You need to be logged in to do that.');
    }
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
      throw TransactionException(
        decoded['error'] as String? ?? 'Something went wrong.',
      );
    }
    return decoded;
  }
}
