import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/navigation/app_navigator.dart';
import '../../../core/services/location_permission_service.dart';
import '../data/geofence_manager.dart';

/// Turns location tracking on or off, asking for location access if needed,
/// and remembers the choice only when it took effect.
Future<void> setLocationTracking(BuildContext context, bool enabled) async {
  final messenger = ScaffoldMessenger.of(context);
  final permissions = LocationPermissionService();

  if (enabled) {
    String? problem;
    var canOpenSettings = false;
    try {
      switch (await permissions.checkAndRequest()) {
        case LocationPermissionResult.granted:
          await GeofenceManager.instance.start(appNavigatorKey);
        case LocationPermissionResult.serviceDisabled:
          problem = 'Turn on location services on this phone, then try again.';
        case LocationPermissionResult.denied:
          problem = 'Kharcha needs location access to notice visits.';
        case LocationPermissionResult.deniedForever:
          problem = 'Location access is blocked in system settings.';
          canOpenSettings = true;
      }
    } catch (error) {
      debugPrint('Could not start tracking: ${error.runtimeType}');
      problem = "Couldn't start tracking. Try again.";
    }
    if (problem != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(problem),
          persist: false,
          action: canOpenSettings
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: () => permissions.openSettings(),
                )
              : null,
        ),
      );
      return;
    }
  } else {
    await GeofenceManager.instance.stop();
  }

  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('kharcha_location_tracking', enabled);
}
