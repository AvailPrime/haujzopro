import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../features/shop/screens/notifications/driver_notifications_screen.dart';
import '../../utils/constants/colors.dart';
import '../../utils/constants/image_strings.dart';
import 'driver_preferences_service.dart';
import 'web_notification_bridge_stub.dart'
    if (dart.library.js_interop) 'web_notification_bridge_web.dart' as web_bridge;

class NotificationService extends GetxService {
  static NotificationService get instance =>
      Get.isRegistered<NotificationService>()
          ? Get.find<NotificationService>()
          : Get.put(NotificationService(), permanent: true);

  /// Optional Web Push VAPID key from Firebase Console > Project Settings > Cloud Messaging > Web Push certificates
  static const String webVapidKey = '';

  final RxString webPermissionStatus = 'default'.obs;
  final RxString fcmToken = ''.obs;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  StreamSubscription<String>? _onTokenRefreshSub;
  StreamSubscription<User?>? _authSub;
  bool _initialized = false;

  @override
  void onInit() {
    super.onInit();
    _initNotifications();
  }

  @override
  void onClose() {
    _onMessageSub?.cancel();
    _onMessageOpenedSub?.cancel();
    _onTokenRefreshSub?.cancel();
    _authSub?.cancel();
    super.onClose();
  }

  Future<void> _initNotifications() async {
    if (_initialized) return;
    _initialized = true;

    if (kIsWeb) {
      await refreshWebPermissionStatus();
      await web_bridge.registerWebMessagingServiceWorker();
    }

    // Re-sync token whenever auth state changes
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _syncFcmToken(user.uid);
      }
    });

    try {
      final messaging = FirebaseMessaging.instance;

      // Foreground FCM message handler (Web & Mobile)
      _onMessageSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final title = message.notification?.title ??
            message.data['title']?.toString() ??
            'Haujzo Pro';
        final body = message.notification?.body ??
            message.data['message']?.toString() ??
            message.data['body']?.toString() ??
            'You have a new freight dispatch update.';
        final type = message.data['type']?.toString() ?? 'system';

        notifyDriverAlert(
          title: title,
          message: body,
          type: type,
          tag: message.messageId ?? message.data['bookingId']?.toString(),
        );
      });

      // Background/Terminated notification click handler
      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        _openNotificationsScreen();
      });

      // Token refresh listener
      _onTokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        fcmToken.value = newToken;
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.isNotEmpty) {
          _saveTokenToFirestore(uid, newToken);
        }
      });

      // Attempt token sync if user is already signed in
      final currentUid = FirebaseAuth.instance.currentUser?.uid;
      if (currentUid != null && currentUid.isNotEmpty) {
        await _syncFcmToken(currentUid);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NOTIF SERVICE] Non-fatal FCM setup notice: $e');
      }
    }
  }

  Future<String> refreshWebPermissionStatus() async {
    if (!kIsWeb) return 'granted';
    final status = await web_bridge.getWebNotificationPermission();
    webPermissionStatus.value = status;
    return status;
  }

  Future<String> requestNotificationPermission() async {
    if (kIsWeb) {
      final status = await web_bridge.requestWebNotificationPermission();
      webPermissionStatus.value = status;
      if (status == 'granted') {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.isNotEmpty) {
          await _syncFcmToken(uid);
        }
      }
      return status;
    }

    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      if (granted) {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid != null && uid.isNotEmpty) {
          await _syncFcmToken(uid);
        }
      }
      return granted ? 'granted' : 'denied';
    } catch (_) {
      return 'denied';
    }
  }

  Future<void> _syncFcmToken(String uid) async {
    try {
      if (kIsWeb) {
        final perm = await refreshWebPermissionStatus();
        if (perm != 'granted' || webVapidKey.isEmpty) {
          return;
        }
      }

      final token = await FirebaseMessaging.instance.getToken(
        vapidKey: kIsWeb && webVapidKey.isNotEmpty ? webVapidKey : null,
      );
      if (token != null && token.isNotEmpty) {
        fcmToken.value = token;
        await _saveTokenToFirestore(uid, token);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NOTIF SERVICE] FCM token sync skipped: $e');
      }
    }
  }

  Future<void> _saveTokenToFirestore(String uid, String token) async {
    try {
      final driverRef = FirebaseFirestore.instance.collection('drivers').doc(uid);
      final snap = await driverRef.get();
      if (snap.exists && snap.data() != null) {
        final data = snap.data()!;
        final isBiz = (data['accountType'] ?? '').toString().toLowerCase() == 'business';
        await driverRef.set(
          {
            'id': uid,
            if (data['role'] == null || data['role'].toString().isEmpty)
              'role': isBiz ? 'business_driver' : 'driver',
            if (data['accountType'] == null || data['accountType'].toString().isEmpty)
              'accountType': 'individual',
            if (data['status'] == null || data['status'].toString().isEmpty)
              'status': 'offline',
            'fcmToken': token,
            'lastUpdated': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NOTIF SERVICE] Failed saving fcmToken to drivers/$uid: $e');
      }
    }

    try {
      final userRef = FirebaseFirestore.instance.collection('Users').doc(uid);
      final userSnap = await userRef.get();
      if (userSnap.exists) {
        await userRef.update({
          'fcmToken': token,
          'lastUpdated': FieldValue.serverTimestamp(),
        });
      }
    } catch (_) {}
  }

  /// Updates browser tab title badge `(N) Haujzo Pro` on Web
  void updateUnreadBadge(int unreadCount) {
    if (!kIsWeb) return;
    web_bridge.updateWebDocumentTitle(unreadCount);
  }

  /// Displays both a branded in-app banner (with Haujzo Pro logo) and,
  /// on Web, a native Browser Notification (with Haujzo Pro logo) when permitted.
  void notifyDriverAlert({
    required String title,
    required String message,
    String type = 'system',
    String? tag,
    bool showInAppBanner = true,
    bool showBrowserNotification = true,
  }) {
    final prefs = DriverPreferencesService.instance;
    if (!prefs.tripPushNotifications.value) return;

    prefs.triggerHaptic();

    if (showInAppBanner) {
      showBrandedBanner(
        title: title,
        message: message,
        type: type,
      );
    }

    if (kIsWeb && showBrowserNotification) {
      web_bridge.showWebBrowserNotification(
        title: title,
        body: message,
        iconUrl: 'icons/Icon-192.png',
        badgeUrl: 'icons/Icon-192.png',
        tag: tag ?? 'haujzo-$type',
        onClick: _openNotificationsScreen,
      );
    }
  }

  /// Sends a test browser notification with the Haujzo Pro logo on Web
  bool sendWebTestNotification({
    String title = 'Haujzo Pro Dispatch Alert',
    String body = 'Browser notifications & Haujzo Pro logo alerts are active!',
  }) {
    if (!kIsWeb) return false;
    return web_bridge.showWebBrowserNotification(
      title: title,
      body: body,
      iconUrl: 'icons/Icon-192.png',
      badgeUrl: 'icons/Icon-192.png',
      tag: 'haujzo-test-${DateTime.now().millisecondsSinceEpoch}',
      onClick: _openNotificationsScreen,
    );
  }

  /// Branded top banner inside the app featuring the Haujzo Pro logo
  void showBrandedBanner({
    required String title,
    required String message,
    String type = 'system',
  }) {
    if (Get.context == null) return;

    Color accentColor = AvailColors.primary;
    switch (type.toLowerCase()) {
      case 'payment':
      case 'earnings':
        accentColor = AvailColors.success;
        break;
      case 'geofence':
      case 'location':
        accentColor = AvailColors.warning;
        break;
      case 'chat':
        accentColor = Colors.purple;
        break;
      case 'job':
      case 'freight':
        accentColor = AvailColors.primary;
        break;
      default:
        accentColor = AvailColors.secondary;
    }

    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.TOP,
      backgroundColor: AvailColors.secondary,
      colorText: Colors.white,
      borderRadius: 14,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      maxWidth: 460,
      duration: const Duration(seconds: 4),
      borderColor: accentColor.withValues(alpha: 0.65),
      borderWidth: 1.5,
      icon: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Image.asset(
            AvailImages.appLogo,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.notifications_active_rounded,
              color: accentColor,
              size: 18,
            ),
          ),
        ),
      ),
      onTap: (_) => _openNotificationsScreen(),
    );
  }

  void _openNotificationsScreen() {
    if (Get.currentRoute != '/DriverNotificationsScreen') {
      Get.to(() => const DriverNotificationsScreen());
    }
  }
}
