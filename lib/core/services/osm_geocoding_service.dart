import 'dart:convert';
import 'package:http/http.dart' as http;

/// A resolved place name from OpenStreetMap's reverse geocoding.
class OsmPlace {
  final String placeName;
  final String area;

  const OsmPlace({required this.placeName, required this.area});
}

/// Wraps OpenStreetMap's Nominatim reverse geocoding API.
///
/// https://nominatim.org/release-docs/latest/api/Reverse/
/// Public instance, so this must respect Nominatim's usage policy: a
/// descriptive User-Agent (required, or requests get blocked) and no more
/// than ~1 request/second - naturally satisfied here since this only ever
/// fires once per geofence exit, not in a loop.
class OsmGeocodingService {
  OsmGeocodingService._();

  static final instance = OsmGeocodingService._();

  static const _baseUrl = 'https://nominatim.openstreetmap.org/reverse';

  /// Returns null on any network failure, timeout, or malformed response so
  /// callers can fall back to raw coordinates - this must never throw, since
  /// it runs inside a background geofence-exit handler.
  Future<OsmPlace?> reverseGeocode({
    required double lat,
    required double lng,
  }) async {
    final uri = Uri.parse(_baseUrl).replace(queryParameters: {
      'format': 'jsonv2',
      'lat': lat.toString(),
      'lon': lng.toString(),
      // Building/POI level detail - the whole point is getting the actual
      // business name (e.g. "Himalayan Java"), not just the neighbourhood.
      'zoom': '18',
      'addressdetails': '1',
      'accept-language': 'en',
    });

    try {
      final response = await http.get(
        uri,
        headers: {
          // Required by Nominatim's usage policy - requests without an
          // identifying User-Agent get blocked outright.
          'User-Agent': 'Kharcha-ExpenseTracker/1.0 (coursework project)',
        },
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data.containsKey('error')) return null;

      final address = data['address'] as Map<String, dynamic>? ?? {};

      // `name` is the actual tagged point-of-interest (a shop, cafe,
      // market, etc.) when Nominatim has one at this exact coordinate -
      // that's what makes this "Himalayan Java" instead of just "Thamel".
      // Fall back to the road, then the raw display_name, if there's no
      // POI tagged here.
      final name = (data['name'] as String?)?.trim() ?? '';
      final road = (address['road'] as String?)?.trim() ?? '';
      final displayName = (data['display_name'] as String?)?.trim() ?? '';
      final firstDisplaySegment = displayName.isEmpty
          ? ''
          : displayName.split(',').first.trim();

      final placeName = [
        name,
        road,
        firstDisplaySegment,
      ].firstWhere((v) => v.isNotEmpty, orElse: () => '');
      if (placeName.isEmpty) return null;

      final neighbourhood = (address['neighbourhood'] as String?)?.trim() ?? '';
      final suburb = (address['suburb'] as String?)?.trim() ?? '';
      final cityDistrict = (address['city_district'] as String?)?.trim() ?? '';
      final city = (address['city'] as String?)?.trim() ?? '';
      final locality = [neighbourhood, suburb, cityDistrict]
          .firstWhere((v) => v.isNotEmpty, orElse: () => '');

      final area = [locality, city].where((v) => v.isNotEmpty).join(', ');

      return OsmPlace(
        placeName: placeName,
        area: area.isNotEmpty ? area : 'Kathmandu Valley',
      );
    } catch (_) {
      return null;
    }
  }
}
