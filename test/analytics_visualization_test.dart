import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/features/dashboard/presentation/pages/insights_screen.dart';
import 'package:kharcha2/shared/models/transaction.dart';
import 'package:kharcha2/shared/utils/format.dart';

void main() {
  testWidgets(
    'analytics donut selects and resets real category data and expense filters',
    (tester) async {
      final now = DateTime.now();
      TransactionStore.instance.debugSetTransactions([
        Transaction(
          id: 'food-work',
          placeName: 'Cafe',
          area: 'Town',
          category: 'food',
          amount: 80,
          timeStamp: '12:00',
          expenseType: 'work',
          paymentMethod: 'cash',
          date: now,
        ),
        Transaction(
          id: 'grocery-personal',
          placeName: 'Market',
          area: 'Town',
          category: 'grocery',
          amount: 20,
          timeStamp: '13:00',
          expenseType: 'personal',
          paymentMethod: 'cash',
          date: now,
        ),
        Transaction(
          id: 'shopping-business',
          placeName: 'Mall',
          area: 'Town',
          category: 'shopping',
          amount: 200,
          timeStamp: '14:00',
          expenseType: 'business',
          paymentMethod: 'digital',
          date: DateTime(now.year, now.month - 1, 15),
        ),
      ]);
      addTearDown(() => TransactionStore.instance.debugSetTransactions([]));

      await tester.pumpWidget(const MaterialApp(home: InsightsScreen()));
      await tester.pumpAndSettle();

      final totalFinder = find.byKey(const ValueKey('analyticsTotalSpending'));
      expect(tester.widget<Text>(totalFinder).data, formatRs(100));

      final donut = tester.getRect(
        find.byKey(const ValueKey('analyticsDonutChart')),
      );
      await tester.tapAt(
        Offset(donut.center.dx, donut.top + donut.height * (0.5 - 0.34)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('analyticsDonutCenterCategory')),
            )
            .data,
        'FOOD',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('analyticsDonutCenterTotal')),
            )
            .data,
        formatRs(80),
      );

      await tester.tapAt(donut.center);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('analyticsDonutCenterCategory')),
            )
            .data,
        'TOTAL SPENDING',
      );

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('analyticsCategoryfood')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('20%'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1200));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('analyticsExpenseTypeWork')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(totalFinder).data, formatRs(80));
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('analyticsCategoryfood')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('analyticsCategorygrocery')),
        findsNothing,
      );

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('analyticsExpenseTypeAll')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(totalFinder).data, formatRs(100));

      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Monthly trend'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('analyticsMonthlyTrendChart')),
        findsOneWidget,
      );
    },
  );
}
