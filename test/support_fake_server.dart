import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kharcha2/core/services/auth_service.dart';
import 'package:kharcha2/core/services/local_expense_store.dart';
import 'package:kharcha2/core/services/sync_policy.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/shared/models/transaction.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Behaves like the API's transaction routes, including idempotency keys,
/// and can lose connections or replies on demand.
class FakeServer {
  bool online = true;

  /// Requests are carried out but the reply never arrives.
  bool loseReplies = false;
  bool refuse = false;

  /// The account itself is refused, whatever it asks for.
  bool refuseAccount = false;

  /// The monthly budget of the account that logging in signs in to.
  double accountBudget = 0;

  Map<String, dynamic> get _account => {
    'id': 'user-a',
    'name': 'Test',
    'email': 'test@example.com',
    'monthlyBudget': accountBudget,
    'createdAt': '2026-01-01T00:00:00.000Z',
  };
  final Map<String, Map<String, dynamic>> expenses = {};
  final Map<String, (String id, String body)> _keys = {};
  final List<http.Request> requests = [];
  int _nextId = 1;

  /// Runs while a request is being handled, before its reply.
  Future<void> Function(http.Request request)? during;

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    if (!online) throw http.ClientException('offline');
    final response = _respond(request);
    await during?.call(request);
    if (loseReplies) throw http.ClientException('connection lost');
    return response;
  }

  http.Response _respond(http.Request request) {
    http.Response json(int status, Object body) =>
        http.Response(jsonEncode(body), status);
    final path = request.url.pathSegments;
    final id = path.length > 2 ? path[2] : null;
    if (request.url.path == '/api/auth/login') {
      return json(200, {
        'accessToken': 'test-token',
        'refreshToken': null,
        'user': _account,
      });
    }
    if (request.url.path == '/api/auth/budget') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      accountBudget = (body['monthlyBudget'] as num).toDouble();
      return json(200, {'user': _account});
    }
    if (path[1] != 'transactions') return json(404, {'error': 'Not found.'});
    if (refuseAccount) {
      return json(403, {
        'error': 'You are not allowed to perform this action.',
      });
    }
    if (refuse && request.method != 'GET') {
      return json(400, {'error': 'Refused by test.'});
    }
    switch (request.method) {
      case 'GET':
        return json(200, {
          'transactions': expenses.values.toList(),
          'pagination': {'hasMore': false, 'nextCursor': null},
        });
      case 'POST':
        final key = request.headers['Idempotency-Key']!;
        final known = _keys[key];
        if (known != null) {
          if (known.$2 != request.body) {
            return json(409, {'error': 'This key was already used.'});
          }
          return json(200, {'transaction': expenses[known.$1]});
        }
        final newId = 'server-${_nextId++}';
        _keys[key] = (newId, request.body);
        expenses[newId] = {
          ...jsonDecode(request.body) as Map<String, dynamic>,
          'id': newId,
        };
        return json(201, {'transaction': expenses[newId]});
      case 'PUT':
        if (!expenses.containsKey(id)) return json(404, {'error': 'Gone.'});
        expenses[id!] = {
          ...jsonDecode(request.body) as Map<String, dynamic>,
          'id': id,
        };
        return json(200, {'transaction': expenses[id]});
      default:
        if (id == null) {
          expenses.clear();
        } else if (expenses.remove(id) == null) {
          return json(404, {'error': 'Gone.'});
        }
        return json(200, {'success': true});
    }
  }

  Future<T> run<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(_handle));
}

void signIn(String userId) {
  AuthController.instance.currentUser = AuthUser(
    id: userId,
    name: 'Test',
    email: 'test@example.com',
    monthlyBudget: 0,
    createdAt: DateTime(2026),
  );
}

/// A signed-in phone with empty private storage.
Directory setUpPhone() {
  final directory = Directory.systemTemp.createTempSync('kharcha_test');
  LocalExpenseStore.instance.debugRoot = directory;
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({
    'kharcha_auth_session': jsonEncode({
      'accessToken': 'test-token',
      'refreshToken': null,
    }),
  });
  signIn('user-a');
  TransactionStore.instance.clear();
  return directory;
}

void tearDownPhone(Directory directory) {
  AuthController.instance.currentUser = null;
  TransactionStore.instance.clear();
  SyncPolicy.debugConnectivity = null;
  LocalExpenseStore.instance.debugRoot = null;
  directory.deleteSync(recursive: true);
}

/// What a restart does: memory is lost, files are not.
Future<void> restartApp() async {
  TransactionStore.instance.clear();
  await TransactionStore.instance.restoreLocal();
}

Transaction expense(String id, {double amount = 250}) => Transaction(
  id: id,
  placeName: 'Cafe One',
  area: 'Kathmandu',
  category: 'food',
  amount: amount,
  timeStamp: '10:00 AM',
  expenseType: 'personal',
  paymentMethod: 'cash',
  date: DateTime.utc(2026, 12, 26, 14),
);
