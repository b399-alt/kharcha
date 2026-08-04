import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geofence_service/geofence_service.dart';
import 'package:geolocator/geolocator.dart' as geolocator;
import '../../../core/services/auth_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/osm_geocoding_service.dart';
import '../../../core/services/transaction_store.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/utils/date_format.dart';
import '../presentation/widgets/spend_prompt_sheet.dart';

/// Wires geofence_service to a notification-driven Spend Prompt flow,
/// detecting every place the user stops at - not just one fixed point.
///
/// geofence_service can only report ENTER/EXIT for geofences you've
/// already registered; it has no primitive for "the user just arrived
/// somewhere new". So instead of registering one static geofence up
/// front, this watches the raw location stream itself: once the user has
/// stayed within [_dwellRadiusMeters] of a point for [_dwellThreshold],
/// that's treated as a real visit (not just passing through, e.g. stopped
/// at a crosswalk), and a geofence is registered there dynamically. When
/// the user leaves it, the existing EXIT-driven Spend Prompt flow fires,
/// the geofence is torn down, and the state machine resets to watch for
/// the next stop - so a trip to two different cafes each get their own
/// prompt, instead of only ever detecting whichever point tracking
/// happened to start at.
///
/// Exit events are resolved to a real place name/area via OpenStreetMap's
/// Nominatim reverse-geocoding API - it returns the actual tagged
/// point-of-interest name (a cafe, shop, market, etc.) when one exists at
/// that coordinate, not just the neighbourhood. If the call fails (offline,
/// timeout, no data for the coordinates), it falls back to a raw-coordinate
/// label so the flow never breaks.
class GeofenceManager {
  GeofenceManager._();

  static final instance = GeofenceManager._();

  static const _dwellRadiusMeters = 60.0;
  static const _exitRadiusMeters = 100.0;

  /// How long a stop must be dwelled at before it counts as a real visit -
  /// mirrors Budget Setup's "Minimum time before prompt" (2/5/10 min),
  /// persisted per-account. Mutable rather than a constant so changing it
  /// takes effect immediately without restarting tracking.
  Duration _dwellThreshold = const Duration(minutes: 5);

  _PendingStop? _candidate;
  _ActiveVisit? _activeVisit;

  void setDwellMinutes(int minutes) {
    _dwellThreshold = Duration(minutes: minutes);
  }

  Future<void> start(GlobalKey<NavigatorState> navigatorKey) async {
    _dwellThreshold =
        Duration(minutes: AuthController.instance.currentUser?.minDwellMinutes ?? 5);

    await NotificationService.instance.init(
      onNotificationTapped: (payload) => _handleNotificationTap(
        payload,
        navigatorKey,
      ),
    );

    GeofenceService.instance.setup(
      // Tuned for ~10s worst-case exit-to-notification latency
      // (interval + statusChangeDelayMs), while still keeping a real
      // debounce window so ordinary GPS jitter near the boundary doesn't
      // fire a false EXIT.
      interval: 3000,
      accuracy: 100,
      loiteringDelayMs: 60000,
      statusChangeDelayMs: 7000,
      useActivityRecognition: false,
      allowMockLocations: false,
      printDevLog: false,
      geofenceRadiusSortType: GeofenceRadiusSortType.DESC,
    );

    GeofenceService.instance.addGeofenceStatusChangeListener(
      _onGeofenceStatusChanged,
    );
    GeofenceService.instance.addLocationChangeListener(_onLocationChanged);

    // Starts with no geofences registered - the location listener above
    // registers one dynamically once it recognizes a real stop.
    await GeofenceService.instance.start();
  }

  Future<void> stop() async {
    await GeofenceService.instance.stop();
    _candidate = null;
    _activeVisit = null;
  }

  /// Runs on every raw location update, independent of any registered
  /// geofence. Only tracks candidate stops while there's no confirmed
  /// visit in progress - once one is confirmed, the registered geofence's
  /// own EXIT event (below) takes over.
  void _onLocationChanged(Location location) {
    if (_activeVisit != null) return;

    final candidate = _candidate;
    if (candidate == null) {
      _candidate = _PendingStop(location.latitude, location.longitude, DateTime.now());
      return;
    }

    final distance = geolocator.Geolocator.distanceBetween(
      candidate.lat,
      candidate.lng,
      location.latitude,
      location.longitude,
    );

    if (distance > _dwellRadiusMeters) {
      // Moved on before dwelling long enough here - just passing through
      // (e.g. walking, a traffic light). Start tracking a fresh candidate
      // from this new point instead.
      _candidate = _PendingStop(location.latitude, location.longitude, DateTime.now());
      return;
    }

    if (DateTime.now().difference(candidate.since) < _dwellThreshold) {
      return; // Still within the radius, but hasn't dwelled long enough yet.
    }

    // Confirmed: stayed within ~60m for 3+ minutes - treat this as a real
    // visit and start watching for the user to leave it.
    final geofenceId = 'visit_${DateTime.now().millisecondsSinceEpoch}';
    _activeVisit = _ActiveVisit(
      geofenceId: geofenceId,
      lat: candidate.lat,
      lng: candidate.lng,
      enteredAt: candidate.since,
    );
    _candidate = null;

    GeofenceService.instance.addGeofence(
      Geofence(
        id: geofenceId,
        latitude: candidate.lat,
        longitude: candidate.lng,
        radius: [GeofenceRadius(id: 'radius_100m', length: _exitRadiusMeters)],
      ),
    );
  }

