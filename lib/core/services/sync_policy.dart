import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const wifiOnlySyncKey = 'kharcha_wifi_only_sync';

/// Decides whether expenses may be synced over the current connection.
class SyncPolicy {
  SyncPolicy._();

  @visibleForTesting
  static Future<List<ConnectivityResult>> Function()? debugConnectivity;

  static Future<bool> isWifiOnly() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(wifiOnlySyncKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setWifiOnly(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(wifiOnlySyncKey, enabled);
  }

  /// True unless "Sync only on Wi-Fi" is on and there is no Wi-Fi. If the
  /// connection type can't be read, the user's restriction wins.
  static Future<bool> canSync() async {
    if (!await isWifiOnly()) return true;
    try {
      final connections =
          await (debugConnectivity ?? Connectivity().checkConnectivity)();
      return connections.contains(ConnectivityResult.wifi) ||
          connections.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return false;
    }
  }
}
