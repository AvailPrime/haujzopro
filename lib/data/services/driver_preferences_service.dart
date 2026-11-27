import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import '../../features/shop/controllers/active_jobs_controller.dart';
import '../../features/shop/controllers/driver/driver_dashboard_controller.dart';

class DriverPreferencesService extends GetxService {
  static DriverPreferencesService get instance =>
      Get.isRegistered<DriverPreferencesService>()
          ? Get.find<DriverPreferencesService>()
          : Get.put(DriverPreferencesService(), permanent: true);

  final GetStorage _storage = GetStorage();
  final FlutterTts _alertTts = FlutterTts();
  bool _ttsInitialized = false;

  // Navigation & Telematics Observables
  final RxBool highAccuracyGps = true.obs;
  final RxBool voiceGuidance = true.obs;
  final RxBool trafficOverlay = false.obs;
  final RxString preferredMapNav = 'Google Maps'.obs;

  // Dispatch & Alert Observables
  final RxBool loudDispatchAlerts = true.obs;
  final RxBool vibrationAlerts = true.obs;
  final RxBool chatSoundAlerts = true.obs;
  final RxBool tripPushNotifications = true.obs;
  final RxBool highValueLoadBroadcasts = true.obs;

  DateTime _lastChimeTime = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastChatAlertTime = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void onInit() {
    super.onInit();
    loadAll();
  }

  @override
  void onClose() {
    try {
      _alertTts.stop();
    } catch (_) {}
    super.onClose();
  }

  void loadAll() {
    highAccuracyGps.value = _storage.read('pref_high_accuracy_gps') ?? true;
    voiceGuidance.value = _storage.read('pref_voice_guidance') ?? true;
    trafficOverlay.value = _storage.read('pref_traffic_overlay') ?? false;
    preferredMapNav.value = _storage.read('pref_map_nav_app') ?? 'Google Maps';

    loudDispatchAlerts.value = _storage.read('pref_loud_dispatch_alerts') ?? true;
    vibrationAlerts.value = _storage.read('pref_vibration_alerts') ?? true;
    chatSoundAlerts.value = _storage.read('pref_chat_sound_alerts') ?? true;
    tripPushNotifications.value = _storage.read('pref_trip_notifications') ?? true;
    highValueLoadBroadcasts.value = _storage.read('pref_high_value_broadcasts') ?? true;
  }

  // ================= REAL-TIME SETTERS =================

  void setHighAccuracyGps(bool value) {
    highAccuracyGps.value = value;
    _storage.write('pref_high_accuracy_gps', value);

    if (Get.isRegistered<DriverDashboardController>()) {
      final dash = Get.find<DriverDashboardController>();
      if (dash.isOnline.value) {
        dash.positionStream?.cancel();
        dash.startLocationUpdates();
      }
    }
    if (Get.isRegistered<ActiveJobsController>()) {
      final jobs = Get.find<ActiveJobsController>();
      jobs.refreshLocationStreamAccuracy();
    }
  }

  void setVoiceGuidance(bool value) {
    voiceGuidance.value = value;
    _storage.write('pref_voice_guidance', value);

    if (Get.isRegistered<DriverDashboardController>()) {
      final dash = Get.find<DriverDashboardController>();
      dash.isMuted.value = !value;
      if (!value) {
        try {
          dash.flutterTts.stop();
        } catch (_) {}
      }
    }
    if (Get.isRegistered<ActiveJobsController>()) {
      final jobs = Get.find<ActiveJobsController>();
      jobs.isMuted.value = !value;
      if (!value) {
        try {
          jobs.flutterTts.stop();
        } catch (_) {}
      }
    }
  }

  void setTrafficOverlay(bool value) {
    trafficOverlay.value = value;
    _storage.write('pref_traffic_overlay', value);

    if (Get.isRegistered<DriverDashboardController>()) {
      Get.find<DriverDashboardController>().isTrafficEnabled.value = value;
    }
  }

  void setPreferredMapNav(String value) {
    preferredMapNav.value = value;
    _storage.write('pref_map_nav_app', value);
  }

