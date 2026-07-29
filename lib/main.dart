import 'package:flutter/material.dart';
import 'core/navigation/app_navigator.dart';
import 'core/storage/hive_setup.dart';
import 'core/theme/dark_theme.dart';
import 'features/auth_onboarding/presentation/pages/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await HiveSetup.init();
  runApp(const KharchaApp());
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
