import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/location_permission_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/transaction_store.dart';
import '../../../../main_navigation.dart';
import '../../../geofence/data/geofence_manager.dart';
import 'onboarding_screen.dart';
import 'permission_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  bool _checkingSession = false;
  bool _notificationsDisabledOnResume = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.94, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _resolveStartDestination();
  }

  Future<void> _resolveStartDestination() async {
    // Always show the pulse for at least this long, but resolving where to
    // go can take longer - a stored session needs a real network
    // round-trip to validate (the free-tier server can take up to ~50s to
    // wake from idle), and a returning user also needs a GPS read to
    // restart the geofence watcher. Flag that on screen once the minimum
    // splash time has passed and it's still working.
    var resolved = false;
    final minSplash = Future.delayed(const Duration(milliseconds: 2500));
    final destinationFuture = _determineDestination().then((v) {
      resolved = true;
      return v;
    });

    minSplash.then((_) {
      if (mounted && !resolved) {
        setState(() => _checkingSession = true);
      }
    });

    final destination = await destinationFuture;
    await minSplash;
    if (!mounted) return;

    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => destination));
    if (_notificationsDisabledOnResume) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final destinationContext = appNavigatorKey.currentContext;
        if (destinationContext == null) return;
        ScaffoldMessenger.of(destinationContext).showSnackBar(
          SnackBar(
            content: const Text(
              'Notifications are off, so spend prompts cannot appear.',
            ),
            action: SnackBarAction(
              label: 'Settings',
              onPressed: () => LocationPermissionService().openSettings(),
            ),
          ),
        );
      });
    }
  }

  /// Returning users with an already-granted permission skip the
  /// Onboarding/Login/Permission screens entirely - tracking resumes
  /// silently and they land straight on the Dashboard, since there's
  /// nothing left for them to grant or confirm.
  Future<Widget> _determineDestination() async {
    final auth = AuthController.instance;
    final wasGuest = auth.wasGuest();
    if (!await auth.tryRestoreSession()) {
      if (!await wasGuest) return const OnboardingScreen();
      await auth.startAsGuest();
    }

    // With an earlier download to show there is no need to hold the splash
    // screen for the server; the list refreshes once it answers.
    if (await TransactionStore.instance.restoreLocal()) {
      unawaited(TransactionStore.instance.loadForCurrentUser());
    } else {
      await TransactionStore.instance.loadForCurrentUser();
    }

    final locationPermissionService = LocationPermissionService();
    final alreadyGranted = await locationPermissionService.isAlreadyGranted();
    if (!alreadyGranted) return const PermissionScreen();

    try {
      final prefs = await SharedPreferences.getInstance();
      final trackingEnabled =
          prefs.getBool('kharcha_location_tracking') ?? true;
      if (trackingEnabled) {
        await GeofenceManager.instance.start(appNavigatorKey);
      }
    } catch (error) {
      debugPrint('Could not resume background tracking: $error');
      // Non-fatal - the app is still fully usable without active
      // geofencing this session (manual logging still works), same
      // graceful handling as PermissionScreen's own "Allow" flow.
    }

    try {
      _notificationsDisabledOnResume =
          !await NotificationService.instance.notificationsEnabled;
    } catch (error) {
      debugPrint('Could not check notification permission: $error');
    }
    return const MainNavigation();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: ScaleTransition(
                  scale: _pulseAnimation,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Kharcha',
                        style: TextStyle(
                          fontFamily: KharchaTypography.fontFamily,
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: KharchaColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Spend anywhere. Log in seconds.',
                        style: KharchaTypography.body.copyWith(
                          color: KharchaColors.textSecondary,
                        ),
                      ),
                      if (_checkingSession) ...[
                        const SizedBox(height: 16),
                        Text(
                          'Getting things ready…',
                          style: KharchaTypography.caption.copyWith(
                            color: KharchaColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 32),
              child: Text(
                'Powered by OpenStreetMap',
                style: KharchaTypography.caption.copyWith(
                  color: KharchaColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
