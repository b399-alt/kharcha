import 'package:flutter_test/flutter_test.dart';

import 'package:kharcha2/main.dart';

void main() {
  testWidgets('Splash screen shows Kharcha branding', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const KharchaApp());

    expect(find.text('Kharcha'), findsOneWidget);
    expect(find.text('Spend anywhere. Log in seconds.'), findsOneWidget);

    // Let the splash screen's auto-navigate timer complete. Avoid
    // pumpAndSettle here since the splash pulse animation repeats forever.
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump(const Duration(milliseconds: 300));
  });
}
