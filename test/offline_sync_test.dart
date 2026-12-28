import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kharcha2/core/network/api_client.dart';
import 'package:kharcha2/core/services/auth_service.dart';
import 'package:kharcha2/core/services/auth_token_store.dart';
import 'package:kharcha2/core/services/local_expense_store.dart';
import 'package:kharcha2/core/services/sync_policy.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/features/geofence/data/quick_log_handler.dart';

import 'support_fake_server.dart';

void main() {
  final store = TransactionStore.instance;
  late Directory phone;
  late FakeServer server;

  setUp(() {
    phone = setUpPhone();
    server = FakeServer();
  });
  tearDown(() => tearDownPhone(phone));

  double serverAmount() =>
      (server.expenses.values.single['amount'] as num).toDouble();

  test('an offline expense survives a restart and uploads once', () async {
    await server.run(() async {
      server.online = false;
      final outcome = await store.add(expense('visit-12345678'));
      expect(outcome.status, SaveStatus.queued);
      expect(store.transactions.single.isPending, isTrue);

      await restartApp();
      expect(store.transactions.single.amount, 250);

      server.online = true;
      await store.syncPending();
      await store.syncPending();
      expect(server.expenses, hasLength(1));
      expect(store.pendingCount, 0);
      expect(store.transactions.single.id, 'server-1');
      expect(store.transactions.single.isPending, isFalse);
    });
  });

  test('a lost reply does not record the expense twice', () async {
    await server.run(() async {
      server.loseReplies = true;
      expect(
        (await store.add(expense('key-00000001'))).status,
        SaveStatus.queued,
      );
      expect(server.expenses, hasLength(1));

      server.loseReplies = false;
      await restartApp();
      await store.loadForCurrentUser();
      expect(server.expenses, hasLength(1));
      expect(store.transactions, hasLength(1));
      expect(store.pendingCount, 0);
    });
  });

  test('an edit after a lost reply reaches the same expense', () async {
    await server.run(() async {
      server.loseReplies = true;
      await store.add(expense('key-00000001'));
      server.online = false;
      await store.update(expense('key-00000001', amount: 300));
      await restartApp();
      expect(store.transactions.single.amount, 300);

      server
        ..online = true
        ..loseReplies = false;
      await store.syncPending();
      expect(server.expenses, hasLength(1));
      expect(serverAmount(), 300);
      expect(store.transactions.single.amount, 300);
      expect(store.pendingCount, 0);
    });
  });

  test('deleting after a lost reply removes it from the server too', () async {
    await server.run(() async {
      server.loseReplies = true;
      await store.add(expense('key-00000001'));
      server.online = false;
      await store.delete('key-00000001');
      expect(store.transactions, isEmpty);

      server
        ..online = true
        ..loseReplies = false;
      await store.syncPending();
      expect(server.expenses, isEmpty);
      expect(store.transactions, isEmpty);
      expect(store.pendingCount, 0);
    });
  });

  test('an edit made while uploading is not lost', () async {
    await server.run(() async {
      Future<SaveOutcome>? edit;
      server.during = (request) async {
        server.during = null;
        edit = store.update(expense('key-00000001', amount: 999));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      };
      await store.add(expense('key-00000001'));
      await edit;
      await store.syncPending();
      expect(server.expenses, hasLength(1));
      expect(serverAmount(), 999);
      expect(store.pendingCount, 0);
    });
  });

  test('a delete made while uploading is not undone', () async {
    await server.run(() async {
      Future<SaveOutcome>? removal;
      server.during = (request) async {
        server.during = null;
        removal = store.delete('key-00000001');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      };
      await store.add(expense('key-00000001'));
      await removal;
      await store.syncPending();
      expect(server.expenses, isEmpty);
      expect(store.transactions, isEmpty);
    });
  });

  test('offline edits and deletes of uploaded expenses are kept', () async {
    await server.run(() async {
      await store.add(expense('key-00000001'));
      await store.add(expense('key-00000002'));
      server.online = false;
      await store.update(expense('server-1', amount: 77));
      await store.delete('server-2');
      await restartApp();
      expect(store.transactions.single.amount, 77);

      server.online = true;
      await store.syncPending();
      expect(serverAmount(), 77);
      expect(store.transactions.single.isPending, isFalse);
    });
  });

  test('a refused expense stays visible until it is fixed', () async {
    await server.run(() async {
      server.refuse = true;
      final outcome = await store.add(expense('key-00000001'));
      expect(outcome.status, SaveStatus.rejected);
      await restartApp();
      expect(store.transactions.single.syncError, 'Refused by test.');

      server.refuse = false;
      final requests = server.requests.length;
      await store.syncPending();
      expect(server.requests, hasLength(requests), reason: 'no blind retries');

      await store.update(expense('key-00000001', amount: 10));
      expect(serverAmount(), 10);
      expect(store.pendingCount, 0);
    });
  });

  test('an account problem keeps expenses waiting until it is fixed', () async {
    await server.run(() async {
      server.refuseAccount = true;
      final outcome = await store.add(expense('key-00000001'));
      expect(outcome.status, SaveStatus.queued);
      expect(outcome.message, TransactionStore.accountProblemMessage);
      final requests = server.requests.length;
      await store.add(expense('key-00000002'));
      expect(server.requests, hasLength(requests + 1), reason: 'no hammering');

      await restartApp();
      await store.loadForCurrentUser();
      expect(store.hasAccountProblem, isTrue);
      expect(store.loadError, contains('account'));
      expect(store.transactions, hasLength(2));
      expect(store.transactions.every((t) => t.syncError == null), isTrue);

      server.refuseAccount = false;
      await store.loadForCurrentUser();
      expect(server.expenses, hasLength(2));
      expect(store.pendingCount, 0);
      expect(store.hasAccountProblem, isFalse);
      expect(store.loadError, isNull);
    });
  });

  test('expenses an older version marked as refused are sent again', () async {
    await server.run(() async {
      final stuck = expense('key-00000001', amount: 60);
      await LocalExpenseStore.instance.putPending(
        'user-a',
        PendingChange(
          op: PendingOp.create,
          transaction: stuck,
          queuedAt: DateTime(2026, 12, 28),
          sent: stuck,
          error: 'You are not allowed to perform this action.',
        ),
      );
      await store.loadForCurrentUser();
      expect(serverAmount(), 60);
      expect(store.pendingCount, 0);
    });
  });

  test('one account never sees or uploads another one\'s expenses', () async {
    await server.run(() async {
      server.online = false;
      await store.add(expense('key-00000001'));
      store.clear();
      signIn('user-b');
      server.online = true;
      await store.loadForCurrentUser();
      expect(store.transactions, isEmpty);
      expect(server.expenses, isEmpty);

      store.clear();
      signIn('user-a');
      await store.loadForCurrentUser();
      expect(server.expenses, hasLength(1));
    });
  });

  test('Wi-Fi-only sync waits for Wi-Fi', () async {
    await server.run(() async {
      await SyncPolicy.setWifiOnly(true);
      SyncPolicy.debugConnectivity = () async => [ConnectivityResult.mobile];
      final outcome = await store.add(expense('key-00000001'));
      expect(outcome.status, SaveStatus.queued);
      expect(server.requests, isEmpty);

      SyncPolicy.debugConnectivity = () async => [ConnectivityResult.wifi];
      await store.syncPending();
      expect(server.expenses, hasLength(1));
    });
  });

  test('the last download is shown offline', () async {
    await server.run(() async {
      await store.add(expense('key-00000001'));
      await store.loadForCurrentUser();
      server.online = false;
      store.clear();
      await store.loadForCurrentUser();
      expect(store.transactions.single.id, 'server-1');
      expect(store.isLoading, isFalse);
    });
  });

  test('deleting all data also drops waiting changes', () async {
    await server.run(() async {
      await store.add(expense('key-00000001'));
      server.online = false;
      await store.add(expense('key-00000002'));
      await expectLater(
        store.deleteAll(),
        throwsA(isA<TransactionException>()),
      );
      expect(store.transactions, hasLength(2));

      server.online = true;
      await store.deleteAll();
      await store.syncPending();
      expect(server.expenses, isEmpty);
      await restartApp();
      expect(store.transactions, isEmpty);
    });
  });

  group('amounts typed into a notification', () {
    const payload =
        '{"visitId":"1234567890","leftAt":"2026-12-26T14:00:00.000Z",'
        '"lat":27.7,"lng":85.3,"placeName":"Cafe One","area":"Kathmandu",'
        '"category":"food"}';

    Future<QuickLogResult> log(int? status) => saveQuickLogTransaction(
      payload,
      '250',
      readToken: () async => 'test-token',
      readUserId: () async => 'user-a',
      sendRequest: (_, _, _) async => status == null
          ? throw http.ClientException('offline')
          : http.Response('{}', status),
    );

    test('are kept offline and uploaded by the app', () async {
      await server.run(() async {
        expect((await log(null)).status, QuickLogStatus.queued);
        await store.loadForCurrentUser();
        expect(server.expenses.values.single['category'], 'food');
        expect(store.pendingCount, 0);
      });
    });

    test('leave nothing behind once saved', () async {
      expect((await log(201)).status, QuickLogStatus.saved);
      await restartApp();
      expect(store.pendingCount, 0);
    });

    test('are shown for correction when refused', () async {
      expect((await log(400)).status, QuickLogStatus.rejected);
      await restartApp();
      expect(store.transactions.single.syncError, isNotNull);
    });
  });

  group('starting the app', () {
    Future<bool> restore(
      Future<http.Response> Function(http.Request) respond,
    ) => http.runWithClient(
      () => AuthController.instance.tryRestoreSession(
        serverWait: const Duration(milliseconds: 50),
      ),
      () => MockClient(respond),
    );

    setUp(() async {
      AuthController.instance.currentUser = null;
      await AuthTokenStore.writeSession(
        accessToken: 'old',
        refreshToken: 'refresh',
      );
      await AuthTokenStore.writeUser({
        'id': 'user-a',
        'name': 'Test',
        'email': 'test@example.com',
        'createdAt': '2026-01-01T00:00:00.000Z',
      });
    });

    test('offline keeps the user signed in', () async {
      expect(
        await restore((_) async => throw http.ClientException('offline')),
        isTrue,
      );
      expect(AuthController.instance.currentUser!.id, 'user-a');
      expect(await AuthTokenStore.read(), 'old');
    });

    test('while the server wakes up does not wait for it', () async {
      expect(
        await restore((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return http.Response('', 503);
        }),
        isTrue,
      );
    });

    test('after the server ended the session asks to sign in', () async {
      ApiClient.instance.onSessionExpired = null;
      final restored = await http.runWithClient(
        () => AuthController.instance.tryRestoreSession(),
        () => MockClient((_) async => http.Response('{}', 401)),
      );
      expect(restored, isFalse);
      expect(await AuthTokenStore.read(), isNull);
      expect(await AuthTokenStore.readUserId(), 'user-a');
    });

    test('without a session asks to sign in', () async {
      FlutterSecureStorage.setMockInitialValues({});
      expect(await restore((_) async => http.Response('', 200)), isFalse);
    });
  });
}
