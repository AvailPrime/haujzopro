import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';
import '../../features/shop/controllers/active_jobs_controller.dart';
import '../../features/shop/controllers/driver/driver_dashboard_controller.dart';
import '../../features/shop/models/booking_model.dart';
import '../../features/shop/models/notification_model.dart';
import '../../features/shop/screens/active_jobs/active_job_detail_screen.dart';
import '../../features/shop/screens/active_jobs/active_jobs_screen.dart';
import '../../features/shop/screens/chat/trip_chat_screen.dart';
import '../../features/shop/screens/driver_dashboard/driver_navigation_menu.dart';
import '../../features/shop/screens/earnings/driver_earnings_screen.dart';
import '../../features/shop/screens/notifications/driver_notifications_screen.dart';
import '../../routes/routes.dart';
import '../../utils/constants/colors.dart';
import '../../utils/constants/image_strings.dart';
import '../repositories/authentication/authentication_repository.dart';
import '../repositories/bookings/booking_repository.dart';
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

  /// Tracks the booking ID of any currently open TripChatScreen to avoid duplicate routes/banners
  String? activeChatBookingId;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  StreamSubscription<String>? _onTokenRefreshSub;
  StreamSubscription<User?>? _authSub;
  bool _initialized = false;
  bool _isNavigatingFromNotification = false;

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

    // Re-sync token whenever auth state changes (skip while signup is still writing initial docs)
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        if (Get.isRegistered<AuthenticationRepository>() &&
            AuthenticationRepository.instance.isSigningUp) {
          return;
        }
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
        final targetId = _extractTargetIdFromData(message.data);

        // Avoid redundant banner if driver is already viewing this exact trip chat
        if ((type.toLowerCase() == 'chat' || type.toLowerCase() == 'message') &&
            targetId != null &&
            targetId == activeChatBookingId) {
          return;
        }

        notifyDriverAlert(
          title: title,
          message: body,
          type: type,
          targetId: targetId,
          tag: message.messageId ?? targetId,
        );
      });

      // Background notification click handler
      _onMessageOpenedSub =
          FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        _handleRemoteMessageTap(message);
      });

      // Terminated-app notification click handler
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        Future.delayed(const Duration(milliseconds: 900), () {
          _handleRemoteMessageTap(initialMessage);
        });
      }

      // Token refresh listener
      _onTokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        fcmToken.value = newToken;
        if (Get.isRegistered<AuthenticationRepository>() &&
            AuthenticationRepository.instance.isSigningUp) {
          return;
        }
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

  String? _extractTargetIdFromData(Map<String, dynamic> data) {
    final raw = data['targetId'] ??
        data['bookingId'] ??
        data['tripId'] ??
        data['chatId'];
    final cleaned = raw?.toString().trim();
    return (cleaned != null && cleaned.isNotEmpty) ? cleaned : null;
  }

  void _handleRemoteMessageTap(RemoteMessage message) {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Notification';
    final body = message.notification?.body ??
        message.data['message']?.toString() ??
        message.data['body']?.toString() ??
        '';
    final type = message.data['type']?.toString() ?? 'system';
    final targetId = _extractTargetIdFromData(message.data);

    handleNotificationTap(
      type: type,
      targetId: targetId,
      title: title,
      message: body,
      timestamp: message.sentTime ?? DateTime.now(),
      fallbackToNotificationsScreen: true,
    );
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

  /// Public helper to sync the current user's FCM token once signup docs are created.
  Future<void> syncCurrentUserToken() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      await _syncFcmToken(uid);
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
    final tokenPayload = <String, dynamic>{
      'fcmToken': token,
      'lastUpdated': FieldValue.serverTimestamp(),
    };

    try {
      final driverRef = FirebaseFirestore.instance.collection('drivers').doc(uid);
      final snap = await driverRef.get();
      if (snap.exists && snap.data() != null) {
        // Use update() without touching immutable 'id' or admin-managed fields
        await driverRef.update(tokenPayload);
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
        await userRef.update(tokenPayload);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NOTIF SERVICE] Failed saving fcmToken to Users/$uid: $e');
      }
    }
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
    String? targetId,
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
        targetId: targetId,
      );
    }

    if (kIsWeb && showBrowserNotification) {
      web_bridge.showWebBrowserNotification(
        title: title,
        body: message,
        iconUrl: 'icons/Icon-192.png',
        badgeUrl: 'icons/Icon-192.png',
        tag: tag ?? 'haujzo-$type',
        onClick: () => handleNotificationTap(
          type: type,
          targetId: targetId,
          title: title,
          message: message,
          fallbackToNotificationsScreen: true,
        ),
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
    String? targetId,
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
      case 'message':
        accentColor = Colors.purple;
        break;
      case 'job':
      case 'freight':
      case 'booking':
      case 'order':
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
      onTap: (_) {
        if (Get.isSnackbarOpen) {
          Get.closeCurrentSnackbar();
        }
        handleNotificationTap(
          type: type,
          targetId: targetId,
          title: title,
          message: message,
          fallbackToNotificationsScreen: true,
        );
      },
    );
  }

  /// Centralized notification tap handler used by the Notifications screen,
  /// in-app banners, web browser notifications, and FCM push clicks.
  Future<void> handleNotificationModelTap(NotificationModel item) {
    return handleNotificationTap(
      type: item.type,
      targetId: item.targetId,
      title: item.title,
      message: item.message,
      timestamp: item.timestamp,
      fallbackToNotificationsScreen: false,
    );
  }

  Future<void> handleNotificationTap({
    required String type,
    String? targetId,
    required String title,
    required String message,
    DateTime? timestamp,
    bool fallbackToNotificationsScreen = false,
  }) async {
    if (_isNavigatingFromNotification) return;
    _isNavigatingFromNotification = true;

    try {
      final normalizedType = type.toLowerCase().trim();
      final cleanTargetId = targetId?.trim() ?? '';

      // 1. CHAT / MESSAGE NOTIFICATIONS -> Open chat ONLY when booking is active & assigned to this driver
      if (normalizedType == 'chat' || normalizedType == 'message') {
        await _handleChatNotificationTap(cleanTargetId);
        return;
      }

      // 2. JOB / FREIGHT / BOOKING / GEOFENCE / CASH SETTLEMENT NOTIFICATIONS -> Open trip details or focus open load on map
      if (normalizedType == 'job' ||
          normalizedType == 'freight' ||
          normalizedType == 'booking' ||
          normalizedType == 'booking_paid' ||
          normalizedType == 'cash_payment_reported' ||
          normalizedType == 'cash_payment_confirmed' ||
          normalizedType == 'cash_payment_disputed' ||
          normalizedType == 'order' ||
          normalizedType == 'geofence' ||
          normalizedType == 'location') {
        await _handleJobNotificationTap(cleanTargetId);
        return;
      }

      // 3. EARNINGS / PAYMENT NOTIFICATIONS -> Open trip receipt (earnings) or Earnings & Wallet screen
      if (normalizedType == 'earnings' || normalizedType == 'payment') {
        await _handleEarningsOrPaymentNotificationTap(
          normalizedType,
          cleanTargetId,
          title: title,
          message: message,
          timestamp: timestamp,
        );
        return;
      }

      // 4. SYSTEM / GENERAL / SECURITY / PROMOTION NOTIFICATIONS
      if (fallbackToNotificationsScreen &&
          Get.currentRoute != '/DriverNotificationsScreen') {
        _openNotificationsScreen();
        return;
      }

      _showNotificationDetailSheet(
        title: title,
        message: message,
        type: normalizedType,
        timestamp: timestamp ?? DateTime.now(),
      );
    } finally {
      _isNavigatingFromNotification = false;
    }
  }

  Future<void> _handleChatNotificationTap(String targetId) async {
    final bookingRepo = _ensureBookingRepository();

    if (targetId.isEmpty) {
      final activeController = _ensureActiveJobsController();
      if (activeController.activeBookings.length == 1) {
        final onlyActive = activeController.activeBookings.first;
        if (onlyActive.isChatActive) {
          _openTripChat(onlyActive);
          return;
        }
      } else if (activeController.activeBookings.length > 1) {
        Get.to(() => const ActiveJobsScreen());
        return;
      }
      _showChatClosedSnackbar(
        title: 'Chat Unavailable',
        message: 'There is no active booking tied to this message.',
      );
      return;
    }

    final booking = await _resolveBooking(targetId);

    if (booking == null) {
      _showChatClosedSnackbar(
        title: 'Chat Closed',
        message:
            'This booking was cancelled or is no longer assigned to you, so chat is unavailable.',
      );
      return;
    }

    final isAssigned = bookingRepo.isCurrentDriverAssignedToBooking(booking);

    // Strictly allow chat ONLY while the booking is active AND still assigned to this driver
    if (booking.isChatActive && isAssigned) {
      _openTripChat(booking);
      return;
    }

    if (booking.isCompletedStatus) {
      _showChatClosedSnackbar(
        title: 'Chat Closed',
        message:
            'This trip is completed. Messaging is disabled now that the booking has ended.',
        actionLabel: 'View Trip',
        onAction: () => _openJobDetail(booking),
      );
      return;
    }

    final canInspectCancelledRecord =
        booking.isCancelledStatus || booking.id.startsWith('cx_') || isAssigned;

    _showChatClosedSnackbar(
      title: 'Chat Closed',
      message:
          'This booking was cancelled or released. You are no longer tied to this trip to chat.',
      actionLabel: canInspectCancelledRecord ? 'View Details' : null,
      onAction: canInspectCancelledRecord ? () => _openJobDetail(booking) : null,
    );
  }

  Future<void> _handleJobNotificationTap(String targetId) async {
    if (targetId.isEmpty) {
      Get.to(() => const ActiveJobsScreen());
      return;
    }

    final bookingRepo = _ensureBookingRepository();
    final booking = await _resolveBooking(targetId);

    if (booking == null) {
      _showInfoSnackbar(
        title: 'Freight Load Unavailable',
        message: 'This freight job is no longer available or was reassigned.',
      );
      return;
    }

    final isAssigned = bookingRepo.isCurrentDriverAssignedToBooking(booking);

    // Available open marketplace load -> jump to Live Map and highlight it
    if (booking.isOpenMarketplaceStatus && !isAssigned) {
      final isCompanyDriver = GetStorage().read('is_company_driver') == true;
      if (isCompanyDriver) {
        _showInfoSnackbar(
          title: 'Fleet Managed Load',
          message: 'Marketplace loads are dispatched by your fleet company.',
        );
        return;
      }

      if (Get.isRegistered<DriverNavigationMenuController>()) {
        DriverNavigationMenuController.instance.selectedIndex.value = 0;
      }
      if (Get.currentRoute == '/DriverNotificationsScreen') {
        Get.back();
      }
      if (Get.isRegistered<DriverDashboardController>()) {
        DriverDashboardController.instance.selectBookingAndDrawRoadRoute(booking);
      }
      return;
    }

    // Active, completed, or cancelled booking belonging to this driver -> open trip details
    if (isAssigned || booking.isCancelledStatus || booking.id.startsWith('cx_')) {
      _openJobDetail(booking);
      return;
    }

    _showInfoSnackbar(
      title: 'Freight Job Unavailable',
      message: 'This booking is no longer assigned to your account.',
    );
  }

  Future<void> _handleEarningsOrPaymentNotificationTap(
    String type,
    String targetId, {
    required String title,
    required String message,
    DateTime? timestamp,
  }) async {
    if (type == 'earnings' && targetId.isNotEmpty) {
      final booking = await _resolveBooking(targetId);
      if (booking != null) {
        _openJobDetail(booking);
        return;
      }
    }

    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    if (isCompanyDriver) {
      _showNotificationDetailSheet(
        title: title,
        message: message,
        type: type,
        timestamp: timestamp ?? DateTime.now(),
      );
      return;
    }

    Get.to(() => const DriverEarningsScreen());
  }

  BookingRepository _ensureBookingRepository() {
    return Get.isRegistered<BookingRepository>()
        ? Get.find<BookingRepository>()
        : Get.put(BookingRepository());
  }

  ActiveJobsController _ensureActiveJobsController() {
    return Get.isRegistered<ActiveJobsController>()
        ? Get.find<ActiveJobsController>()
        : Get.put(ActiveJobsController());
  }

  /// Resolves a booking by checking in-memory active/completed/cancelled/available lists first,
  /// then falling back to Firestore lookup (handling permission-denied cleanly).
  Future<BookingModel?> _resolveBooking(String targetId) async {
    final cleanId = targetId.trim();
    if (cleanId.isEmpty) return null;

    bool matches(BookingModel b) {
      return b.id == cleanId ||
          (b.bookingId.isNotEmpty && b.bookingId == cleanId) ||
          b.id.startsWith('cx_${cleanId}_');
    }

    // 1. Check ActiveJobsController lists (active -> completed -> cancelled)
    if (Get.isRegistered<ActiveJobsController>()) {
      final jobsCtrl = Get.find<ActiveJobsController>();
      for (final b in jobsCtrl.activeBookings) {
        if (matches(b)) return b;
      }
      for (final b in jobsCtrl.completedBookings) {
        if (matches(b)) return b;
      }
      for (final b in jobsCtrl.cancelledBookings) {
        if (matches(b)) return b;
      }
    }

    // 2. Check DriverDashboardController lists (activeTasks -> availableBookings)
    if (Get.isRegistered<DriverDashboardController>()) {
      final dashCtrl = Get.find<DriverDashboardController>();
      for (final b in dashCtrl.activeTasks) {
        if (matches(b)) return b;
      }
      for (final b in dashCtrl.availableBookings) {
        if (matches(b)) return b;
      }
    }

    // 3. Fallback to Firestore lookup (global booking doc -> driver's cancelled_trips)
    final repo = _ensureBookingRepository();
    return repo.resolveBookingByTargetId(cleanId);
  }

  void _openTripChat(BookingModel booking) {
    if (activeChatBookingId == booking.id) return;
    _ensureActiveJobsController();
    Get.to(() => TripChatScreen(booking: booking));
  }

  void _openJobDetail(BookingModel booking) {
    _ensureActiveJobsController();
    Get.to(() => ActiveJobDetailScreen(booking: booking));
  }

  void _showChatClosedSnackbar({
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (Get.context == null) return;
    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: const Color(0xFF0F172A),
      colorText: Colors.white,
      borderRadius: 14,
      margin: const EdgeInsets.all(14),
      duration: const Duration(seconds: 4),
      icon: const Icon(Iconsax.lock, color: AvailColors.primary, size: 22),
      mainButton: (actionLabel != null && onAction != null)
          ? TextButton(
              onPressed: () {
                if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
                onAction();
              },
              child: Text(
                actionLabel,
                style: const TextStyle(
                  color: AvailColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : null,
    );
  }

  void _showInfoSnackbar({
    required String title,
    required String message,
  }) {
    if (Get.context == null) return;
    Get.snackbar(
      title,
      message,
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: const Color(0xFF0F172A),
      colorText: Colors.white,
      borderRadius: 14,
      margin: const EdgeInsets.all(14),
      duration: const Duration(seconds: 3),
      icon: const Icon(Iconsax.info_circle, color: AvailColors.primary, size: 22),
    );
  }

  void _showNotificationDetailSheet({
    required String title,
    required String message,
    required String type,
    required DateTime timestamp,
  }) {
    final context = Get.context;
    if (context == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lowerCombined = '${title.toLowerCase()} ${message.toLowerCase()}';
    final isVerificationRelated = lowerCombined.contains('verif') ||
        lowerCombined.contains('kyc') ||
        lowerCombined.contains('kyb') ||
        lowerCombined.contains('document');

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade100,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AvailColors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Image.asset(
                      AvailImages.appLogo,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Iconsax.notification_bing,
                        color: AvailColors.primary,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat('dd MMM yyyy • hh:mm a').format(timestamp),
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Text(
                  message.isNotEmpty ? message : 'No additional details.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: isDark ? Colors.grey.shade200 : const Color(0xFF334155),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  if (isVerificationRelated) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          Get.toNamed(AvailRoutes.verification);
                        },
                        icon: const Icon(Iconsax.verify, size: 16, color: Colors.black),
                        label: const Text(
                          'View Verification',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AvailColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(
                          color: isDark ? const Color(0xFF475569) : Colors.grey.shade300,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Close',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openNotificationsScreen() {
    if (Get.currentRoute != '/DriverNotificationsScreen') {
      Get.to(() => const DriverNotificationsScreen());
    }
  }
}
