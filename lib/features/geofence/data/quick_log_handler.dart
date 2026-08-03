import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import '../../../core/config/api_config.dart';
import '../../../core/services/auth_token_store.dart';
import '../../../shared/utils/date_format.dart';

const quickLogActionId = 'quick_log_amount';
const quickLogInputLabel = 'Amount in Rs.';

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
  saveQuickLogTransaction(payload, input);
}

/// Parses the geofence-exit notification's payload and posts a transaction
/// straight from the typed amount to the backend, without opening any app
/// UI. Safe to call from either the app's normal isolate (e.g. the app was
/// only backgrounded) or a fresh background isolate spawned just for this
/// response - the JWT lives in OS-keystore-backed secure storage, which
/// works the same either way, so there's nothing isolate-specific left to
/// initialize here.
Future<void> saveQuickLogTransaction(String payload, String amountText) async {
  final amount =
      double.tryParse(amountText.trim().replaceAll(RegExp(r'[^\d.]'), ''));
  if (amount == null || amount <= 0) return;

  WidgetsFlutterBinding.ensureInitialized();

  String? token;
  try {
    // Same defensive timeout AuthController uses around secure storage -
    // the platform channel behind it can hang rather than fail fast in
    // some environments (e.g. a widget-test host), so this must never wait
    // forever from a background isolate with no UI to recover from a hang.
    token = await AuthTokenStore.read().timeout(const Duration(seconds: 5));
  } catch (_) {
    return;
  }
  if (token == null) return;

  final data = jsonDecode(payload) as Map<String, dynamic>;
  final now = DateTime.now();

  final body = jsonEncode({
    'placeName': data['placeName'] as String,
    'area': data['area'] as String,
    'category': 'other',
    'amount': amount,
    'timeStamp': formatTime12h(now),
    'expenseType': 'personal',
    'paymentMethod': 'cash',
    'clientTag': null,
    'date': now.toIso8601String(),
    'latitude': (data['lat'] as num?)?.toDouble(),
    'longitude': (data['lng'] as num?)?.toDouble(),
  });

  http.Response response;
  try {
    response = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/api/transactions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: body,
        )
        // The free-tier Render backend can take up to ~60s to wake from
        // idle sleep - a shorter timeout here would abandon the request
        // right as the server is finally responding, same reasoning as
        // AuthController's network calls.
        .timeout(const Duration(seconds: 60));
  } catch (_) {
    // Offline/unreachable - nothing more to do from a background isolate
    // with no visible UI to retry from.
    return;
  }
  if (response.statusCode < 200 || response.statusCode >= 300) return;

  // The save above is what actually matters - it's already done by this
  // point. The confirmation notification is just feedback (there's no
  // visible UI otherwise), so a failure or hang here (e.g. no platform
  // channel available, notification permission revoked) must never make
  // the save itself look like it failed.
  try {
    await _showConfirmation(
      amount: amount,
      placeName: data['placeName'] as String,
    ).timeout(const Duration(seconds: 5));
  } catch (_) {
    // Best-effort only.
  }
}

/// There's no visible UI to confirm the save otherwise (this can run with
/// the app fully closed), so a second, plain notification is the only
/// feedback the user gets that it actually worked. Uses a fresh plugin
/// instance rather than NotificationService.instance since a background
/// isolate can't rely on that singleton having been set up.
Future<void> _showConfirmation({
  required double amount,
  required String placeName,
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
    title: 'Logged ${_formatRs(amount)} at $placeName',
    body: 'Tap to open Kharcha and see it in your history.',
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
