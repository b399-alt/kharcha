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

  /// Whether the user has granted "Allow all the time" rather than just
  /// "While using the app".
  ///
  /// This distinction is the whole ballgame for Kharcha: the app's premise
  /// is detecting that you left a shop while it sits in your pocket, and
  /// Android only keeps feeding an app locations in that situation if
  /// background access was granted. With merely `whileInUse`, tracking
  /// looks live but quietly stops the moment the app isn't on screen.
  Future<bool> hasBackgroundPermission() async {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always;
  }

  /// Asks for background ("Allow all the time") location.
  ///
  /// Returns true only if it ended up actually granted. On Android 11+ the
  /// OS refuses to show an in-app dialog for this at all - the user has to
  /// choose it themselves on the app's settings page - so a false result
  /// here is expected and callers should offer [openSettings] rather than
  /// treating it as a hard failure. Foreground permission must already be
  /// granted before this is called, or the request is rejected outright.
  Future<bool> requestBackgroundPermission() async {
    try {
      if (await ph.Permission.locationAlways.isGranted) return true;
      final status = await ph.Permission.locationAlways.request();
      return status.isGranted;
    } catch (_) {
      // Not available on this platform/OS version - nothing more to do.
      return false;
    }
  }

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
