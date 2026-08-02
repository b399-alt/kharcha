import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/galli_config.dart';

/// A resolved place name from Galli Maps' reverse geocoding API.
class GalliPlace {
  final String placeName;
  final String area;

  const GalliPlace({required this.placeName, required this.area});
}

/// Wraps Galli Maps' General Reverse Geocoding REST endpoint.
///
/// https://route-init.gallimap.com/api/v1/reverse/generalReverse
/// Docs: https://gallimaps.com/documentation/galli-api/reverse-geocoding-api
class GalliGeocodingService {
  GalliGeocodingService._();

  static final instance = GalliGeocodingService._();

  static const _baseUrl =
      'https://route-init.gallimap.com/api/v1/reverse/generalReverse';

  /// Returns null on any network failure, timeout, or malformed response so
  /// callers can fall back to raw coordinates - this must never throw, since
  /// it runs inside a background geofence-exit handler.
  Future<GalliPlace?> reverseGeocode({
    required double lat,
    required double lng,
  }) async {
    final uri = Uri.parse(_baseUrl).replace(queryParameters: {
      'accessToken': GalliConfig.accessToken,
      'lat': lat.toString(),
      'lng': lng.toString(),
    });

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (body['success'] != true) return null;

      final data = body['data'] as Map<String, dynamic>?;
      if (data == null) return null;

      final generalName = (data['generalName'] as String?)?.trim() ?? '';
      final place = (data['place'] as String?)?.trim() ?? '';
      final roadName = (data['roadName'] as String?)?.trim() ?? '';
      final municipality = (data['municipality'] as String?)?.trim() ?? '';
      final district = (data['district'] as String?)?.trim() ?? '';

      // When Galli has an actual point-of-interest tagged at this
      // coordinate, its name (e.g. "Himalayan Java") is far more specific
      // than `place`/`generalName`, which are usually just the
      // neighbourhood/tole name (e.g. "Kaulastar"). `pois.location` is a
      // comma-separated string starting with the business name itself.
      final pois = data['pois'] as Map<String, dynamic>?;
      final poiLocation = (pois?['location'] as String?)?.trim() ?? '';
      final poiName = poiLocation.isEmpty ? '' : poiLocation.split(',').first.trim();

      final placeName = [
        poiName,
        place,
        generalName,
        roadName,
      ].firstWhere((v) => v.isNotEmpty, orElse: () => '');
      if (placeName.isEmpty) return null;

      final area = [municipality, district]
          .where((v) => v.isNotEmpty)
          .join(', ');

      return GalliPlace(
        placeName: placeName,
        area: area.isNotEmpty ? area : 'Kathmandu Valley',
      );
    } catch (_) {
      return null;
    }
  }
}
