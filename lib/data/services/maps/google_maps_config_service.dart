import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'google_maps_web_loader_stub.dart'
    if (dart.library.js_interop) 'google_maps_web_loader_web.dart';

/// Centralized, reusable Google Maps API key manager backed by Firestore
/// (`app_settings/google_map_api`, field `key`, with optional platform overrides
/// `iosKey`, `androidKey`, `webKey`).
class GoogleMapsConfigService extends GetxController {
  static const String _collection = 'app_settings';
  static const String _document = 'google_map_api';
  static const String _cacheStorageKey = 'haujzo_google_maps_api_config_v1';
  static const MethodChannel _iosChannel =
      MethodChannel('com.haujzo/google_maps_config');

  static GoogleMapsConfigService get instance =>
      Get.isRegistered<GoogleMapsConfigService>()
          ? Get.find<GoogleMapsConfigService>()
          : Get.put(GoogleMapsConfigService(), permanent: true);

  final GetStorage _storage = GetStorage();

  final RxString _primaryKey = ''.obs;
  final RxString _iosKey = ''.obs;
  final RxString _androidKey = ''.obs;
  final RxString _webKey = ''.obs;

  /// Becomes `true` once the active platform's Maps SDK is safe to mount.
  final RxBool isMapReady = false.obs;

  bool _iosNativeProvided = false;
  bool _webScriptLoaded = false;
  bool _initialized = false;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _docSub;

