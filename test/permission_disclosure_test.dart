import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha2/core/services/location_permission_service.dart';
import 'package:kharcha2/features/auth_onboarding/presentation/pages/permission_screen.dart';

class _FakeLocationPermissionService extends LocationPermissionService {
  final List<String> calls = [];
  LocationPermissionResult foregroundResult;
  bool backgroundGranted;
  BackgroundLocationResult backgroundResult;

  _FakeLocationPermissionService({
    this.foregroundResult = LocationPermissionResult.granted,
    this.backgroundGranted = false,
    this.backgroundResult = BackgroundLocationResult.granted,
  });

  @override
  Future<LocationPermissionResult> checkAndRequest() async {
    calls.add('foreground');
    return foregroundResult;
  }

  @override
  Future<bool> hasBackgroundPermission() async {
    calls.add('hasBackground');
    return backgroundGranted;
  }

  @override
  Future<BackgroundLocationResult> requestBackgroundPermission() async {
    calls.add('requestBackground');
    return backgroundResult;
  }

  @override
  Future<bool> openSettings() async {
    calls.add('openSettings');
    return true;
  }
}

Future<void> _pumpPermissionScreen(
  WidgetTester tester, {
  required _FakeLocationPermissionService service,
  required VoidCallback onCompleted,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      home: PermissionScreen(
        permissionService: service,
        onStartTracking: () async {},
        onCompleted: onCompleted,
      ),
    ),
  );
}

Future<void> _settleFrame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets(
    'shows prominent disclosure before requesting background location',
    (tester) async {
      final service = _FakeLocationPermissionService();
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text('Allow Location Access'));
      await _settleFrame(tester);

      expect(find.text('Background location disclosure'), findsOneWidget);
      expect(
        find.textContaining('even when the app is closed or not in use'),
        findsOneWidget,
      );
      expect(service.calls, ['foreground', 'hasBackground']);

      await tester.tap(find.text('Continue'));
      await _settleFrame(tester);

      expect(service.calls, [
        'foreground',
        'hasBackground',
        'requestBackground',
      ]);
      expect(completed, isTrue);
    },
  );

  testWidgets(
    'declining disclosure skips OS background request and continues',
    (tester) async {
      final service = _FakeLocationPermissionService();
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text('Allow Location Access'));
      await _settleFrame(tester);

      await tester.tap(find.text('Not now'));
      await _settleFrame(tester);

      expect(service.calls, ['foreground', 'hasBackground']);
      expect(completed, isTrue);
    },
  );

  testWidgets(
    'background denial continues gracefully without re-prompting',
    (tester) async {
      final service = _FakeLocationPermissionService(
        backgroundResult: BackgroundLocationResult.denied,
      );
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text('Allow Location Access'));
      await _settleFrame(tester);
      await tester.tap(find.text('Continue'));
      await _settleFrame(tester);

      expect(
        service.calls.where((c) => c == 'requestBackground').length,
        1,
      );
      expect(find.text('Background location disclosure'), findsNothing);
      expect(
        find.textContaining('Background location was not enabled'),
        findsOneWidget,
      );
      expect(completed, isTrue);
    },
  );

  testWidgets(
    'permanently denied background location offers system settings',
    (tester) async {
      final service = _FakeLocationPermissionService(
        backgroundResult: BackgroundLocationResult.permanentlyDenied,
      );
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text('Allow Location Access'));
      await _settleFrame(tester);
      await tester.tap(find.text('Continue'));
      await _settleFrame(tester);

      expect(find.text('Background location is off'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await _settleFrame(tester);

      expect(service.calls, contains('openSettings'));
      expect(completed, isTrue);
    },
  );

  testWidgets(
    'already granted background location skips disclosure and request',
    (tester) async {
      final service = _FakeLocationPermissionService(backgroundGranted: true);
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text('Allow Location Access'));
      await _settleFrame(tester);

      expect(find.text('Background location disclosure'), findsNothing);
      expect(service.calls, ['foreground', 'hasBackground']);
      expect(completed, isTrue);
    },
  );

  testWidgets(
    'foreground permanent denial offers settings without background request',
    (tester) async {
      final service = _FakeLocationPermissionService(
        foregroundResult: LocationPermissionResult.deniedForever,
      );
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text('Allow Location Access'));
      await _settleFrame(tester);

      expect(find.text('Open Settings'), findsOneWidget);
      expect(service.calls, ['foreground']);
      expect(completed, isFalse);
    },
  );

  testWidgets(
    'manual skip bypasses location permission prompts completely',
    (tester) async {
      final service = _FakeLocationPermissionService();
      var completed = false;
      await _pumpPermissionScreen(
        tester,
        service: service,
        onCompleted: () => completed = true,
      );

      await tester.tap(find.text("Not now — I'll add expenses manually"));
      await _settleFrame(tester);

      expect(service.calls, isEmpty);
      expect(completed, isTrue);
    },
  );
}
