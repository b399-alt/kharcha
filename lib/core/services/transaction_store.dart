import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../config/api_config.dart';
import '../network/api_client.dart';
import '../../shared/models/transaction.dart';
import '../../shared/utils/format.dart';
import '../../shared/utils/transaction_stats.dart';
import 'auth_service.dart';
import 'local_expense_store.dart';
import 'notification_service.dart';
import 'sync_policy.dart';

class TransactionException implements Exception {
  final String message;
  const TransactionException(this.message);
}

enum SaveStatus {
  /// The server has it.
  synced,

  /// It is stored on this phone and will upload automatically.
  queued,

  /// The server refused it. It stays on this phone, marked for attention.
  rejected,
}

class SaveOutcome {
  const SaveOutcome(this.status, [this.message]);

  final SaveStatus status;
  final String? message;
}

/// Whether a failed response could succeed later without any changes. 403 is
/// about the account, never the expense, so it can clear once that is fixed.
bool isTemporaryFailure(int statusCode) =>
    statusCode == 401 ||
    statusCode == 403 ||
    statusCode == 408 ||
    statusCode == 425 ||
    statusCode == 429 ||
    statusCode >= 500;

/// Holds the signed-in user's expenses. The server's MongoDB collection is
/// the source of truth; every change is written to [LocalExpenseStore] first
/// and then uploaded, so nothing the user enters depends on the network or on
/// the app staying alive. Local files are separated by account id. Without an
/// account the waiting changes simply are the expenses: nothing is sent. A
/// `ChangeNotifier` singleton, same pattern as
/// AuthController/CurrencyController.
class TransactionStore extends ChangeNotifier {
  TransactionStore._();

  static final instance = TransactionStore._();

  static const _requestTimeout = Duration(seconds: 60);

  static const accountProblemMessage =
      "There's a problem with your account, so the server isn't accepting "
      'changes. Your expenses are safe on this phone and will upload once '
      'the account is fixed.';

  /// How long a save waits for the server before reporting that it is stored
  /// on the phone. The upload carries on regardless.
  static const _saveWait = Duration(seconds: 8);
  static const _firstRetry = Duration(seconds: 15);
  static const _longestRetry = Duration(minutes: 10);

  final _local = LocalExpenseStore.instance;

  /// What the user should see: the server's list with waiting changes applied.
  List<Transaction> transactions = [];
  bool isLoaded = false;
  bool isLoading = false;
  String? loadError;
  int _loadGeneration = 0;

  List<Transaction> _confirmed = [];
  final Map<String, PendingChange> _pending = {};
  int _pendingRevision = 0;

  /// Counts server-side changes, so a list fetched while one was happening
  /// is recognised as out of date.
  int _serverRevision = 0;

  Future<bool>? _syncing;
  Timer? _retryTimer;
  Duration _retryDelay = _firstRetry;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  String? get _userId => AuthController.instance.currentUser?.id;

  /// The server is refusing this account, rather than any one expense.
  bool get hasAccountProblem => _hasAccountProblem;
  bool _hasAccountProblem = false;

  bool get _isGuest => _userId == guestUserId;

  int get pendingCount => _isGuest ? 0 : _pending.length;
  bool get isSyncing => _syncing != null;

  /// Uploads waiting changes whenever a connection appears.
  void startAutoSync() {
    _connectivity ??= Connectivity().onConnectivityChanged.listen(
      (_) {
        _retryDelay = _firstRetry;
        unawaited(syncPending());
      },
      onError: (Object error) =>
          debugPrint('Connectivity watcher failed: ${error.runtimeType}'),
    );
  }

  /// Shows what this phone already has for the current account. Returns
  /// false if there is no earlier download to show.
  Future<bool> restoreLocal() async {
    final userId = _userId;
    if (userId == null) return false;
    try {
      final cached = await _local.readCache(userId);
      await _readPending(userId);
      if (_userId != userId) return false;
      if (_isGuest) {
        isLoaded = true;
        _rebuild();
        return true;
      }
      if (cached != null && !isLoaded) {
        _confirmed = cached;
        isLoaded = true;
      }
      _rebuild();
      return cached != null;
    } catch (error) {
      debugPrint('Could not read stored expenses: ${error.runtimeType}');
      return false;
    }
  }

