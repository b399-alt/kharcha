import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/api_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart' show guestUserId;
import '../../../core/services/auth_token_store.dart';
import '../../../core/services/local_expense_store.dart';
import '../../../core/services/sync_policy.dart';
import '../../../core/services/transaction_store.dart';
import '../../../shared/models/mock_data.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/utils/date_format.dart';

const quickLogActionId = 'quick_log_amount';
const quickLogInputLabel = 'Amount in Rs.';

enum QuickLogStatus {
  saved,

  /// Stored on this phone; it uploads when the app next syncs.
  queued,
  invalidAmount,
  invalidPayload,
  missingSession,
  sessionUnavailable,
  rejected,
  networkError,
}

class QuickLogResult {
  const QuickLogResult(
    this.status, {
    this.amount,
    this.placeName,
    this.statusCode,
  });

  final QuickLogStatus status;
  final double? amount;
  final String? placeName;
  final int? statusCode;
}

typedef QuickLogTokenReader = Future<String?> Function();
typedef QuickLogRequest =
    Future<http.Response> Function(
      Uri uri,
      Map<String, String> headers,
      String body,
    );

double? parseQuickLogAmount(String amountText) {
  var normalized = amountText.trim();
  normalized = normalized.replaceFirst(
    RegExp(r'^Rs\.?\s*', caseSensitive: false),
    '',
  );
  if (!RegExp(
    r'^(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d{1,2})?$',
  ).hasMatch(normalized)) {
    return null;
  }

  final amount = double.tryParse(normalized.replaceAll(',', ''));
  if (amount == null ||
      !amount.isFinite ||
      amount <= 0 ||
      amount > 1000000000000) {
    return null;
  }
  return amount;
}

/// Handles the geofence-exit notification's inline "Log amount" reply when
/// the app process has been fully killed by Android, so it has to run in a
/// fresh background isolate rather than the app's normal one. Must be a
/// top-level function (not a method/closure) with this exact pragma, per
/// flutter_local_notifications' background-handling requirements - the
/// Dart compiler would otherwise tree-shake it away since nothing in the
/// normal app code calls it directly.
@pragma('vm:entry-point')
void notificationBackgroundResponseHandler(NotificationResponse response) {
  if (response.actionId != quickLogActionId) return;
  final input = response.input;
  final payload = response.payload;
  if (input == null || payload == null) return;
  unawaited(handleQuickLogResponse(payload, input));
}

/// Parses the geofence-exit notification's payload and posts a transaction
/// straight from the typed amount to the backend, without opening any app
/// UI. Safe to call from either the app's normal isolate (e.g. the app was
/// only backgrounded) or a fresh background isolate spawned just for this
/// response - the JWT lives in OS-keystore-backed secure storage, which
/// works the same either way, so there's nothing isolate-specific left to
/// initialize here.
Future<void> handleQuickLogResponse(String payload, String amountText) async {
  final result = await saveQuickLogTransaction(payload, amountText);
  await _showResult(result);
}

