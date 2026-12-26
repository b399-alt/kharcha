import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/main_navigation.dart';
import 'package:kharcha2/shared/models/transaction.dart';

void main() {
  testWidgets(
    'history search waits for debounce and filters real transactions',
    (tester) async {
      TransactionStore.instance.debugSetTransactions([
        Transaction(
          id: 'cafe-id',
          placeName: 'Cafe One',
          area: 'Kathmandu',
          category: 'food',
          amount: 250,
          timeStamp: '10:00 AM',
          expenseType: 'personal',
          paymentMethod: 'cash',
          date: DateTime.now(),
        ),
        Transaction(
          id: 'market-id',
          placeName: 'Market Hall',
          area: 'Lalitpur',
          category: 'shopping',
          amount: 800,
          timeStamp: '11:00 AM',
          expenseType: 'personal',
          paymentMethod: 'cash',
          date: DateTime.now(),
        ),
      ]);
      addTearDown(() => TransactionStore.instance.debugSetTransactions([]));

      await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(find.text('Cafe One'), findsOneWidget);
      expect(find.text('Market Hall'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('historySearch')), 'market');
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Cafe One'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Market Hall'), findsOneWidget);
      expect(find.text('Cafe One'), findsNothing);
    },
  );
}
