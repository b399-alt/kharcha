import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/transaction_store.dart';
import 'package:kharcha2/main_navigation.dart';

void main() {
  testWidgets('main tabs fit a narrow phone without horizontal scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    TransactionStore.instance.debugSetTransactions([]);

    await tester.pumpWidget(const MaterialApp(home: MainNavigation()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.right,
      ),
      findsNothing,
    );

    for (final tab in ['History', 'Profile', 'Home']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      final exception = tester.takeException();
      expect(exception, isNull, reason: '$tab tab at 320px');
    }
  });
}
