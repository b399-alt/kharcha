import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/location_permission_service.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../main_navigation.dart';
import '../../../geofence/data/geofence_manager.dart';

class PermissionScreen extends StatefulWidget {
  final LocationPermissionService? permissionService;
  final Future<void> Function()? onStartTracking;
  final VoidCallback? onCompleted;

  const PermissionScreen({
    super.key,
    this.permissionService,
    this.onStartTracking,
    this.onCompleted,
  });

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  late final LocationPermissionService _locationPermissionService =
      widget.permissionService ?? LocationPermissionService();
  bool _isRequesting = false;

  void _showHowItWorks(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: KharchaColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 24),
                decoration: BoxDecoration(
                  color: KharchaColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const Text('How does this work?', style: KharchaTypography.title),
            const SizedBox(height: 16),
            Text(
              'Kharcha draws a quiet boundary around places like cafés, '
              'supermarkets, and malls. When you step out of that '
              'boundary, your phone notices — no app needs to be open.',
              style: KharchaTypography.body.copyWith(
                color: KharchaColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'That moment triggers a single notification asking what '
              'you spent. The place, area, and time are already filled '
              'in for you — Kharcha handles the where, you handle the '
              'how much.',
              style: KharchaTypography.body.copyWith(
                color: KharchaColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Got it'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Shows the prominent in-app disclosure required by Google Play BEFORE
  /// triggering Android's background location permission request.
  ///
  /// Returns true only when the user explicitly agrees to continue.
  Future<bool> _showBackgroundLocationDisclosure() async {
    final agreed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text(
          'Background location disclosure',
          style: KharchaTypography.title,
        ),
        content: SingleChildScrollView(
          child: Text(
            'Kharcha collects location data in the background even when the '
            'app is closed or not in use.\n\n'
            'Why we need it:\n'
            'To detect when you stop at a place (such as a café or shop) and '
            'then leave it, so Kharcha can send you a single spend-prompt '
            'notification.\n\n'
            'How your data is handled:\n'
            '• Live location readings are evaluated on your device to detect '
            'stops and departures.\n'
            '• If you have an account, only the coordinates of a confirmed '
            'stop are sent through the Kharcha server to OpenStreetMap '
            'Nominatim to look up a place name. Without an account they are '
            'not sent.\n'
            '• Coordinates are stored only if you choose to save a detected '
            'expense.\n'
            '• You can turn location tracking off at any time in Profile or '
            'add expenses manually.\n\n'
            'Tap Continue to proceed to Android’s background location '
            'permission prompt (on Android 11 and newer, choose "Allow all '
            'the time" in system settings).',
            style: KharchaTypography.body.copyWith(
              color: KharchaColors.textSecondary,
              height: 1.5,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return agreed ?? false;
  }

  Future<void> _showBackgroundSettingsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text(
          'Background location is off',
          style: KharchaTypography.title,
        ),
        content: Text(
          'Android has disabled background location requests for Kharcha. '
          'Spend prompts will only work while the app is open, and you can '
          'still add expenses manually.\n\n'
          'To enable background reminders later, open system settings and '
          'set Location to "Allow all the time".',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _locationPermissionService.openSettings();
            },
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }

  /// "While using the app" is not enough for Kharcha to detect a visit
  /// departure while the phone is in your pocket. Android requires a
  /// separate "Allow all the time" grant after foreground permission is
  /// granted, and Google Play requires a prominent disclosure BEFORE
  /// requesting it.
  ///
  /// Never blocks the rest of the app: declining the disclosure or denying
  /// OS permission still lets the user continue and log expenses manually.
  Future<void> _ensureBackgroundPermission() async {
    if (await _locationPermissionService.hasBackgroundPermission()) return;
    if (!mounted) return;

    final agreed = await _showBackgroundLocationDisclosure();
    if (!agreed || !mounted) return;

    final result = await _locationPermissionService
        .requestBackgroundPermission();
    if (result == BackgroundLocationResult.granted || !mounted) return;

    if (result == BackgroundLocationResult.permanentlyDenied) {
      await _showBackgroundSettingsDialog();
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Background location was not enabled. Spend prompts may only work '
          'while Kharcha is open. You can enable it later in Settings.',
        ),
      ),
    );
  }

  Future<void> _showNotificationsDisabledDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: KharchaColors.surfaceElevated,
        title: const Text(
          'Turn on notifications?',
          style: KharchaTypography.title,
        ),
        content: Text(
          'Location tracking is on, but Android notifications are disabled. '
          'Kharcha cannot show a spend prompt after you leave a place until '
          'notifications are allowed in settings.',
          style: KharchaTypography.body.copyWith(
            color: KharchaColors.textSecondary,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Continue'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _locationPermissionService.openSettings();
            },
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
  }

  void _finish() {
    if (widget.onCompleted != null) {
      widget.onCompleted!();
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainNavigation()),
    );
  }

  Future<void> _onAllow() async {
    setState(() => _isRequesting = true);
    final result = await _locationPermissionService.checkAndRequest();
    if (!mounted) return;

    switch (result) {
      case LocationPermissionResult.granted:
        await _ensureBackgroundPermission();
        if (!mounted) return;
        try {
          if (widget.onStartTracking != null) {
            await widget.onStartTracking!();
          } else {
            await GeofenceManager.instance.start(appNavigatorKey);
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  "Location access is on, but the background watcher couldn't "
                  'start ($e). You can still log expenses manually.',
                ),
              ),
            );
          }
        }
        if (!mounted) return;
        try {
          if (widget.onStartTracking == null &&
              !await NotificationService.instance.notificationsEnabled &&
              mounted) {
            await _showNotificationsDisabledDialog();
          }
        } catch (error) {
          debugPrint('Could not check notification permission: $error');
        }
        if (!mounted) return;
        _finish();
        return;
      case LocationPermissionResult.serviceDisabled:
        setState(() => _isRequesting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Location services are turned off. Please enable them to continue.',
            ),
          ),
        );
      case LocationPermissionResult.denied:
        setState(() => _isRequesting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Kharcha needs location access to send you spend nudges. Try again?',
            ),
          ),
        );
      case LocationPermissionResult.deniedForever:
        setState(() => _isRequesting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Location access is blocked in system settings. Open settings to allow it.',
            ),
            action: SnackBarAction(
              label: 'Open Settings',
              onPressed: () => _locationPermissionService.openSettings(),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: KharchaColors.surface,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  FeatherIcons.mapPin,
                  size: 32,
                  color: KharchaColors.primary,
                ),
              ),
              const SizedBox(height: 24),
              const Text('Location setup', style: KharchaTypography.titleLarge),
              const SizedBox(height: 12),
              Text(
                'When you leave a shop, we send you a nudge. That\'s it — '
                'a gentle prompt when you step out, so you never have to '
                'remember to log anything yourself.',
                style: KharchaTypography.body.copyWith(
                  color: KharchaColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              const _PermissionPoint(
                icon: FeatherIcons.volume1,
                text:
                    'Background reminders depend on Android permissions and battery settings',
              ),
              const SizedBox(height: 16),
              _PermissionPoint(
                icon: FeatherIcons.lock,
                text: AuthController.instance.isGuest
                    ? 'Without an account, the places you visit stay on this '
                          'phone'
                    : 'A confirmed stop’s coordinates go via Kharcha to OpenStreetMap Nominatim to name the place',
              ),
              const SizedBox(height: 16),
              const _PermissionPoint(
                icon: FeatherIcons.wifiOff,
                text: 'You can still add expenses manually',
              ),
              const Spacer(),
              Center(
                child: TextButton(
                  onPressed: () => _showHowItWorks(context),
                  child: const Text('How does this work?'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isRequesting ? null : _onAllow,
                  child: _isRequesting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Allow Location Access'),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: _isRequesting ? null : _finish,
                  child: const Text("Not now — I'll add expenses manually"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionPoint extends StatelessWidget {
  final IconData icon;
  final String text;

  const _PermissionPoint({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: KharchaColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 18, color: KharchaColors.success),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: KharchaTypography.body.copyWith(
              color: KharchaColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
