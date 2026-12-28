import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kharcha2/core/theme/dark_theme.dart';
import 'package:kharcha2/features/auth_onboarding/presentation/pages/login_screen.dart';

void main() {
  Future<void> openSheet(WidgetTester tester) async {
    // Wide, because the placeholder test font is far wider than a real one.
    tester.view.physicalSize = const Size(1800, 2700);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: KharchaTheme.dark, home: const LoginScreen()),
    );
    await tester.tap(find.text('Forgot?'));
    await tester.pumpAndSettle();
  }

  Finder emailField() => find.descendant(
    of: find.byType(BottomSheet),
    matching: find.byType(TextFormField),
  );

  testWidgets('the sheet is only as tall as its content', (tester) async {
    await openSheet(tester);
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(450));
  });

  testWidgets('a bad address is explained and nothing is sent', (tester) async {
    var requests = 0;
    await http.runWithClient(
      () async {
        await openSheet(tester);
        await tester.enterText(emailField(), 'not-an-email');
        await tester.tap(find.text('Send reset link'));
        await tester.pumpAndSettle();
        expect(find.text('Enter a valid email address.'), findsOne);
        expect(requests, 0);
      },
      () => MockClient((_) async {
        requests++;
        return http.Response('{}', 202);
      }),
    );
  });

  testWidgets('a failure keeps the address, then sending confirms it', (
    tester,
  ) async {
    var fail = true;
    final sent = <String>[];
    await http.runWithClient(
      () async {
        await openSheet(tester);
        await tester.enterText(emailField(), ' me@example.com ');
        await tester.tap(find.text('Send reset link'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Could not reach the server'), findsOne);

        fail = false;
        await tester.tap(find.text('Send reset link'));
        await tester.pumpAndSettle();
        expect(find.text('Check your email'), findsOne);
        expect(find.textContaining('me@example.com'), findsWidgets);
        expect(sent, ['me@example.com']);

        await tester.tap(find.text('Back to log in'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
      },
      () => MockClient((request) async {
        if (fail) throw http.ClientException('offline');
        sent.add((jsonDecode(request.body) as Map)['email'] as String);
        return http.Response('{"message":"ok"}', 202);
      }),
    );
  });
}
