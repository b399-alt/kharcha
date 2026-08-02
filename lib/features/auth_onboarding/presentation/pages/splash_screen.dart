import 'package:flutter/material.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/services/auth_service.dart';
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
    // Always show the pulse for at least this long, but a stored session
    // needs a real network round-trip to validate (and the free-tier
    // server can take up to ~50s to wake from idle) - flag that on screen
    // once the minimum splash time has passed and it's still checking.
    var sessionResolved = false;
    final minSplash = Future.delayed(const Duration(milliseconds: 2500));
    final sessionCheck = AuthController.instance.tryRestoreSession().then((v) {
      sessionResolved = true;
      return v;
    });

    minSplash.then((_) {
      if (mounted && !sessionResolved) {
        setState(() => _checkingSession = true);
      }
    });

    final hasSession = await sessionCheck;
    await minSplash;
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            hasSession ? const PermissionScreen() : const OnboardingScreen(),
      ),
    );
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
                          'Signing you in…',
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
                'Powered by Galli Maps',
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
