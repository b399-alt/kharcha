import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geofence_service/geofence_service.dart';
import 'package:geolocator/geolocator.dart' as geolocator;
import '../../../core/services/notification_service.dart';
import '../../../shared/data/transaction_repository.dart';
import '../../../shared/models/transaction.dart';
import '../../../shared/utils/date_format.dart';
import '../presentation/widgets/spend_prompt_sheet.dart';

/// Wires geofence_service to a notification-driven Spend Prompt flow.
///
/// No Galli Maps token is configured, so exit events resolve to raw
/// coordinates instead of a real place name/area (reverse geocoding is
/// stubbed until a token is available).
class GeofenceManager {
  GeofenceManager._();

  static final instance = GeofenceManager._();

  final _repository = TransactionRepository();
  DateTime? _demoGeofenceEnteredAt;

  static const _demoGeofenceId = 'demo_geofence';

  Future<void> start(GlobalKey<NavigatorState> navigatorKey) async {
    await NotificationService.instance.init(
      onNotificationTapped: (payload) => _handleNotificationTap(
        payload,
        navigatorKey,
      ),
    );

    GeofenceService.instance.setup(
      interval: 5000,
      accuracy: 100,
      loiteringDelayMs: 60000,
      statusChangeDelayMs: 10000,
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

    final payload = jsonEncode({
      'lat': location.latitude,
      'lng': location.longitude,
      'visitMinutes': visitMinutes,
    });

    await NotificationService.instance.showSpendPrompt(
      id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: 'How much did you spend here?',
      body: 'You just left a place Kharcha was watching. Tap to log it.',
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
      placeName: 'Location near ${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
      area: 'Exact place name needs a Galli Maps token',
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

  Future<void> _saveResult(SpendPromptResult result, VisitedPlace place) {
    final now = DateTime.now();
    return _repository.add(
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
  }
}