  void setLoudDispatchAlerts(bool value) {
    loudDispatchAlerts.value = value;
    _storage.write('pref_loud_dispatch_alerts', value);
    _syncAlertPrefsToFirestore();
  }

  void setVibrationAlerts(bool value) {
    vibrationAlerts.value = value;
    _storage.write('pref_vibration_alerts', value);
    if (value) {
      HapticFeedback.mediumImpact();
    }
  }

  void setChatSoundAlerts(bool value) {
    chatSoundAlerts.value = value;
    _storage.write('pref_chat_sound_alerts', value);
    _syncAlertPrefsToFirestore();
  }

  void setTripPushNotifications(bool value) {
    tripPushNotifications.value = value;
    _storage.write('pref_trip_notifications', value);
    _syncAlertPrefsToFirestore();
  }

  void setHighValueLoadBroadcasts(bool value) {
    highValueLoadBroadcasts.value = value;
    _storage.write('pref_high_value_broadcasts', value);
    _syncAlertPrefsToFirestore();
  }

  /// Sync notification/broadcast preferences to Firestore so backend/FCM respects them
  Future<void> _syncAlertPrefsToFirestore() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) return;

      final prefs = {
        'loudDispatchAlerts': loudDispatchAlerts.value,
        'chatSoundAlerts': chatSoundAlerts.value,
        'tripNotificationsEnabled': tripPushNotifications.value,
        'highValueBroadcastsEnabled': highValueLoadBroadcasts.value,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(uid)
          .set({'notificationPreferences': prefs}, SetOptions(merge: true));
    } catch (e) {
      if (kDebugMode) {
        print('[PREFS SYNC] Non-fatal Firestore sync error: $e');
      }
    }
  }

  // ================= REAL-TIME ALERT TRIGGERS =================

  /// Central haptic trigger respecting `vibrationAlerts`
  Future<void> triggerHaptic({
    bool heavy = false,
    bool vibrate = false,
    bool selection = false,
  }) async {
    if (!vibrationAlerts.value) return;
    try {
      if (vibrate) {
        await HapticFeedback.vibrate();
      } else if (heavy) {
        await HapticFeedback.heavyImpact();
      } else if (selection) {
        await HapticFeedback.selectionClick();
      } else {
        await HapticFeedback.mediumImpact();
      }
    } catch (_) {}
  }

  Future<void> _ensureTtsReady() async {
    if (_ttsInitialized) return;
    try {
      await _alertTts.setLanguage('en-US');
      await _alertTts.setSpeechRate(0.5);
      await _alertTts.setVolume(1.0);
      await _alertTts.setPitch(1.05);
      _ttsInitialized = true;
    } catch (_) {}
  }

  /// Trigger real-time audible dispatch alert + haptic for new freight offers / tests
  Future<void> triggerDispatchAlert({
    String? spokenMessage,
    bool forceTest = false,
  }) async {
    final now = DateTime.now();
    if (!forceTest && now.difference(_lastChimeTime).inSeconds < 4) {
      return;
    }
    _lastChimeTime = now;

    if (vibrationAlerts.value) {
      try {
        await HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 120));
        await HapticFeedback.vibrate();
      } catch (_) {}
    }

    if (loudDispatchAlerts.value) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}

      if (spokenMessage != null && spokenMessage.trim().isNotEmpty) {
        try {
          await _ensureTtsReady();
          await _alertTts.stop();
          await _alertTts.speak(spokenMessage);
        } catch (_) {}
      }
    }
  }

  /// Trigger real-time incoming trip chat alert respecting `chatSoundAlerts` & `vibrationAlerts`
  Future<void> triggerIncomingChatAlert() async {
    final now = DateTime.now();
    if (now.difference(_lastChatAlertTime).inMilliseconds < 1200) return;
    _lastChatAlertTime = now;

    if (chatSoundAlerts.value) {
      try {
        await SystemSound.play(SystemSoundType.click);
      } catch (_) {}
    }
    if (vibrationAlerts.value) {
      try {
        await HapticFeedback.lightImpact();
      } catch (_) {}
    }
  }
}
