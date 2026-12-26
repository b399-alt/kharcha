import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/shared/utils/privacy_policy.dart';

void main() {
  testWidgets(
    'shows clear notice when PRIVACY_POLICY_URL is not configured',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => openPrivacyPolicy(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();

      expect(
        find.text('Privacy policy URL is not configured for this build.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'launches configured privacy policy URI and handles failure gracefully',
    (tester) async {
      Uri? launchedUri;
      var shouldFail = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => openPrivacyPolicy(
                  context,
                  uriOverride: Uri.parse('https://example.org/privacy'),
                  launcher: (uri) async {
                    launchedUri = uri;
                    return !shouldFail;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(launchedUri.toString(), 'https://example.org/privacy');

      shouldFail = true;
      await tester.tap(find.text('Open'));
      await tester.pump();
      expect(
        find.textContaining('Could not open the privacy policy.'),
        findsOneWidget,
      );
    },
  );
}
