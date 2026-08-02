import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:kharcha2/features/geofence/data/quick_log_handler.dart';

void main() {
  // saveQuickLogTransaction now posts straight to the deployed backend
  // (see server/routes/transactions.js) rather than writing to local
  // storage, so a full "it actually saves" test needs a real signed-in
  // session and network access - that path was verified manually against
  // the live server (see the two-account isolation test described in
  // server/routes/transactions.js's git history) rather than here.
  //
  // A valid-amount case that reaches AuthTokenStore.read() is deliberately
  // NOT covered here either: flutter_secure_storage's platform channel has
  // no host-side implementation in this widget-test sandbox, and - unlike
  // AuthController.tryRestoreSession()'s identical read().timeout() guard,
  // which resolves fine when driven from a widget's normal pump cycle -
  // calling it directly from a bare top-level function blocks on a native
  // receive port that no Dart-level timeout (fake-clock pump or real
  // Future.timeout) can preempt. Real-device testing covers that path,
  // same as the login/signup submission and location-permission flows
  // excluded from onboarding_flow_test.dart for the same reason.
  testWidgets(
    'saveQuickLogTransaction ignores a non-numeric or zero reply without '
    'touching secure storage or the network',
    (WidgetTester tester) async {
      final payload = jsonEncode({
        'lat': 27.7,
        'lng': 85.3,
        'visitMinutes': 5,
        'placeName': 'Somewhere',
        'area': 'Kathmandu',
      });

      // These return before ever reading the auth token, so they complete
      // immediately even with no platform channel available. Note: a
      // leading "-" isn't a valid case to add here - the digit-only strip
      // (`replaceAll(RegExp(r'[^\d.]'), '')`) removes the minus sign along
      // with everything else non-numeric, so e.g. "-50" parses as a valid
      // positive 50 rather than being rejected.
      await saveQuickLogTransaction(payload, 'not a number');
      await saveQuickLogTransaction(payload, '0');
      expect(tester.takeException(), isNull);
    },
  );
}
