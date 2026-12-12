import 'dart:js_interop';

@JS('haujzoLoadGoogleMaps')
external JSPromise<JSBoolean> _haujzoLoadGoogleMaps(JSString apiKey);

/// Dynamically loads the Google Maps JavaScript SDK via the helper defined in
/// `web/index.html` using the API key fetched from Firestore (`app_settings/google_map_api`).
Future<bool> loadGoogleMapsWebScript(String apiKey) async {
  final trimmed = apiKey.trim();
  if (trimmed.isEmpty) return false;
  try {
    final result = await _haujzoLoadGoogleMaps(trimmed.toJS).toDart;
    return result.toDart;
  } catch (_) {
    return false;
  }
}
