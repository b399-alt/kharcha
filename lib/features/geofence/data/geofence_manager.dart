import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geofence_service/geofence_service.dart';
import 'package:geolocator/geolocator.dart' as geolocator;
import '../../../core/services/notification_service.dart';
import '../../../core/services/osm_geocoding_service.dart';
import '../../../core/services/transaction_store.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/utils/date_format.dart';
import '../presentation/widgets/spend_prompt_sheet.dart';

/// Wires geofence_service to a notification-driven Spend Prompt flow.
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

  DateTime? _demoGeofenceEnteredAt;
  double? _demoGeofenceLat;
  double? _demoGeofenceLng;

  static const _demoGeofenceId = 'demo_geofence';

  Future<void> start(GlobalKey<NavigatorState> navigatorKey) async {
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

    final position = await geolocator.Geolocator.getCurrentPosition();
    _demoGeofenceEnteredAt = DateTime.now();
    _demoGeofenceLat = position.latitude;
    _demoGeofenceLng = position.longitude;

    final demoGeofence = Geofence(
      id: _demoGeofenceId,
      latitude: position.latitude,
      longitude: position.longitude,
      radius: [GeofenceRadius(id: 'radius_100m', length: 100)],
    );

    await GeofenceService.instance.start([demoGeofence]);
  }

  Future<void> stop() async {
    await GeofenceService.instance.stop();
  }

  Future<void> _onGeofenceStatusChanged(
    Geofence geofence,
    GeofenceRadius radius,
    GeofenceStatus status,
    Location location,
  ) async {
    if (status != GeofenceStatus.EXIT) return;

    final enteredAt = _demoGeofenceEnteredAt ?? DateTime.now();
    final visitMinutes = DateTime.now().difference(enteredAt).inMinutes;

    // Reverse-geocode the geofence's CENTER (where the visit actually
    // happened - e.g. the cafe), not the exit event's location (which is
    // wherever the user has walked to, ~100m+ away, by the time EXIT fires).
    final visitLat = _demoGeofenceLat ?? location.latitude;
    final visitLng = _demoGeofenceLng ?? location.longitude;

    final resolved = await OsmGeocodingService.instance.reverseGeocode(
      lat: visitLat,
      lng: visitLng,
    );

    final placeName = resolved?.placeName ??
        'Location near ${visitLat.toStringAsFixed(4)}, '
            '${visitLng.toStringAsFixed(4)}';
    final area = resolved?.area ?? 'Reverse geocoding unavailable right now';

    final payload = jsonEncode({
      'lat': visitLat,
      'lng': visitLng,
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