Future<QuickLogResult> saveQuickLogTransaction(
  String payload,
  String amountText, {
  QuickLogTokenReader? readToken,
  QuickLogTokenReader? readUserId,
  QuickLogRequest? sendRequest,
}) async {
  final amount = parseQuickLogAmount(amountText);
  if (amount == null) {
    return const QuickLogResult(QuickLogStatus.invalidAmount);
  }
  WidgetsFlutterBinding.ensureInitialized();

  late final Map<String, dynamic> data;
  final String placeName;
  final String area;
  final double? latitude;
  final double? longitude;
  final String? visitId;
  final DateTime? leftAt;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) {
      return const QuickLogResult(QuickLogStatus.invalidPayload);
    }
    data = decoded;
    final decodedPlaceName = data['placeName'];
    final decodedArea = data['area'];
    final lat = data['lat'];
    final lng = data['lng'];
    final decodedVisitId = data['visitId'];
    final decodedLeftAt = data['leftAt'];
    if (decodedPlaceName is! String ||
        decodedPlaceName.trim().isEmpty ||
        decodedArea is! String ||
        decodedArea.length > 160 ||
        (lat != null && lat is! num) ||
        (lng != null && lng is! num) ||
        (decodedVisitId != null &&
            (decodedVisitId is! String ||
                !RegExp(
                  r'^[A-Za-z0-9._:-]{1,80}$',
                ).hasMatch(decodedVisitId))) ||
        (decodedLeftAt != null &&
            (decodedLeftAt is! String ||
                !RegExp(r'^\d{4}-\d{2}-\d{2}T').hasMatch(decodedLeftAt) ||
                DateTime.tryParse(decodedLeftAt)?.isUtc != true)) ||
        (lat == null) != (lng == null)) {
      return const QuickLogResult(QuickLogStatus.invalidPayload);
    }
    placeName = decodedPlaceName;
    area = decodedArea;
    latitude = (lat as num?)?.toDouble();
    longitude = (lng as num?)?.toDouble();
    visitId = decodedVisitId as String?;
    leftAt = decodedLeftAt == null
        ? null
        : DateTime.tryParse(decodedLeftAt as String);
    if (latitude != null &&
        (latitude < -90 ||
            latitude > 90 ||
            longitude! < -180 ||
            longitude > 180)) {
      return const QuickLogResult(QuickLogStatus.invalidPayload);
    }
  } catch (_) {
    return const QuickLogResult(QuickLogStatus.invalidPayload);
  }

  final now = (leftAt ?? DateTime.now()).toLocal();
  String expenseType = 'personal';
  try {
    final prefs = await SharedPreferences.getInstance();
    const types = ['personal', 'work', 'business', 'family'];
    final index = prefs.getInt('kharcha_default_expense_type') ?? 0;
    expenseType = types[index.clamp(0, types.length - 1)];
  } catch (_) {
    // The secure session and network path remain usable even if local prefs
    // cannot be read; personal is the safe historical default.
  }

  final expense = Transaction(
    id: visitId == null ? const Uuid().v4() : 'visit-$visitId',
    placeName: placeName,
    area: area,
    category: knownCategory(data['category']),
    amount: amount,
    timeStamp: formatTime12h(now),
    expenseType: expenseType,
    paymentMethod: 'cash',
    date: now,
    latitude: latitude,
    longitude: longitude,
  );

  // Store the amount before anything that can fail or be killed by Android.
  final queue = await _QuickLogQueue.open(readUserId, expense);
  if (queue != null && queue.isGuest) {
    // Without an account, being stored here is all there is to do.
    return QuickLogResult(
      QuickLogStatus.saved,
      amount: amount,
      placeName: placeName,
    );
  }
  QuickLogResult failed(QuickLogStatus status, {int? statusCode}) =>
      QuickLogResult(
        queue != null ? QuickLogStatus.queued : status,
        amount: amount,
        placeName: placeName,
        statusCode: statusCode,
      );

  String? token;
  try {
    // Same defensive timeout AuthController uses around secure storage -
    // the platform channel behind it can hang rather than fail fast in
    // some environments (e.g. a widget-test host), so this must never wait
    // forever from a background isolate with no UI to recover from a hang.
    token = await (readToken ?? AuthTokenStore.read).call().timeout(
      const Duration(seconds: 5),
    );
  } catch (_) {
    return failed(QuickLogStatus.sessionUnavailable);
  }
  if (token == null) return failed(QuickLogStatus.missingSession);
  if (queue != null && !await SyncPolicy.canSync()) {
    return failed(QuickLogStatus.networkError);
  }

  final headers = <String, String>{'Content-Type': 'application/json'};
  if (visitId != null || queue != null) headers['Idempotency-Key'] = expense.id;

  try {
    final response = await (sendRequest ?? _sendTransaction)
        .call(
          Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
          headers,
          jsonEncode(expense.toJson()),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (isTemporaryFailure(response.statusCode)) {
        return failed(QuickLogStatus.rejected, statusCode: response.statusCode);
      }
      await queue?.refuse(response.statusCode);
      return QuickLogResult(
        QuickLogStatus.rejected,
        statusCode: response.statusCode,
      );
    }
    await queue?.finish();
    return QuickLogResult(
      QuickLogStatus.saved,
      amount: amount,
      placeName: placeName,
    );
  } catch (_) {
    return failed(QuickLogStatus.networkError);
  }
}

/// This amount's place in the app's upload queue.
class _QuickLogQueue {
  const _QuickLogQueue._(this._userId, this._change);

  final String _userId;
  final PendingChange _change;

  bool get isGuest => _userId == guestUserId;

