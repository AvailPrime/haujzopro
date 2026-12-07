import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class GeofenceConfigService extends GetxService {
  static GeofenceConfigService get instance =>
      Get.isRegistered<GeofenceConfigService>()
          ? Get.find<GeofenceConfigService>()
          : Get.put(GeofenceConfigService(), permanent: true);

  static const double defaultRadiusMeters = 500.0;
  static const double minRadiusMeters = 50.0;
  static const double maxRadiusMeters = 5000.0;

  static const String _pickupCacheKey = 'geofence_pickup_radius_m';
  static const String _dropoffCacheKey = 'geofence_dropoff_radius_m';

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final GetStorage _storage = GetStorage();

  final RxDouble pickupRadiusMeters = defaultRadiusMeters.obs;
  final RxDouble dropoffRadiusMeters = defaultRadiusMeters.obs;

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  StreamSubscription<User?>? _authSub;

  @override
  void onInit() {
    super.onInit();
    _loadCachedConfig();
    if (FirebaseAuth.instance.currentUser != null) {
      _listenToGeofenceConfig();
    }
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _listenToGeofenceConfig();
      } else {
        pauseListenerOnLogout();
      }
    });
  }

  void pauseListenerOnLogout() {
    _sub?.cancel();
    _sub = null;
  }

  @override
  void onClose() {
    _sub?.cancel();
    _sub = null;
    _authSub?.cancel();
    super.onClose();
  }

  double _sanitizeMeters(dynamic raw) {
    if (raw is num) {
      final v = raw.toDouble();
      if (v >= minRadiusMeters && v <= maxRadiusMeters) {
        return v;
      }
      if (v > 0) {
        return v.clamp(minRadiusMeters, maxRadiusMeters);
      }
    }
    return defaultRadiusMeters;
  }

  void _loadCachedConfig() {
    final cachedPickup = _storage.read(_pickupCacheKey);
    final cachedDropoff = _storage.read(_dropoffCacheKey);
    if (cachedPickup is num) {
      pickupRadiusMeters.value = _sanitizeMeters(cachedPickup);
    }
    if (cachedDropoff is num) {
      dropoffRadiusMeters.value = _sanitizeMeters(cachedDropoff);
    }
  }

  void _applyData(Map<String, dynamic> data) {
    final pickup = _sanitizeMeters(data['pickupRadiusMeters']);
    final dropoff = _sanitizeMeters(data['dropoffRadiusMeters']);

    pickupRadiusMeters.value = pickup;
    dropoffRadiusMeters.value = dropoff;

    _storage.write(_pickupCacheKey, pickup);
    _storage.write(_dropoffCacheKey, dropoff);
  }

  void _listenToGeofenceConfig() {
    if (FirebaseAuth.instance.currentUser == null) return;
    if (_sub != null) return;
    try {
      _sub = _db
          .collection('app_settings')
          .doc('geofence_config')
          .snapshots()
          .listen(
        (doc) {
          if (doc.exists && doc.data() != null) {
            _applyData(doc.data()!);
          }
        },
        onError: (e) {
          if (kDebugMode) {
            debugPrint('GeofenceConfigService stream error: $e');
          }
        },
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GeofenceConfigService init error: $e');
      }
    }
  }

  Future<void> refreshConfig() async {
    try {
      final doc =
          await _db.collection('app_settings').doc('geofence_config').get();
      if (doc.exists && doc.data() != null) {
        _applyData(doc.data()!);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('GeofenceConfigService fetch error: $e');
      }
    }
  }

  String formatRadiusLabel(double meters) {
    if (meters >= 1000) {
      final km = meters / 1000.0;
      return '${km % 1 == 0 ? km.toStringAsFixed(0) : km.toStringAsFixed(1)} km';
    }
    return '${meters.round()}m';
  }
}