  Future<void> _onGeofenceStatusChanged(
    Geofence geofence,
    GeofenceRadius radius,
    GeofenceStatus status,
    Location location,
  ) async {
    if (status != GeofenceStatus.EXIT) return;

    final visit = _activeVisit;
    // Guards against a stale/duplicate event for a visit that's already
    // been torn down.
    if (visit == null || visit.geofenceId != geofence.id) return;

    // Tear this visit down and go back to watching for the next stop
    // regardless of what happens below (reverse geocoding, saving, etc.)
    // - a failure in any of that must never leave the app stuck only
    // ever detecting this one place.
    _activeVisit = null;
    GeofenceService.instance.removeGeofenceById(geofence.id);

    final visitMinutes = DateTime.now().difference(visit.enteredAt).inMinutes;

    // Reverse-geocode where the visit actually happened (the confirmed
    // stop's center), not the exit event's location (which is wherever
    // the user has walked to, ~100m+ away, by the time EXIT fires).
    final resolved = await OsmGeocodingService.instance.reverseGeocode(
      lat: visit.lat,
      lng: visit.lng,
    );

    final placeName = resolved?.placeName ??
        'Location near ${visit.lat.toStringAsFixed(4)}, '
            '${visit.lng.toStringAsFixed(4)}';
    final area = resolved?.area ?? 'Reverse geocoding unavailable right now';

    final payload = jsonEncode({
      'lat': visit.lat,
      'lng': visit.lng,
      'visitMinutes': visitMinutes,
      'placeName': placeName,
      'area': area,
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

  void _handleNotificationTap(
    String payload,
    GlobalKey<NavigatorState> navigatorKey,
  ) {
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final data = jsonDecode(payload) as Map<String, dynamic>;
    final lat = (data['lat'] as num).toDouble();
    final lng = (data['lng'] as num).toDouble();
    final visitMinutes = data['visitMinutes'] as int;

    final place = VisitedPlace(
      placeName: data['placeName'] as String,
      area: data['area'] as String,
      category: 'other',
      exitTime: formatTime12h(DateTime.now()),
      visitMinutes: visitMinutes,
      latitude: lat,
      longitude: lng,
    );

    showSpendPromptSheet(context, place: place).then((result) {
      if (result == null) return;
      _saveResult(result, place);
    });
  }

  Future<void> _saveResult(SpendPromptResult result, VisitedPlace place) async {
    final now = DateTime.now();
    try {
      await TransactionStore.instance.add(
        Transaction(
          id: now.millisecondsSinceEpoch.toString(),
          placeName: place.placeName,
          area: place.area,
          category: place.category,
          amount: result.amount,
          timeStamp: formatTime12h(now),
          expenseType: result.expenseType,
          paymentMethod: result.paymentMethod,
          clientTag: result.clientTag,
          date: now,
          latitude: place.latitude,
          longitude: place.longitude,
        ),
      );
    } on TransactionException catch (e) {
      // Best-effort, same as the rest of the geofence flow - there's no
      // reliable UI surface left open by the time this resolves (the Spend
      // Prompt sheet has already closed).
      debugPrint('Failed to save geofence expense: ${e.message}');
    }
  }
}

/// A candidate stop the user hasn't dwelled at long enough yet to confirm
/// as a real visit.
class _PendingStop {
  final double lat;
  final double lng;
  final DateTime since;

  _PendingStop(this.lat, this.lng, this.since);
}

/// A confirmed visit with a geofence currently registered, waiting for the
/// user to leave it.
class _ActiveVisit {
  final String geofenceId;
  final double lat;
  final double lng;
  final DateTime enteredAt;

  _ActiveVisit({
    required this.geofenceId,
    required this.lat,
    required this.lng,
    required this.enteredAt,
  });
}