  /// Uploads waiting changes, then fetches the user's expenses. Automatic
  /// refreshes respect "Sync only on Wi-Fi" once there is something to show.
  Future<void> loadForCurrentUser() async {
    final userId = _userId;
    if (userId == null) {
      clear();
      return;
    }

    final generation = ++_loadGeneration;
    bool current() => generation == _loadGeneration && _userId == userId;

    loadError = null;
    isLoading = !isLoaded;
    notifyListeners();
    await restoreLocal();
    if (!current()) return;
    if (_isGuest) {
      isLoading = false;
      if (!isLoaded) loadError = "Couldn't read the expenses on this phone.";
      notifyListeners();
      return;
    }
    isLoading = !isLoaded;

    try {
      if (isLoaded && !await SyncPolicy.canSync()) return;
      await syncPending();
      if (!current()) return;

      List<Transaction>? loaded;
      // Fetch again if a change reached the server part-way through.
      for (var attempt = 0; attempt < 3; attempt++) {
        final revision = _serverRevision;
        loaded = await _fetchAll(current);
        if (!current() || loaded == null) return;
        if (revision == _serverRevision) break;
      }
      _confirmed = loaded!;
      isLoaded = true;
      await _saveCache(userId);
    } catch (error) {
      if (current()) {
        loadError = _hasAccountProblem
            ? "There's a problem with your account. Contact support."
            : 'Could not refresh expenses. Try again.';
        debugPrint('Failed to load transactions: ${error.runtimeType}');
      }
    } finally {
      if (current()) {
        isLoading = false;
        _rebuild();
      }
    }
  }