  /// Returns null if the account or the phone's storage is unavailable, in
  /// which case the amount can only be sent directly.
  static Future<_QuickLogQueue?> open(
    QuickLogTokenReader? readUserId,
    Transaction expense,
  ) async {
    try {
      final userId = await (readUserId ?? AuthTokenStore.readUserId)
          .call()
          .timeout(const Duration(seconds: 5));
      if (userId == null) return null;
      final change = PendingChange(
        op: PendingOp.create,
        transaction: expense,
        queuedAt: DateTime.now(),
        // About to be sent, so retries must repeat exactly this version.
        sent: userId == guestUserId ? null : expense,
      );
      await LocalExpenseStore.instance
          .putPending(userId, change)
          .timeout(const Duration(seconds: 5));
      return _QuickLogQueue._(userId, change);
    } catch (_) {
      return null;
    }
  }

  Future<void> finish() async {
    try {
      await LocalExpenseStore.instance.removePending(_userId, _change.id);
    } catch (_) {
      // Sending it again later is harmless: the server recognises repeats.
    }
  }

  Future<void> refuse(int statusCode) async {
    try {
      await LocalExpenseStore.instance.putPending(
        _userId,
        PendingChange(
          op: _change.op,
          transaction: _change.transaction,
          queuedAt: _change.queuedAt,
          sent: _change.sent,
          error: statusCode == 409
              ? 'An amount was already logged for this visit.'
              : 'The server refused this amount (HTTP $statusCode).',
        ),
      );
    } catch (_) {
      // It stays queued and the app reports the refusal instead.
    }
  }
}

Future<http.Response> _sendTransaction(
  Uri uri,
  Map<String, String> headers,
  String body,
) async {
  return ApiClient.instance
      .post(uri, headers: headers, body: body)
      // The free-tier Render backend can take up to ~60s to wake from idle.
      .timeout(const Duration(seconds: 60));
}

Future<void> _showResult(QuickLogResult result) async {
  final title = switch (result.status) {
    QuickLogStatus.saved => 'Amount logged',
    QuickLogStatus.queued => 'Amount kept on this phone',
    _ => 'Amount not saved',
  };
  final body = switch (result.status) {
    QuickLogStatus.saved =>
      'Logged ${_formatRs(result.amount!)} at ${result.placeName}.',
    QuickLogStatus.queued =>
      '${_formatRs(result.amount!)} at ${result.placeName} will upload when '
          'Kharcha can connect.',
    QuickLogStatus.invalidAmount =>
      'Enter a positive amount, such as 250, in the reminder.',
    QuickLogStatus.invalidPayload =>
      'This reminder could not be read. Open Kharcha to add the expense.',
    QuickLogStatus.missingSession =>
      'Open Kharcha and sign in before logging an amount.',
    QuickLogStatus.sessionUnavailable =>
      'Kharcha could not access your sign-in. Open the app and try again.',
    QuickLogStatus.rejected when result.statusCode == 401 =>
      'Your session may have expired. Open Kharcha and sign in.',
    QuickLogStatus.rejected =>
      'The server rejected this amount (HTTP ${result.statusCode}). Open Kharcha to retry.',
    QuickLogStatus.networkError =>
      "Kharcha couldn't confirm the save. Check History before retrying.",
  };

  try {
    await _showResultNotification(
      title: title,
      body: body,
    ).timeout(const Duration(seconds: 5));
  } catch (_) {
    // Best-effort only.
  }
}

/// Uses a fresh plugin instance because this callback can run in a background
/// isolate where NotificationService's singleton is not initialized.
Future<void> _showResultNotification({
  required String title,
  required String body,
}) async {
  final plugin = FlutterLocalNotificationsPlugin();
  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  await plugin.initialize(
    settings: const InitializationSettings(android: androidSettings),
  );

  const androidDetails = AndroidNotificationDetails(
    'geofence_exit_channel',
    'Spending Prompts',
    channelDescription:
        'Notifications asking how much you spent after leaving a place',
    importance: Importance.defaultImportance,
  );

  await plugin.show(
    id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(android: androidDetails),
  );
}

/// A plain Rs-only formatter, independent of CurrencyController - a
/// background isolate has none of the app's in-memory state, so this
/// always shows the real stored NPR amount rather than a converted one.
String _formatRs(double amount) {
  final digits = amount.round().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return 'Rs. $buffer';
}
