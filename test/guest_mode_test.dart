import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/auth_service.dart';
import 'package:kharcha2/core/services/auth_token_store.dart';
import 'package:kharcha2/core/services/guest_data.dart';
import 'package:kharcha2/core/services/local_expense_store.dart';
import 'package:kharcha2/core/services/osm_geocoding_service.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/core/theme/dark_theme.dart';
import 'package:kharcha2/features/auth_onboarding/presentation/pages/login_screen.dart';
import 'package:kharcha2/features/auth_onboarding/presentation/pages/onboarding_screen.dart';
import 'package:kharcha2/features/auth_onboarding/presentation/pages/permission_screen.dart';
import 'package:kharcha2/features/dashboard/presentation/widgets/account_reminder.dart';
import 'package:kharcha2/features/geofence/data/geofence_manager.dart';
import 'package:kharcha2/features/geofence/data/quick_log_handler.dart';
import 'package:kharcha2/main_navigation.dart';
import 'package:kharcha2/shared/models/transaction.dart';

import 'support_fake_server.dart';

void main() {
  final store = TransactionStore.instance;
  final auth = AuthController.instance;
  late Directory phone;
  late FakeServer server;

  setUp(() async {
    phone = setUpPhone();
    FlutterSecureStorage.setMockInitialValues({});
    server = FakeServer();
    await auth.startAsGuest();
    store.clear();
    await store.loadForCurrentUser();
  });
  tearDown(() => tearDownPhone(phone));

  Future<void> restart() async {
    auth.currentUser = null;
    store.clear();
    expect(await auth.tryRestoreSession(), isFalse);
    expect(await auth.wasGuest(), isTrue);
    await auth.startAsGuest();
    await store.loadForCurrentUser();
  }

  Future<void> logIn() async {
    await auth.logIn(email: 'test@example.com', password: 'secret');
    store.clear();
  }

  double total() => server.expenses.values.fold(
    0,
    (sum, e) => sum + (e['amount'] as num).toDouble(),
  );

  test('expenses and settings survive a restart and are never sent', () async {
    await server.run(() async {
      final outcome = await store.add(expense('key-00000001'));
      expect(outcome.status, SaveStatus.synced);
      await store.add(expense('key-00000002', amount: 40));
      await store.update(expense('key-00000001', amount: 300));
      await store.delete('key-00000002');
      await auth.updateBudget(5000, minDwellMinutes: 10);
      await auth.updateAlertThreshold(70);

      await restart();
      expect(store.transactions.single.amount, 300);
      expect(store.transactions.single.isPending, isFalse);
      expect(store.pendingCount, 0);
      expect(auth.currentUser!.monthlyBudget, 5000);
      expect(auth.currentUser!.minDwellMinutes, 10);
      expect(auth.currentUser!.alertThresholdPercent, 70);

      await store.syncPending();
      await OsmGeocodingService.instance.reverseGeocode(lat: 27.7, lng: 85.3);
      await OsmGeocodingService.instance.autocompletePlaces('cafe');
      expect(server.requests, isEmpty);

      await store.deleteAll();
      await restart();
      expect(store.transactions, isEmpty);
      expect(server.requests, isEmpty);
    });
  });

  test('an amount typed into a notification is kept, not sent', () async {
    await server.run(() async {
      final result = await saveQuickLogTransaction(
        '{"visitId":"1234567890","leftAt":"2026-12-26T14:00:00.000Z",'
            '"lat":27.7,"lng":85.3,"placeName":"Location near 27.7, 85.3",'
            '"area":""}',
        '250',
      );
      expect(result.status, QuickLogStatus.saved);
      await store.loadForCurrentUser();
      expect(store.transactions.single.amount, 250);
      expect(server.requests, isEmpty);
    });
  });

  group('logging in', () {
    test('leaves guest expenses alone until they are added', () async {
      await server.run(() async {
        await store.add(expense('key-00000001'));
        await logIn();
        await store.loadForCurrentUser();
        await store.syncPending();
        expect(store.transactions, isEmpty);
        expect(server.expenses, isEmpty);
        expect((await GuestData.read()).expenseCount, 1);
      });
    });

    test('adds every expense once, even if replies are lost', () async {
      await server.run(() async {
        for (var i = 1; i <= 5; i++) {
          await store.add(expense('key-0000000$i', amount: i.toDouble()));
        }
        await store.update(expense('key-00000001', amount: 100));
        await logIn();
        server.loseReplies = true;
        expect(await GuestData.addToAccount(), isTrue);
        await store.loadForCurrentUser();

        server.loseReplies = false;
        store.clear();
        await store.loadForCurrentUser();
        expect(server.expenses, hasLength(5));
        expect(total(), 114);
        expect(store.transactions, hasLength(5));
        expect(store.pendingCount, 0);
        expect((await GuestData.read()).expenseCount, 0);
      });
    });

    test('can be finished after being cut off halfway', () async {
      await server.run(() async {
        for (var i = 1; i <= 4; i++) {
          await store.add(expense('key-0000000$i'));
        }
        await logIn();
        // The app dies after two of the four were handed over, and those
        // two are uploaded at the next start.
        final guest = Directory('${phone.path}/expenses/guest/pending');
        final account = Directory('${phone.path}/expenses/user-a/pending')
          ..createSync(recursive: true);
        for (final file in guest.listSync().whereType<File>().take(2)) {
          file.renameSync('${account.path}/${file.uri.pathSegments.last}');
        }
        await store.loadForCurrentUser();
        expect(server.expenses, hasLength(2));
        expect((await GuestData.read()).expenseCount, 2);

        await GuestData.addToAccount();
        await store.loadForCurrentUser();
        expect(server.expenses, hasLength(4));
        expect(store.transactions, hasLength(4));
      });
    });

    test('works offline and uploads later', () async {
      await server.run(() async {
        await store.add(expense('key-00000001'));
        await logIn();
        server.online = false;
        await GuestData.addToAccount();
        await store.loadForCurrentUser();
        expect(store.transactions.single.isPending, isTrue);
        server.online = true;
        await store.syncPending();
        expect(server.expenses, hasLength(1));
      });
    });

    test("keeps the account's budget, or uses the phone's if none", () async {
      await server.run(() async {
        await auth.updateBudget(5000);
        server.accountBudget = 9000;
        await logIn();
        await GuestData.addToAccount();
        expect(auth.currentUser!.monthlyBudget, 9000);

        await auth.startAsGuest();
        await auth.updateBudget(5000);
        server.accountBudget = 0;
        await logIn();
        await GuestData.addToAccount();
        expect(auth.currentUser!.monthlyBudget, 5000);
        expect((await GuestData.read()).budget, 0);
      });
    });

    test('is what the app remembers afterwards', () async {
      await server.run(() async {
        await logIn();
        await Future<void>.delayed(Duration.zero);
        expect(await AuthTokenStore.readUserId(), 'user-a');
        expect(await auth.wasGuest(), isFalse);
      });
    });
  });

  test(
    'a spot named before is suggested nearby but not further away',
    () async {
      await store.add(
        Transaction.fromJson({
          ...expense('x').toJson(),
          'id': 'key-00000001',
          'placeName': 'Momo House',
          'latitude': 27.7000,
          'longitude': 85.3000,
        }),
      );
      final manager = GeofenceManager.instance;
      expect(manager.rememberedPlace(27.7002, 85.3)?.placeName, 'Momo House');
      expect(manager.rememberedPlace(27.7010, 85.3), isNull);
    },
  );

  void usePhoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1800, 3000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('starting explains the limits first', (tester) async {
    usePhoneScreen(tester);
    auth.currentUser = null;
    await tester.pumpWidget(
      MaterialApp(theme: KharchaTheme.dark, home: const OnboardingScreen()),
    );
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start using Kharcha'));
    await tester.pumpAndSettle();
    expect(find.text('Your expenses stay on this phone'), findsOne);
    expect(find.text('You type the place names'), findsOne);
    expect(auth.currentUser, isNull);

    await tester.tap(find.text('Continue without an account'));
    await tester.pumpAndSettle();
    expect(auth.isGuest, isTrue);
    expect(find.byType(PermissionScreen), findsOne);
  });

  group('the question after logging in', () {
    Future<void> logInOnScreen(WidgetTester tester) async {
      usePhoneScreen(tester);
      await tester.pumpWidget(
        MaterialApp(theme: KharchaTheme.dark, home: const LoginScreen()),
      );
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'test@example.com');
      await tester.enterText(fields.at(1), 'secret-password');
      await tester.tap(find.text('Log In'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Add 2 expenses to your account?'), findsOne);
      expect(find.textContaining('test@example.com'), findsWidgets);
      expect(server.expenses, isEmpty);
    }

    testWidgets('adds them on yes', (tester) async {
      await server.run(() async {
        await store.add(expense('key-00000001'));
        await store.add(expense('key-00000002'));
        await logInOnScreen(tester);
        await tester.tap(find.text('Add to account'));
        await tester.pumpAndSettle();
        expect(find.byType(MainNavigation), findsOne);
        expect(server.expenses, hasLength(2));
        expect(store.transactions, hasLength(2));
      });
    });

    testWidgets('leaves them on the phone on no', (tester) async {
      await server.run(() async {
        await store.add(expense('key-00000001'));
        await store.add(expense('key-00000002'));
        await logInOnScreen(tester);
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(find.byType(MainNavigation), findsOne);
        expect(server.expenses, isEmpty);
        expect(store.transactions, isEmpty);
        expect((await GuestData.read()).expenseCount, 2);
      });
    });
  });

  testWidgets('a visit without a name asks for one', (tester) async {
    usePhoneScreen(tester);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigatorKey, home: const Scaffold()),
    );
    GeofenceManager.instance.debugHandleNotificationTap(
      jsonEncode({
        'visitId': '1234567890',
        'leftAt': '2026-12-26T14:00:00.000Z',
        'lat': 27.7,
        'lng': 85.3,
        'placeName': 'Location near 27.7000, 85.3000',
        'area': '',
        'nameIsGuess': true,
      }),
      navigatorKey,
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('spendPromptPlaceName')),
      'Momo House',
    );
    await tester.ensureVisible(find.text('5'));
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('Save Expense'));
    await tester.pumpAndSettle();
    expect(store.transactions.single.placeName, 'Momo House');
    expect(server.requests, isEmpty);
  });

  testWidgets('the backup reminder appears once', (tester) async {
    Future<void> show(int count) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AccountReminder(expenseCount: count)),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(9);
    expect(find.text('Create an account'), findsNothing);
    await show(10);
    expect(find.text('Back up your 10 expenses'), findsOne);
    await tester.tap(find.byTooltip('Dismiss'));
    await show(11);
    expect(find.text('Create an account'), findsNothing);
  });

  test('guest files are separate from every account', () async {
    await store.add(expense('key-00000001'));
    expect(await LocalExpenseStore.instance.readPending('user-a'), isEmpty);
  });
}
