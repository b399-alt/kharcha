import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../../../../core/navigation/app_navigator.dart';
import '../../../../core/services/location_permission_service.dart';
import '../../../../main_navigation.dart';
import '../../../geofence/data/geofence_manager.dart';

class PermissionScreen extends StatefulWidget {
  const PermissionScreen({super.key});

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  final _locationPermissionService = LocationPermissionService();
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

  Future<void> _onAllow() async {
    setState(() => _isRequesting = true);
    final result = await _locationPermissionService.checkAndRequest();
    if (!mounted) return;

    switch (result) {
      case LocationPermissionResult.granted:
        await _locationPermissionService.requestIgnoreBatteryOptimizations();
        try {
          await GeofenceManager.instance.start(appNavigatorKey);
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
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const MainNavigation()),
        );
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
              const Text(
                'One permission needed',
                style: KharchaTypography.titleLarge,
              ),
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
                text: 'Runs quietly in the background',
              ),
              const SizedBox(height: 16),
              const _PermissionPoint(
                icon: FeatherIcons.lock,
                text: 'Your location is never shared',
              ),
              const SizedBox(height: 16),
              const _PermissionPoint(
                icon: FeatherIcons.wifiOff,
                text: 'Works offline, syncs when connected',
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
