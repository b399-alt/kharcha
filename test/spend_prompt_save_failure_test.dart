import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/local_expense_store.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/features/geofence/data/geofence_manager.dart';

import 'support_fake_server.dart';

void main() {
  late Directory phone;
  late FakeServer server;

  setUp(() {
    phone = setUpPhone();
    server = FakeServer();
  });
  tearDown(() => tearDownPhone(phone));

  Future<void> saveFromPrompt(WidgetTester tester, {String? category}) async {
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
        'visitMinutes': 5,
        'placeName': 'Cafe One',
        'area': 'Kathmandu',
        'category': 'food',
      }),
      navigatorKey,
    );
    await tester.pumpAndSettle();
    if (category != null) {
      final chip = find.byKey(Key('category-$category'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
    }
    await tester.ensureVisible(find.text('5'));
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('Save Expense'));
    await tester.pumpAndSettle();
  }

  /// Makes the phone's storage unusable, as when it is full.
  void breakStorage() {
    final blocker = File('${phone.path}/blocked')..createSync();
    LocalExpenseStore.instance.debugRoot = Directory(blocker.path);
  }

  testWidgets('uses the detected category', (tester) async {
    await server.run(() async {
      await saveFromPrompt(tester);
      expect(server.expenses.values.single['category'], 'food');
    });
  });

  testWidgets('uses the category the user picks instead', (tester) async {
    await server.run(() async {
      await saveFromPrompt(tester, category: 'shopping');
      expect(server.expenses.values.single['category'], 'shopping');
    });
  });

  testWidgets('says when an expense is only on the phone, and can retry', (
    tester,
  ) async {
    await server.run(() async {
      server.online = false;
      await saveFromPrompt(tester);
      expect(find.textContaining('Saved on this phone'), findsOne);
      expect(TransactionStore.instance.pendingCount, 1);

      server.online = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(server.expenses, hasLength(1));
      expect(TransactionStore.instance.pendingCount, 0);
    });
  });

  testWidgets('keeps the failure and Retry up if the phone cannot store it', (
    tester,
  ) async {
    await server.run(() async {
      breakStorage();
      await saveFromPrompt(tester);
      expect(find.textContaining("couldn't store"), findsOne);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOne);

      LocalExpenseStore.instance.debugRoot = phone;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(server.expenses, hasLength(1));
    });
  });

  testWidgets('Retry never saves into a different account', (tester) async {
    await server.run(() async {
      breakStorage();
      await saveFromPrompt(tester);
      signIn('user-b');
      LocalExpenseStore.instance.debugRoot = phone;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(server.expenses, isEmpty);
      expect(TransactionStore.instance.transactions, isEmpty);
    });
  });
}
