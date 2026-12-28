import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CurrencyInfo {
  final String code;
  final String symbol;

  /// How many units of this currency equal 1 NPR. Fixed/approximate rates -
  /// the app has no exchange-rate API wired up, and needs to work fully
  /// offline anyway.
  final double perNpr;

  const CurrencyInfo({
    required this.code,
    required this.symbol,
    required this.perNpr,
  });
}

const kCurrencies = {
  'NPR': CurrencyInfo(code: 'NPR', symbol: 'Rs.', perNpr: 1.0),
  'USD': CurrencyInfo(code: 'USD', symbol: r'$', perNpr: 1 / 133.5),
  'EUR': CurrencyInfo(code: 'EUR', symbol: '€', perNpr: 1 / 145.0),
  'GBP': CurrencyInfo(code: 'GBP', symbol: '£', perNpr: 1 / 170.0),
  'INR': CurrencyInfo(code: 'INR', symbol: '₹', perNpr: 1 / 1.6),
};

// Rough bounding box around Nepal, used only to guess "am I abroad?" for
// auto-detect - not precise reverse geocoding (see OsmGeocodingService for
// that).
bool _isWithinNepal(double lat, double lng) {
  return lat >= 26.3 && lat <= 30.5 && lng >= 80.0 && lng <= 88.3;
}

/// Global display-currency preference. All expenses are still entered and
/// stored in NPR (via the Spend Prompt keypad) - this only controls
/// how amounts are *shown* app-wide. A single ChangeNotifier (no
/// provider/riverpod in this project) that screens can listen to directly.
class CurrencyController extends ChangeNotifier {
  CurrencyController._();

  static final instance = CurrencyController._();

  static const _currencyKey = 'kharcha_currency';
  static const _autoDetectKey = 'kharcha_currency_auto_detect';

  String _currency = 'NPR';
  String get currency => _currency;
  CurrencyInfo get currencyInfo => kCurrencies[_currency]!;

  bool _autoDetectAbroad = false;
  bool get autoDetectAbroad => _autoDetectAbroad;

  bool _isDetecting = false;
  bool get isDetecting => _isDetecting;

  /// Restores the saved choice. Called once at startup.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_currencyKey);
      if (kCurrencies.containsKey(saved)) _currency = saved!;
      _autoDetectAbroad = prefs.getBool(_autoDetectKey) ?? false;
    } catch (_) {
      // Keep the defaults.
    }
    notifyListeners();
    unawaited(refreshAutoDetection());
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_currencyKey, _currency);
      await prefs.setBool(_autoDetectKey, _autoDetectAbroad);
    } catch (_) {
      // The choice still applies until the app restarts.
    }
  }

  void setCurrency(String code) {
    if (!kCurrencies.containsKey(code) || code == _currency) return;
    _currency = code;
    notifyListeners();
    unawaited(_save());
  }

  Future<void> setAutoDetectAbroad(bool value) async {
    _autoDetectAbroad = value;
    notifyListeners();
    await _save();
    if (value) await _detectFromLocation();
  }

  /// Re-runs the abroad check (e.g. call again after the user has moved).
  /// No-ops if auto-detect is off or a check is already in flight.
  Future<void> refreshAutoDetection() async {
    if (!_autoDetectAbroad || _isDetecting) return;
    await _detectFromLocation();
  }

  Future<void> _detectFromLocation() async {
    _isDetecting = true;
    notifyListeners();
    try {
      final position = await Geolocator.getCurrentPosition();
      final abroad = !_isWithinNepal(position.latitude, position.longitude);
      _currency = abroad ? 'USD' : 'NPR';
      await _save();
    } catch (_) {
      // Location unavailable (denied, no signal, etc.) - leave currency as
      // it was rather than guessing.
    } finally {
      _isDetecting = false;
      notifyListeners();
    }
  }

  double convertFromNpr(double nprAmount) => nprAmount * currencyInfo.perNpr;
}