  /// Primary API key used for REST endpoints (Directions, Geocoding, Places).
  String get apiKey {
    final primary = _primaryKey.value.trim();
    if (primary.isNotEmpty) return primary;
    if (kIsWeb && _webKey.value.trim().isNotEmpty) return _webKey.value.trim();
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        _iosKey.value.trim().isNotEmpty) {
      return _iosKey.value.trim();
    }
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        _androidKey.value.trim().isNotEmpty) {
      return _androidKey.value.trim();
    }
    return '';
  }

  /// Platform-appropriate key for rendering the interactive GoogleMap widget.
  String get platformSdkKey {
    if (kIsWeb) {
      return _firstNonEmpty([_webKey.value, _primaryKey.value]);
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _firstNonEmpty([_iosKey.value, _primaryKey.value]);
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _firstNonEmpty([_androidKey.value, _primaryKey.value]);
    }
    return _primaryKey.value.trim();
  }

  bool get hasKey => apiKey.isNotEmpty;

  /// Call once in `main()` after `GetStorage.init()` and `Firebase.initializeApp()`
  /// and BEFORE `runApp(...)`.
  static Future<void> initialize() async {
    final service = instance;
    await service._bootstrap();
  }

  Future<void> _bootstrap() async {
    if (_initialized) return;
    _initialized = true;

    // 1. Android native Maps SDK reads its key from AndroidManifest placeholder
    // at build time, so native Android maps can mount immediately.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      isMapReady.value = true;
    }

    // 2. Restore cached values in memory (prioritize fresh Firestore key first
    // when authenticated so rotations take effect on startup).
    _loadFromCache();

    // 3. Fetch latest key from Firestore first when already signed in.
    if (FirebaseAuth.instance.currentUser != null) {
      await refreshFromFirestore(timeout: const Duration(seconds: 4));
      _startRealtimeListener();
    }

    // 4. Fallback to cached key (offline startup or pre-login cache) or native
    // build-time fallback if Firestore fetch did not already configure the SDK.
    if (!isMapReady.value) {
      if (platformSdkKey.isNotEmpty) {
        await _configurePlatformSdk();
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _syncIosNativeState();
      }
    }

    // 5. Listen for auth state changes so newly signed-in users immediately fetch
    // `app_settings/google_map_api` and initialize maps without restarting.
    _authSub?.cancel();
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) async {
      if (user != null) {
        await refreshFromFirestore(timeout: const Duration(seconds: 8));
        _startRealtimeListener();
      } else {
        await _docSub?.cancel();
        _docSub = null;
      }
    });
  }

  /// Forces a fresh read of `app_settings/google_map_api` from Firestore.
  Future<bool> refreshFromFirestore({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection(_collection)
          .doc(_document)
          .get()
          .timeout(timeout);
      if (doc.exists && doc.data() != null) {
        await _applyConfigMap(doc.data()!, persistToCache: true);
        return hasKey;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleMapsConfigService fetch error: $e');
      }
    }
    return hasKey;
  }

  void _startRealtimeListener() {
    _docSub?.cancel();
    try {
      _docSub = FirebaseFirestore.instance
          .collection(_collection)
          .doc(_document)
          .snapshots()
          .listen(
        (doc) {
          if (doc.exists && doc.data() != null) {
            _applyConfigMap(doc.data()!, persistToCache: true);
          }
        },
        onError: (e) {
          if (kDebugMode) {
            debugPrint('GoogleMapsConfigService stream error: $e');
          }
        },
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GoogleMapsConfigService listener init error: $e');
      }
    }
  }

  void _loadFromCache() {
    try {
      final cached = _storage.read(_cacheStorageKey);
      if (cached is Map) {
        _primaryKey.value = (cached['key'] ?? '').toString().trim();
        _iosKey.value = (cached['iosKey'] ?? '').toString().trim();
        _androidKey.value = (cached['androidKey'] ?? '').toString().trim();
        _webKey.value = (cached['webKey'] ?? '').toString().trim();
      }
    } catch (_) {}
  }

  Future<void> _applyConfigMap(
    Map<String, dynamic> data, {
    required bool persistToCache,
  }) async {
    final key = (data['key'] ?? '').toString().trim();
    final iosKey = (data['iosKey'] ?? '').toString().trim();
    final androidKey = (data['androidKey'] ?? '').toString().trim();
    final webKey = (data['webKey'] ?? '').toString().trim();

    if (key.isEmpty && iosKey.isEmpty && androidKey.isEmpty && webKey.isEmpty) {
      return;
    }

    _primaryKey.value = key;
    _iosKey.value = iosKey;
    _androidKey.value = androidKey;
    _webKey.value = webKey;

    if (persistToCache) {
      try {
        await _storage.write(_cacheStorageKey, {
          'key': key,
          'iosKey': iosKey,
          'androidKey': androidKey,
          'webKey': webKey,
        });
      } catch (_) {}
    }

    await _configurePlatformSdk();
  }

  Future<void> _syncIosNativeState() async {
    try {
      final provided = await _iosChannel.invokeMethod<bool>('isApiKeyProvided');
      if (provided == true) {
        _iosNativeProvided = true;
        isMapReady.value = true;
      }
    } catch (_) {}
  }

  Future<void> _configurePlatformSdk() async {
    final sdkKey = platformSdkKey;
    if (sdkKey.isEmpty) return;

    if (kIsWeb) {
      if (!_webScriptLoaded) {
        final loaded = await loadGoogleMapsWebScript(sdkKey);
        if (loaded) {
          _webScriptLoaded = true;
          isMapReady.value = true;
        }
      } else {
        isMapReady.value = true;
      }
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (!_iosNativeProvided) {
        try {
          final ok = await _iosChannel.invokeMethod<bool>(
            'provideApiKey',
            {'apiKey': sdkKey},
          );
          if (ok == true) {
            _iosNativeProvided = true;
            isMapReady.value = true;
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('GoogleMapsConfigService iOS provideApiKey error: $e');
          }
        }
      } else {
        isMapReady.value = true;
      }
      return;
    }

    isMapReady.value = true;
  }

  String _firstNonEmpty(List<String> values) {
    for (final v in values) {
      final trimmed = v.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }

  @override
  void onClose() {
    _authSub?.cancel();
    _docSub?.cancel();
    super.onClose();
  }
}

/// Defers mounting a [GoogleMap] widget until the active platform's Maps SDK
/// has been initialized with the key from `app_settings/google_map_api`.
class GoogleMapsGate extends StatelessWidget {
  const GoogleMapsGate({
    super.key,
    required this.builder,
    this.placeholder,
  });

  final WidgetBuilder builder;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    final mapsConfig = GoogleMapsConfigService.instance;
    return Obx(() {
      if (!mapsConfig.isMapReady.value) {
        return placeholder ??
            Container(
              color: Theme.of(context).scaffoldBackgroundColor,
              alignment: Alignment.center,
              child: const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            );
      }
      return builder(context);
    });
  }
}
