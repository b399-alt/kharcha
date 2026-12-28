import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/osm_geocoding_service.dart';
import '../../../core/services/transaction_store.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/utils/date_format.dart';
import '../../../shared/utils/save_feedback.dart';
import '../../../shared/models/mock_data.dart';
import '../presentation/widgets/spend_prompt_sheet.dart';
import 'stop_detector.dart';

/// Watches the user's location for real "stops" and turns each departure
/// into a notification-driven Spend Prompt - detecting every place the
/// user stops at, not just one fixed point.
///
/// There is no primitive anywhere for "the user just arrived somewhere
/// new", so this watches the raw location stream itself: once the user has
/// stayed within [_dwellRadiusMeters] of a point for [_dwellThreshold],
/// that's treated as a real visit (not just passing through, e.g. stopped
/// at a crosswalk). When they then get more than [_exitRadiusMeters] away,
/// the Spend Prompt flow fires and the state machine resets to watch for
/// the next stop - so a trip to two different cafes each get their own
/// prompt.
///
/// This deliberately uses `geolocator`'s position stream directly rather
/// than a geofencing package. The `geofence_service` package this used to
/// depend on is discontinued, is pure Dart with no native side at all (so
/// nothing kept location flowing once Android backgrounded the app), and
/// dropped every reading with `isMock` set - which made it impossible to
/// test on an emulator. `geolocator`'s [ForegroundNotificationConfig]
/// gives a genuine `foregroundServiceType=location` service instead, which
/// is what actually keeps detection alive with the screen off and the
/// phone in a pocket. The geofence maths involved is a single
/// distance-from-anchor comparison, so nothing of value was lost.
///
/// Exit events are resolved to a real place name/area via OpenStreetMap's
/// Nominatim reverse-geocoding API. If the call fails (offline, timeout,
/// no data for the coordinates), it falls back to a raw-coordinate label
/// so the flow never breaks.
class GeofenceManager {
  GeofenceManager._();

  static final instance = GeofenceManager._();

  /// All the actual "have they stopped / have they left" judgement lives
  /// here, deliberately kept free of plugins so it can be tested directly.
  /// The default dwell threshold mirrors Profile's "Minimum time before
  /// prompt" (2/5/10 min) and is overwritten per-account in [start].
  final _detector = StopDetector(dwellThreshold: const Duration(minutes: 5));

  StreamSubscription<Position>? _positionSubscription;

  /// A payload from a notification the user tapped while the app's process
  /// was dead. It can't be acted on at the moment it's read (there's no
  /// navigator yet), so it's parked here until [flushPendingLaunchTap].
  String? _pendingLaunchPayload;

  /// Whether location is actively being watched right now. Drives the
  /// Dashboard's tracking pill and Profile's tracking toggle so they
  /// report the real state rather than a local guess.
  bool get isTracking => _positionSubscription != null;

  void setDwellMinutes(int minutes) {
    _detector.dwellThreshold = Duration(minutes: minutes);
  }

  Future<void> start(GlobalKey<NavigatorState> navigatorKey) async {
    _detector.dwellThreshold = Duration(
      minutes: AuthController.instance.currentUser?.minDwellMinutes ?? 5,
    );

    await NotificationService.instance.init(
      onNotificationTapped: (payload) =>
          _handleNotificationTap(payload, navigatorKey),
    );

    // If the app was launched by tapping a spend prompt (rather than the
    // launcher icon), that tap is only ever reported here - the normal tap
    // callback above is not invoked for it. See [flushPendingLaunchTap].
    _pendingLaunchPayload ??= await NotificationService.instance
        .consumeLaunchPayload();

    // Idempotent: Splash restarts tracking on every cold launch, and the
    // Permission screen starts it after a fresh grant - whichever runs
    // second must not end up with two live streams both racing the same
    // state machine.
    if (_positionSubscription != null) return;

    // Without this the stream opens, fails quietly, and the app reports
    // tracking as on when nothing is being watched.
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      throw const PermissionDeniedException('Location access is off.');
    }
    if (_positionSubscription != null) return;

