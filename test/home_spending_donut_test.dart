import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/features/dashboard/presentation/pages/dashboard_screen.dart';
import 'package:kharcha2/shared/models/transaction.dart';
import 'package:kharcha2/shared/utils/format.dart';

void main() {
  testWidgets('home shows interactive real monthly category spending donut', (
    tester,
  ) async {
    final now = DateTime.now();
    TransactionStore.instance.debugSetTransactions([
      Transaction(
        id: 'home-food',
        placeName: 'Cafe',
        area: 'Town',
        category: 'food',
        amount: 75,
        timeStamp: '12:00',
        expenseType: 'work',
        paymentMethod: 'cash',
        date: now,
      ),
      Transaction(
        id: 'home-grocery',
        placeName: 'Market',
        area: 'Town',
        category: 'grocery',
        amount: 25,
        timeStamp: '13:00',
        expenseType: 'personal',
        paymentMethod: 'cash',
        date: now,
      ),
    ]);
    addTearDown(() => TransactionStore.instance.debugSetTransactions([]));

    await tester.pumpWidget(const MaterialApp(home: DashboardScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('homeSpendingDonutChart')),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('homeSpendingDonutChart')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('analyticsDonutCenterTotal')))
          .data,
      formatRs(100),
    );

    final donut = tester.getRect(
      find.byKey(const ValueKey('homeSpendingDonutChart')),
    );
    final radius = donut.width * 0.34;
    await tester.tapAt(Offset(donut.center.dx, donut.center.dy - radius));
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
          .widget<Text>(find.byKey(const ValueKey('analyticsDonutCenterTotal')))
          .data,
      formatRs(75),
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

    await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('homeSpendingDonutChart')),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('analyticsDonutCenterTotal')))
          .data,
      formatRs(75),
    );
  });
}
