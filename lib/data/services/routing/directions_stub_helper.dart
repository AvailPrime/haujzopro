import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Non-web stub for Google Maps JS DirectionsService.
/// On mobile/desktop platforms, REST API calls are not restricted by browser CORS.
Future<Map<String, dynamic>?> fetchGoogleDirectionsViaWebJs({
  required LatLng origin,
  required LatLng destination,
  List<LatLng> waypoints = const [],
}) async {
  return null;
}