  Future<List<Transaction>?> _fetchAll(bool Function() current) async {
    String? cursor;
    final all = <Transaction>[];
    while (true) {
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/transactions').replace(
        queryParameters: {'limit': '100', if (cursor != null) 'after': cursor},
      );
      final response = await ApiClient.instance.get(uri);
      if (!current()) return null;
      _noteAccountStatus(response);
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}');
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final list = body['transactions'] as List<dynamic>;
      all.addAll(
        list.map((e) => Transaction.fromJson(e as Map<String, dynamic>)),
      );
      final pagination = body['pagination'] as Map<String, dynamic>?;
      if (pagination?['hasMore'] != true || list.isEmpty) return all;
      final next = pagination?['nextCursor'] as String?;
      if (next == null || next.isEmpty || next == cursor) {
        throw const FormatException('The server returned an invalid cursor.');
      }
      cursor = next;
    }
  }

  /// Clears the in-memory list without touching the server or this phone's
  /// stored changes - used on Log Out so the next account starts empty.
  void clear() {
    _loadGeneration++;
    _retryTimer?.cancel();
    _hasAccountProblem = false;
    _confirmed = [];
    _pending.clear();
    transactions = [];
    isLoaded = false;
    isLoading = false;
    loadError = null;
    notifyListeners();
  }

  /// Test-only: replaces the in-memory list directly and notifies
  /// listeners, bypassing storage and the network entirely.
  @visibleForTesting
  void debugSetTransactions(List<Transaction> transactions) {
    _loadGeneration++;
    _retryTimer?.cancel();
    _pending.clear();
    _confirmed = List.of(transactions);
    this.transactions = transactions;
    isLoaded = true;
    notifyListeners();
  }

  Future<SaveOutcome> add(Transaction transaction) async {
    final userId = _requireUser();
    await _readPending(userId);
    // The same visit can be answered twice (notification and app); the
    // later answer corrects the earlier one instead of replacing its file.
    if (_pending.containsKey(transaction.id)) return update(transaction);
    return _save(
      userId,
      PendingChange(
        op: PendingOp.create,
        transaction: transaction,
        queuedAt: DateTime.now(),
      ),
    );
  }

  Future<SaveOutcome> update(Transaction transaction) async {
    final userId = _requireUser();
    final waiting = _pending[transaction.id];
    if (_isGuest) {
      return _save(
        userId,
        PendingChange(
          op: PendingOp.create,
          transaction: transaction,
          queuedAt: waiting?.queuedAt ?? DateTime.now(),
        ),
      );
    }
    if (waiting != null && waiting.isNew) {
      if (waiting.error != null) {
        // The refused version used up its key, so start a new expense.
        final outcome = await _save(
          userId,
          PendingChange(
            op: PendingOp.create,
            transaction: transaction.copyWithId(const Uuid().v4()),
            queuedAt: waiting.queuedAt,
          ),
          replaces: waiting.id,
        );
        return outcome;
      }
      return _save(
        userId,
        PendingChange(
          op: PendingOp.create,
          transaction: transaction,
          queuedAt: waiting.queuedAt,
          sent: waiting.sent,
        ),
      );
    }
    return _save(
      userId,
      PendingChange(
        op: PendingOp.update,
        transaction: transaction,
        queuedAt: DateTime.now(),
      ),
    );
  }

  Future<SaveOutcome> delete(String id) async {
    final userId = _requireUser();
    final waiting = _pending[id];
    if (_isGuest) {
      try {
        await _forget(userId, id);
      } catch (_) {
        throw const TransactionException("Couldn't delete this. Try again.");
      }
      _rebuild();
      return const SaveOutcome(SaveStatus.synced);
    }
    if (waiting != null && waiting.isNew) {
      final neverSent = waiting.sent == null && _syncing == null;
      if (neverSent || waiting.error != null) {
        await _forget(userId, id);
        _rebuild();
        return const SaveOutcome(SaveStatus.synced);
      }
      return _save(
        userId,
        PendingChange(
          op: PendingOp.discard,
          transaction: waiting.transaction,
          queuedAt: waiting.queuedAt,
          sent: waiting.sent ?? waiting.transaction,
        ),
      );
    }
    final target = transactions.where((item) => item.id == id).firstOrNull;
    if (target == null) return const SaveOutcome(SaveStatus.synced);
    return _save(
      userId,
      PendingChange(
        op: PendingOp.delete,
        transaction: target,
        queuedAt: DateTime.now(),
      ),
    );
  }

  /// Backs Profile's "Delete all data": the server first, then this phone.
  Future<void> deleteAll() async {
    final userId = _requireUser();
    await _syncing;
    // Hold uploads back so none can land after the server is emptied.
    final finished = Completer<bool>();
    final hold = _syncing = finished.future;
    try {
      await _deleteEverything(userId);
    } finally {
      if (identical(_syncing, hold)) _syncing = null;
      finished.complete(true);
    }
  }

  Future<void> _deleteEverything(String userId) async {
    if (userId != guestUserId) await _deleteOnServer();
    await _local.clearAll(userId);
    if (_userId != userId) return;
    _pendingRevision++;
    _pending.clear();
    _confirmed = [];
    _rebuild();
  }

  Future<void> _deleteOnServer() async {
    final http.Response response;
    try {
      response = await ApiClient.instance.delete(
        Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
        timeout: _requestTimeout,
      );
    } catch (_) {
      throw const TransactionException(
        'Could not reach the server. Check your internet connection and try again.',
      );
    }
    if (response.statusCode >= 300) {
      throw TransactionException(_errorMessage(response));
    }
    _serverRevision++;
  }

  String _requireUser() {
    final userId = _userId;
    if (userId == null) {
      throw const TransactionException('You need to be logged in to do that.');
    }
    return userId;
  }

  /// Stores [change] on the phone, shows it, then gives the server a moment
  /// to confirm it.
  Future<SaveOutcome> _save(
    String userId,
    PendingChange change, {
    String? replaces,
  }) async {
    final before = List<Transaction>.of(transactions);
    try {
      await _local.putPending(userId, change);
      // An upload may have started since the caller looked. Remember what it
      // sent, so a retry still matches the server's idempotency record.
      final sent = _userId == userId ? _pending[change.id]?.sent : null;
      if (change.isNew && change.sent == null && sent != null) {
        change = PendingChange(
          op: change.op,
          transaction: change.transaction,
          queuedAt: change.queuedAt,
          sent: sent,
        );
        await _local.putPending(userId, change);
      }
      if (replaces != null) await _forget(userId, replaces);
    } catch (error) {
      debugPrint('Could not store a change: ${error.runtimeType}');
      throw const TransactionException(
        "This phone couldn't store the change. Check that it has free space.",
      );
    }
    if (_userId != userId) return const SaveOutcome(SaveStatus.queued);
    _setPending(change.id, change);
    _rebuild();
    if (change.op == PendingOp.create || change.op == PendingOp.update) {
      unawaited(
        _maybeNotifyBudgetThreshold(before: before, after: transactions),
      );
    }

    if (_isGuest) return const SaveOutcome(SaveStatus.synced);

    await syncPending().timeout(_saveWait, onTimeout: () => false);
    final remaining = _pending[change.id];
    if (remaining == null) {
      final refusal = _refusals.remove(change.id);
      return refusal == null
          ? const SaveOutcome(SaveStatus.synced)
          : SaveOutcome(SaveStatus.rejected, refusal);
    }
    return remaining.error == null
        ? SaveOutcome(
            SaveStatus.queued,
            _hasAccountProblem ? accountProblemMessage : null,
          )
        : SaveOutcome(SaveStatus.rejected, remaining.error);
  }

  /// Reasons for refused deletions, whose expense is simply shown again.
  final Map<String, String> _refusals = {};

  Future<void> _readPending(String userId) async {
    List<PendingChange> stored;
    int revision;
    do {
      revision = _pendingRevision;
      stored = await _local.readPending(userId);
      if (_userId != userId) return;
    } while (revision != _pendingRevision);

    // Keep the same objects for unchanged entries: an upload in progress
    // compares them to notice edits.
    final known = Map.of(_pending);
    _pending.clear();
    for (final change in stored) {
      final existing = known[change.id];
      _pending[change.id] =
          existing != null &&
              jsonEncode(existing.toJson()) == jsonEncode(change.toJson())
          ? existing
          : change;
    }
  }

  /// Every in-memory change goes through here, right after the matching
  /// file was written or removed.
  void _setPending(String id, PendingChange? change) {
    _pendingRevision++;
    if (change == null) {
      _pending.remove(id);
    } else {
      _pending[id] = change;
    }
  }

  Future<void> _forget(String userId, String id) async {
    await _local.removePending(userId, id);
    if (_userId == userId) _setPending(id, null);
  }

  Future<void> _saveCache(String userId) async {
    try {
      await _local.writeCache(userId, _confirmed);
    } catch (error) {
      debugPrint('Could not store the expense list: ${error.runtimeType}');
    }
  }

  void _rebuild() {
    if (_isGuest) {
      transactions = [
        for (final change in _pending.values)
          change.transaction.copyWithPending(false),
      ]..sort((a, b) => b.date.compareTo(a.date));
      notifyListeners();
      return;
    }
    transactions = [
      for (final change in _pending.values)
        if (change.op == PendingOp.create)
          change.transaction.copyWithPending(true, syncError: change.error),
      for (final item in _confirmed)
        if (_pending[item.id] case final change?) ...[
          if (change.op == PendingOp.update)
            change.transaction.copyWithPending(true, syncError: change.error),
        ] else
          item,
    ];
    notifyListeners();
  }

  /// Uploads every waiting change. Returns false if the server couldn't be
  /// used, in which case another attempt is scheduled.
  Future<bool> syncPending() => _syncing ??= _runSync();

  Future<bool> _runSync() async {
    // Let callers see _syncing before any work can finish.
    await null;
    final userId = _userId;
    var reachable = true;
    try {
      if (userId == null) return false;
      // Pick up amounts typed into a notification while the app was closed.
      await _readPending(userId);
      if (_isGuest) return true;
      if (_pending.values.every((change) => change.error != null)) return true;
      if (!await SyncPolicy.canSync()) return false;

      final tried = <PendingChange>{};
      while (_userId == userId) {
        final next = _pending.values
            .where((change) => change.error == null && !tried.contains(change))
            .firstOrNull;
        if (next == null) break;
        notifyListeners();
        try {
          final (attempted, uploaded) = await _upload(userId, next);
          tried.add(attempted);
          if (!uploaded) reachable = false;
        } on _Unreachable {
          return reachable = false;
        }
      }
      return reachable;
    } catch (error) {
      debugPrint('Expense sync failed: ${error.runtimeType}');
      return reachable = false;
    } finally {
      _syncing = null;
      if (_userId == userId && userId != null) {
        _rebuild();
        _scheduleRetry(reachable);
      }
    }
  }

  void _scheduleRetry(bool reachable) {
    _retryTimer?.cancel();
    if (_isGuest || _pending.values.every((change) => change.error != null)) {
      _retryDelay = _firstRetry;
      return;
    }
    _retryTimer = Timer(_retryDelay, () => unawaited(syncPending()));
    final doubled = _retryDelay * 2;
    _retryDelay = doubled > _longestRetry ? _longestRetry : doubled;
  }

  /// Sends one change. Returns the change as stored while sending, and
  /// whether the server gave a final answer (accepted or refused).
  Future<(PendingChange, bool)> _upload(
    String userId,
    PendingChange change,
  ) async {
    final base = '${ApiConfig.baseUrl}/api/transactions';
    const jsonHeaders = {'Content-Type': 'application/json'};

    if (!change.isNew) {
      final isDelete = change.op == PendingOp.delete;
      final response = await _send(
        () => isDelete
            ? ApiClient.instance.delete(Uri.parse('$base/${change.id}'))
            : ApiClient.instance.put(
                Uri.parse('$base/${change.id}'),
                headers: jsonHeaders,
                body: jsonEncode(change.transaction.toJson()),
              ),
      );
      if (isTemporaryFailure(response.statusCode)) return (change, false);
      final accepted =
          response.statusCode < 300 || (isDelete && response.statusCode == 404);
      if (accepted) _serverRevision++;
      // Changed again while this was being sent: leave that for the next turn.
      final superseded = !identical(_pending[change.id], change);
      if (accepted) {
        final saved = isDelete ? null : _transactionFrom(response);
        if (!superseded) await _forget(userId, change.id);
        if (_userId == userId) {
          _confirmed = [
            for (final item in _confirmed)
              if (item.id != change.id) item else ?saved,
          ];
          await _saveCache(userId);
        }
      } else if (!superseded) {
        final message = _errorMessage(response);
        if (isDelete) {
          await _forget(userId, change.id);
          _refusals[change.id] = message;
        } else {
          await _refuse(userId, change, message);
        }
      }
      return (change, true);
    }

    // Record what is about to be sent before sending it: if the reply is
    // lost, only an identical repeat is recognised by the server.
    final body = change.sent ?? change.transaction;
    final sending = change.sent != null
        ? change
        : PendingChange(
            op: change.op,
            transaction: change.transaction,
            queuedAt: change.queuedAt,
            sent: body,
          );
    if (!identical(sending, change)) {
      await _local.putPending(userId, sending);
      if (_userId != userId) throw const _Unreachable();
      if (!identical(_pending[change.id], change)) {
        // Edited or removed while being written: keep the user's version.
        final latest = _pending[change.id];
        if (latest == null) {
          await _local.removePending(userId, change.id);
        } else {
          await _local.putPending(userId, latest);
        }
        return (change, true);
      }
      _setPending(change.id, sending);
    }
    final response = await _send(
      () => ApiClient.instance.post(
        Uri.parse(base),
        headers: {...jsonHeaders, 'Idempotency-Key': change.id},
        body: jsonEncode(body.toJson()),
      ),
    );
    if (isTemporaryFailure(response.statusCode)) return (sending, false);
    if (response.statusCode >= 300) {
      final latest = _pending[change.id];
      if (latest == null || latest.op == PendingOp.discard) {
        await _forget(userId, change.id);
      } else {
        await _refuse(userId, latest, _errorMessage(response));
      }
      return (sending, true);
    }

    final created = _transactionFrom(response);
    _serverRevision++;
    final latest = _userId == userId ? _pending[change.id] : sending;
    final followUp = switch (latest) {
      PendingChange(op: PendingOp.discard) => PendingOp.delete,
      PendingChange(:final transaction)
          when jsonEncode(transaction.toJson()) != jsonEncode(body.toJson()) =>
        PendingOp.update,
      _ => null,
    };
    if (followUp != null) {
      final next = PendingChange(
        op: followUp,
        transaction: latest!.transaction.copyWithId(created.id),
        queuedAt: latest.queuedAt,
      );
      await _local.putPending(userId, next);
      if (_userId == userId) _setPending(next.id, next);
    }
    await _forget(userId, change.id);
    if (_userId == userId) {
      _confirmed = [
        created,
        ..._confirmed.where((item) => item.id != created.id),
      ];
      await _saveCache(userId);
      _rebuild();
    }
    return (sending, true);
  }

  Future<void> _refuse(
    String userId,
    PendingChange change,
    String message,
  ) async {
    final refused = PendingChange(
      op: change.op,
      transaction: change.transaction,
      queuedAt: change.queuedAt,
      sent: change.sent,
      error: message,
    );
    await _local.putPending(userId, refused);
    if (_userId == userId) _setPending(change.id, refused);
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

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    final userId = _userId;
    final http.Response response;
    try {
      response = await request().timeout(_requestTimeout);
    } catch (_) {
      throw const _Unreachable();
    }
    if (_userId == userId) _noteAccountStatus(response);
    // Every other change would get the same answer, so stop for now.
    if (response.statusCode == 403) throw const _Unreachable();
    return response;
  }

  void _noteAccountStatus(http.Response response) {
    if (response.statusCode < 300) {
      _hasAccountProblem = false;
    } else if (response.statusCode == 403) {
      // Only our API answers with a JSON error; a Wi-Fi login page doesn't.
      try {
        _hasAccountProblem =
            (jsonDecode(response.body) as Map<String, dynamic>)['error']
                is String;
      } catch (_) {
        // Not our server.
      }
    }
  }

  Transaction _transactionFrom(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return Transaction.fromJson(body['transaction'] as Map<String, dynamic>);
    } catch (_) {
      // Not our API answering (a captive portal, for example).
      throw const _Unreachable();
    }
  }

  String _errorMessage(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return body['error'] as String;
    } catch (_) {
      return 'The server refused this change (HTTP ${response.statusCode}).';
    }
  }
}

class _Unreachable implements Exception {
  const _Unreachable();
}
