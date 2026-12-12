import '../../data/services/maps/google_maps_config_service.dart';

class APIConstants {
  /// Dynamically loaded from Firestore (`app_settings/google_map_api`, field `key`)
  /// via [GoogleMapsConfigService] — never hardcoded in source code.
  static String get googleMapsAPIKey => GoogleMapsConfigService.instance.apiKey;

  static const String exchangeRateAPIKey = "a0924fba368cc2e80dc4d25f";
}