    _detector.reset();

    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: _locationSettings(),
        ).listen(
          _onPosition,
          // A transient stream error (a dropped GPS fix, location briefly
          // switched off) must not tear tracking down permanently.
          onError: (Object error) =>
              debugPrint('Location stream error: $error'),
          cancelOnError: false,
        );
  }

  LocationSettings _locationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        // Every fix matters here - the dwell timer needs to see that the
        // user is *staying* put, which a distance filter would suppress.
        distanceFilter: 0,
        // 5s, not the 3s this used to poll at. That 3s was set when the
        // watcher was silently being suspended in the background anyway,
        // so its cost was never really paid; now that a real foreground
        // service keeps it running continuously, the battery drain is
        // genuine. At 5s a confirmed exit still lands ~10s after crossing
        // the boundary (two readings), which is the latency target, while
        // polling GPS a third less often.
        intervalDuration: const Duration(seconds: 5),
        // This is the whole point of using geolocator directly: it starts
        // a real foreground service, so Android keeps delivering locations
        // with the screen off instead of silently suspending detection the
        // moment the app leaves the foreground.
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Kharcha is watching for spends',
          notificationText:
              "You'll get a nudge when you leave a place you stopped at.",
          notificationChannelName: 'Spend tracking',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
    );
  }

  Future<void> stop() async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _detector.reset();
  }

  void _onPosition(Position position) {
    final exit = _detector.onPosition(
      lat: position.latitude,
      lng: position.longitude,
      accuracy: position.accuracy,
      now: DateTime.now(),
    );
    if (exit == null) return;

    // The detector has already dropped this visit and gone back to
    // watching for the next stop, so a failure in anything below (reverse
    // geocoding, notifying) can never leave the app stuck only ever
    // detecting this one place.
    unawaited(
      _handleExit(exit).catchError((Object error, StackTrace stackTrace) {
        debugPrint('Failed to show spend prompt after leaving a place: $error');
      }),
    );
  }

  Future<void> _handleExit(ConfirmedExit visit) async {
    final visitMinutes = visit.visitMinutes;

    // Reverse-geocode where the visit actually happened (the confirmed
    // stop's centre), not the current position - by the time an exit is
    // confirmed the user is 100m+ away, so geocoding here would describe
    // wherever they walked to instead of the place they left.
    final found = await OsmGeocodingService.instance.reverseGeocode(
      lat: visit.lat,
      lng: visit.lng,
    );
    // With no answer (offline, or no account), reuse the name the user gave
    // this spot before.
    final resolved = found ?? rememberedPlace(visit.lat, visit.lng);

    final placeName =
        resolved?.placeName ??
        'Location near ${visit.lat.toStringAsFixed(4)}, '
            '${visit.lng.toStringAsFixed(4)}';
    final area = resolved?.area ?? '';

    final payload = jsonEncode({
      'visitId': visit.enteredAt.microsecondsSinceEpoch.toString(),
      'lat': visit.lat,
      'lng': visit.lng,
      'visitMinutes': visitMinutes,
      'leftAt': visit.leftAt.toUtc().toIso8601String(),
      'placeName': placeName,
      'area': area,
      'nameIsGuess': found == null,
      'category': resolved == null
          ? 'other'
          : _categoryFor(resolved.placeName, resolved.category),
    });

    await NotificationService.instance.showSpendPrompt(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: 'How much did you spend here?',
      body: resolved != null
          ? 'You just left $placeName. Tap to log it.'
          : 'You just left a place Kharcha was watching. Tap to log it.',
      payload: payload,
    );
  }

  static const _samePlaceMeters = 50;

  /// The nearest place, within a few steps, that already has an expense with
  /// a real name.
  @visibleForTesting
  OsmPlace? rememberedPlace(double lat, double lng) {
    Transaction? nearest;
    var nearestDistance = _samePlaceMeters.toDouble();
    for (final t in TransactionStore.instance.transactions) {
      final tLat = t.latitude, tLng = t.longitude;
      if (tLat == null || tLng == null || isUnnamedPlace(t.placeName)) continue;
      final distance = Geolocator.distanceBetween(lat, lng, tLat, tLng);
      if (distance > nearestDistance) continue;
      nearest = t;
      nearestDistance = distance;
    }
    return nearest == null
        ? null
        : OsmPlace(
            placeName: nearest.placeName,
            area: nearest.area,
            category: nearest.category,
          );
  }

  /// The category the user last chose for this place, or [suggested].
  String _categoryFor(String placeName, String suggested) {
    final previous =
        TransactionStore.instance.transactions
            .where((t) => t.placeName == placeName && t.category != 'other')
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return knownCategory(previous.firstOrNull?.category ?? suggested);
  }

  /// Opens the Spend Prompt for a notification that was tapped while the
  /// app's process was dead. Called once the main navigation is on screen,
  /// since [start] runs before there's anywhere to show a sheet.
  void flushPendingLaunchTap(GlobalKey<NavigatorState> navigatorKey) {
    final payload = _pendingLaunchPayload;
    if (payload == null) return;
    _pendingLaunchPayload = null;
    _handleNotificationTap(payload, navigatorKey);
  }

  void _handleNotificationTap(
    String payload,
    GlobalKey<NavigatorState> navigatorKey,
  ) {
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final Map<String, dynamic> data;
    try {
      data = jsonDecode(payload) as Map<String, dynamic>;
    } catch (_) {
      return; // Not a spend-prompt payload - nothing sensible to open.
    }

    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    if (lat == null || lng == null) return;

    final place = VisitedPlace(
      visitId: data['visitId'] as String?,
      leftAt: DateTime.tryParse(data['leftAt'] as String? ?? '')?.toLocal(),
      placeName: data['placeName'] as String? ?? 'Unknown place',
      area: data['area'] as String? ?? '',
      nameIsGuess: data['nameIsGuess'] == true,
      category: knownCategory(data['category']),
      exitTime: formatTime12h(DateTime.now()),
      visitMinutes: (data['visitMinutes'] as num?)?.toInt() ?? 0,
      latitude: lat,
      longitude: lng,
    );

    showSpendPromptSheet(context, place: place).then((result) {
      if (result == null) return;
      _saveResult(result, place, navigatorKey);
    });
  }

  /// Test-only: plays the part of a tap on a spend-prompt notification.
  @visibleForTesting
  void debugHandleNotificationTap(
    String payload,
    GlobalKey<NavigatorState> navigatorKey,
  ) => _handleNotificationTap(payload, navigatorKey);

  Future<void> _saveResult(
    SpendPromptResult result,
    VisitedPlace place,
    GlobalKey<NavigatorState> navigatorKey,
  ) {
    final now = DateTime.now();
    final occurredAt = place.leftAt ?? now;
    final expense = Transaction(
      id: place.visitId == null ? const Uuid().v4() : 'visit-${place.visitId}',
      placeName: result.placeName ?? place.placeName,
      area: place.area,
      category: result.category,
      amount: result.amount,
      timeStamp: formatTime12h(occurredAt),
      expenseType: result.expenseType,
      paymentMethod: result.paymentMethod,
      clientTag: result.clientTag,
      date: occurredAt,
      latitude: place.latitude,
      longitude: place.longitude,
    );
    final userId = AuthController.instance.currentUser?.id;
    return saveWithFeedback(() async {
      // Never let a retry put one account's expense into another's.
      if (AuthController.instance.currentUser?.id != userId) {
        return const SaveOutcome(SaveStatus.synced);
      }
      return TransactionStore.instance.add(expense);
    }, navigatorKey: navigatorKey);
  }
}
