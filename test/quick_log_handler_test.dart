import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kharcha2/features/geofence/data/quick_log_handler.dart';

void main() {
  const payload = '''
    {"lat":27.7,"lng":85.3,"visitMinutes":5,
     "placeName":"Somewhere","area":"Kathmandu"}
  ''';

  group('parseQuickLogAmount', () {
    test('accepts plain, grouped, and rupee-prefixed positive amounts', () {
      expect(parseQuickLogAmount('250'), 250);
      expect(parseQuickLogAmount('1,250.50'), 1250.5);
      expect(parseQuickLogAmount('Rs. 250'), 250);
    });

    test('rejects invalid, negative, zero, and malformed values', () {
      for (final value in [
        '',
        'not a number',
        '0',
        '-50',
        '1,2',
        '250.999',
        '1.2.3',
        '1000000000001',
      ]) {
        expect(parseQuickLogAmount(value), isNull, reason: value);
      }
    });
  });

  test(
    'posts a validated quick expense to the authenticated transactions API',
    () async {
      Uri? requestedUri;
      Map<String, String>? requestedHeaders;
      Map<String, dynamic>? requestedBody;

      final result = await saveQuickLogTransaction(
        payload,
        'Rs. 1,250.50',
        readToken: () async => 'test-access-token',
        sendRequest: (uri, headers, body) async {
          requestedUri = uri;
          requestedHeaders = headers;
          requestedBody = jsonDecode(body) as Map<String, dynamic>;
          return http.Response('{"transaction":{"id":"saved"}}', 201);
        },
      );

      expect(result.status, QuickLogStatus.saved);
      expect(result.amount, 1250.5);
      expect(result.placeName, 'Somewhere');
      expect(requestedUri!.path, '/api/transactions');
      expect(requestedHeaders, {'Content-Type': 'application/json'});
      expect(requestedBody, containsPair('placeName', 'Somewhere'));
      expect(requestedBody, containsPair('area', 'Kathmandu'));
      expect(requestedBody, containsPair('amount', 1250.5));
      expect(requestedBody, containsPair('expenseType', 'personal'));
      expect(requestedBody, containsPair('paymentMethod', 'cash'));
      expect(requestedBody, containsPair('latitude', 27.7));
      expect(requestedBody, containsPair('longitude', 85.3));
      expect(requestedBody!['date'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}T')));
    },
  );

  test(
    'quick-log retries use a stable visit idempotency key and timestamp',
    () async {
      const visitPayload = '''
          {"visitId":"1234567890","leftAt":"2026-12-26T14:00:00.000Z",
           "lat":27.7,"lng":85.3,"visitMinutes":5,
           "placeName":"Somewhere","area":"Kathmandu"}
        ''';
      Map<String, String>? headers;
      Map<String, dynamic>? body;

      final result = await saveQuickLogTransaction(
        visitPayload,
        '250',
        readToken: () async => 'test-access-token',
        sendRequest: (uri, requestHeaders, requestBody) async {
          headers = requestHeaders;
          body = jsonDecode(requestBody) as Map<String, dynamic>;
          return http.Response('{}', 201);
        },
      );

      expect(result.status, QuickLogStatus.saved);
      expect(headers, containsPair('Idempotency-Key', 'visit-1234567890'));
      expect(body, containsPair('date', '2026-12-26T14:00:00.000Z'));
    },
  );

  test('does not send a request without a saved sign-in session', () async {
    var didSendRequest = false;

    final result = await saveQuickLogTransaction(
      payload,
      '250',
      readToken: () async => null,
      sendRequest: (uri, headers, body) async {
        didSendRequest = true;
        return http.Response('', 201);
      },
    );

    expect(result.status, QuickLogStatus.missingSession);
    expect(didSendRequest, isFalse);
  });

  test('reports backend rejection rather than treating it as saved', () async {
    final result = await saveQuickLogTransaction(
      payload,
      '250',
      readToken: () async => 'test-access-token',
      sendRequest: (uri, headers, body) async => http.Response('{}', 401),
    );

    expect(result.status, QuickLogStatus.rejected);
    expect(result.statusCode, 401);
  });

  test(
    'surfaces secure-storage and network failures to the result handler',
    () async {
      final storageResult = await saveQuickLogTransaction(
        payload,
        '250',
        readToken: () async => throw StateError('secure storage unavailable'),
      );
      final networkResult = await saveQuickLogTransaction(
        payload,
        '250',
        readToken: () async => 'test-access-token',
        sendRequest: (uri, headers, body) async =>
            throw StateError('network unavailable'),
      );

      expect(storageResult.status, QuickLogStatus.sessionUnavailable);
      expect(networkResult.status, QuickLogStatus.networkError);
    },
  );

  test(
    'rejects malformed reminder payloads before reading credentials',
    () async {
      var didReadToken = false;

      final result = await saveQuickLogTransaction(
        '{"placeName":"Somewhere","area":"Kathmandu","lat":91,"lng":85}',
        '250',
        readToken: () async {
          didReadToken = true;
          return 'test-access-token';
        },
        sendRequest: (uri, headers, body) async => http.Response('{}', 201),
      );

      expect(result.status, QuickLogStatus.invalidPayload);
      expect(didReadToken, isFalse);
    },
  );
}
