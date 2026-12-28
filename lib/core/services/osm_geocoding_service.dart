import 'dart:convert';

import '../config/api_config.dart';
import '../network/api_client.dart';
import 'auth_service.dart';
import '../../shared/models/mock_data.dart';

/// A resolved place name from OpenStreetMap's reverse geocoding.
class OsmPlace {
  final String placeName;
  final String area;

  /// The app category that best fits this kind of place.
  final String category;

  const OsmPlace({
    required this.placeName,
    required this.area,
    this.category = 'other',
  });
}

class PlaceSuggestion {
  final String placeName;
  final String area;

  const PlaceSuggestion({required this.placeName, required this.area});
}

/// Calls Kharcha's authenticated geocoding proxy. The server owns provider
/// selection, shared rate limiting, and result caching. Without an account
/// nothing is looked up, so visits never leave the phone.
class OsmGeocodingService {
  OsmGeocodingService._();

  static final instance = OsmGeocodingService._();

  Future<List<PlaceSuggestion>> autocompletePlaces(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2 || AuthController.instance.isGuest) return const [];
    try {
      final uri = Uri.parse(
        '${ApiConfig.baseUrl}/api/geocoding/autocomplete',
      ).replace(queryParameters: {'query': trimmed});
      final response = await ApiClient.instance.get(
        uri,
        timeout: const Duration(seconds: 8),
      );
      if (response.statusCode != 200) return const [];

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic> || data['suggestions'] is! List) {
        return const [];
      }

      return (data['suggestions'] as List)
          .whereType<Map>()
          .map(
            (item) => PlaceSuggestion(
              placeName: item['placeName'] is String
                  ? (item['placeName'] as String).trim()
                  : '',
              area: item['area'] is String
                  ? (item['area'] as String).trim()
                  : '',
            ),
          )
          .where((item) => item.placeName.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Returns null on any network failure, timeout, or malformed response so
  /// callers can fall back to raw coordinates - this must never throw, since
  /// it runs inside a background geofence-exit handler.
  Future<OsmPlace?> reverseGeocode({
    required double lat,
    required double lng,
  }) async {
    if (AuthController.instance.isGuest) return null;
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/geocoding/reverse')
          .replace(
            queryParameters: {'lat': lat.toString(), 'lng': lng.toString()},
          );
      final response = await ApiClient.instance.get(
        uri,
        timeout: const Duration(seconds: 10),
      );
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic> ||
          data['placeName'] is! String ||
          data['area'] is! String) {
        return null;
      }

      return OsmPlace(
        placeName: data['placeName'] as String,
        area: data['area'] as String,
        category: knownCategory(data['category']),
      );
    } catch (_) {
      return null;
    }
  }
}
