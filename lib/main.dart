import 'dart:async';

import 'package:flutter/material.dart';
import 'core/navigation/app_navigator.dart';
import 'core/network/api_client.dart';
import 'core/services/auth_service.dart';
import 'core/services/currency_service.dart';
import 'core/services/transaction_store.dart';
import 'core/theme/dark_theme.dart';
import 'features/auth_onboarding/presentation/pages/login_screen.dart';
import 'features/auth_onboarding/presentation/pages/splash_screen.dart';
import 'features/geofence/data/geofence_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await CurrencyController.instance.load();
  ApiClient.instance.onSessionExpired = () => unawaited(_onSessionExpired());
  TransactionStore.instance.startAutoSync();
  runApp(const KharchaApp());
}

/// Sends the user back to sign in when the server ends their session.
Future<void> _onSessionExpired() async {
  // Splash and the login screen handle this themselves, and there is no
  // session to end without an account.
  final auth = AuthController.instance;
  if (auth.currentUser == null || auth.isGuest) return;
  AuthController.instance.markSessionExpired();
  TransactionStore.instance.clear();
  try {
    await GeofenceManager.instance.stop();
  } catch (_) {
    // Tracking may not have been running.
  }
  final navigator = appNavigatorKey.currentState;
  if (navigator == null) return;
  unawaited(
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    ),
  );
  final context = navigator.context;
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      const SnackBar(
        content: Text(
          'Your session ended. Sign in again; expenses waiting on this phone '
          'are safe.',
        ),
      ),
    );
}

class KharchaApp extends StatelessWidget {
  const KharchaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kharcha',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      theme: KharchaTheme.dark,
      home: const SplashScreen(),
    );
  }
}
