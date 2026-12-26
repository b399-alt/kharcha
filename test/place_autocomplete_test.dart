import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/features/manual_expense/presentation/pages/add_manual_expense_screen.dart';

void main() {
  testWidgets('manual expense place field supports typed autocomplete',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AddManualExpenseScreen()),
    );

    expect(find.byKey(const Key('manualExpensePlaceSearch')), findsOneWidget);
    expect(find.text('Place name'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('manualExpensePlaceSearch')),
      'Nanglo',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
