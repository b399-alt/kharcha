import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

enum LocationPermissionResult {
  granted,
  serviceDisabled,
  denied,
  deniedForever,
}

enum BackgroundLocationResult { granted, denied, permanentlyDenied }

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

  /// Requests background ("Allow all the time") location.
  ///
  /// Callers MUST show a prominent in-app disclosure and obtain explicit
  /// user confirmation before calling this method. Foreground permission must
  /// already be granted, or Android rejects the request immediately. On
  /// Android 11+ (API 30+), the OS redirects the user to the app's Settings
  /// page rather than showing an in-app permission dialog.
  Future<BackgroundLocationResult> requestBackgroundPermission() async {
    try {
      if (await ph.Permission.locationAlways.isGranted) {
        return BackgroundLocationResult.granted;
      }
      final status = await ph.Permission.locationAlways.request();
      if (status.isGranted) return BackgroundLocationResult.granted;
      if (status.isPermanentlyDenied || status.isRestricted) {
        return BackgroundLocationResult.permanentlyDenied;
      }
      return BackgroundLocationResult.denied;
    } catch (_) {
      // Not available on this platform/OS version - nothing more to do.
      return BackgroundLocationResult.denied;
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
