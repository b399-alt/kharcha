import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

enum LocationPermissionResult {
  granted,
  serviceDisabled,
  denied,
  deniedForever,
}

class LocationPermissionService {
  Future<LocationPermissionResult> checkAndRequest() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return LocationPermissionResult.serviceDisabled;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      return LocationPermissionResult.denied;
    }
    if (permission == LocationPermission.deniedForever) {
      return LocationPermissionResult.deniedForever;
    }
    return LocationPermissionResult.granted;
  }

  Future<bool> openSettings() => Geolocator.openAppSettings();

  /// Without this, Android's Doze/App Standby battery optimization can
  /// suspend background location polling for long stretches while the
  /// screen is off, delaying geofence-exit detection by an hour or more
  /// instead of the intended ~10 seconds. Best-effort: if the user denies
  /// it, tracking still runs, just less reliably in the background - this
  /// never blocks the rest of the permission flow either way.
  Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      if (await ph.Permission.ignoreBatteryOptimizations.isGranted) return;
      await ph.Permission.ignoreBatteryOptimizations.request();
    } catch (_) {
      // Not available on this platform/OS version - nothing more to do.
    }
  }

  /// A pure read of the current permission state - unlike [checkAndRequest],
  /// this never triggers the OS permission dialog. Used on Splash to decide
  /// whether a returning user can skip straight past the Permission screen.
  Future<bool> isAlreadyGranted() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }
}
