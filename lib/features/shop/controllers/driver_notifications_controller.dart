import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../../data/repositories/notifications/notification_repository.dart';
import '../../../data/services/driver_preferences_service.dart';
import '../../../data/services/notification_service.dart';
import '../models/notification_model.dart';

class DriverNotificationsController extends GetxController {
  static DriverNotificationsController get instance => Get.find();

  final RxList<NotificationModel> notifications = <NotificationModel>[].obs;
  final RxBool isLoading = true.obs;
  final RxInt unreadCount = 0.obs;

  StreamSubscription? _notificationsSubscription;
  StreamSubscription<User?>? _authSubscription;
  final Set<String> _knownNotificationIds = {};
  final GetStorage _storage = GetStorage();
  bool _hasLoadedInitialSnapshot = false;
  bool _hasSeededWelcome = false;

  @override
  void onInit() {
    super.onInit();
    if (FirebaseAuth.instance.currentUser != null) {
      fetchNotifications();
    } else {
      isLoading.value = false;
    }
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        resetOnLogout();
      } else {
        fetchNotifications();
      }
    });
  }

  @override
  void onClose() {
    _notificationsSubscription?.cancel();
    _notificationsSubscription = null;
    _authSubscription?.cancel();
    super.onClose();
  }

  /// Cancels notification stream and clears user-scoped notifications before sign-out.
  void resetOnLogout() {
    _notificationsSubscription?.cancel();
    _notificationsSubscription = null;
    _knownNotificationIds.clear();
    _hasLoadedInitialSnapshot = false;
    _hasSeededWelcome = false;
    notifications.clear();
    unreadCount.value = 0;
    isLoading.value = false;
    try {
      NotificationService.instance.updateUnreadBadge(0);
    } catch (_) {}
  }

  void fetchNotifications() {
    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      isLoading.value = false;
      return;
    }

    isLoading.value = true;
    _hasLoadedInitialSnapshot = false;
    _knownNotificationIds.clear();

    final repo = Get.isRegistered<NotificationRepository>() ? Get.find<NotificationRepository>() : Get.put(NotificationRepository());

    _notificationsSubscription?.cancel();
    _notificationsSubscription = repo.getDriverNotificationsStream().listen(
      (list) {
        final seedKey = 'welcome_notif_seeded_$uid';
        if (list.isEmpty && !_hasSeededWelcome && _storage.read(seedKey) != true) {
          _hasSeededWelcome = true;
          _storage.write(seedKey, true);
          // Seed an initial real welcome notification in Firestore for brand-new drivers
          repo.sendNotification(
            driverId: uid,
            title: 'Welcome to Haujzo Pro Freight Network 🚚',
            message: 'Your driver account is verified and ready to accept freight orders in your area.',
            type: 'system',
          );
        } else {
          final incomingIds = list.map((n) => n.id).where((id) => id.isNotEmpty).toSet();
          if (!_hasLoadedInitialSnapshot) {
            _knownNotificationIds
              ..clear()
              ..addAll(incomingIds);
            _hasLoadedInitialSnapshot = true;
          } else {
            final newUnread = list.where((n) => !n.isRead && n.id.isNotEmpty && !_knownNotificationIds.contains(n.id)).toList();
            _knownNotificationIds
              ..clear()
              ..addAll(incomingIds);

            if (newUnread.isNotEmpty) {
              final prefs = DriverPreferencesService.instance;
              if (prefs.tripPushNotifications.value) {
                final latest = newUnread.first;
                // Avoid redundant top alert banner for driver's own immediate actions (already signaled via toast)
                // or when the driver is already viewing that exact trip's chat screen.
                final isSelfAction = latest.title.contains('Trip Confirmed') ||
                    latest.title.contains('Freight Job Released') ||
                    latest.title.contains('Job Accepted');
                final isCurrentlyInSameChat =
                    (latest.type.toLowerCase() == 'chat' ||
                        latest.type.toLowerCase() == 'message') &&
                    latest.targetId != null &&
                    latest.targetId == NotificationService.instance.activeChatBookingId;
                if (!isSelfAction && !isCurrentlyInSameChat) {
                  NotificationService.instance.notifyDriverAlert(
                    title: latest.title,
                    message: latest.message,
                    type: latest.type,
                    targetId: latest.targetId,
                    tag: latest.id,
                  );
                }
              }
            }
          }
        }

        notifications.value = list;
        _recalculateUnread();
        isLoading.value = false;
      },
      onError: (err) {
        if (kDebugMode) print('Error streaming notifications: $err');
        isLoading.value = false;
      },
    );
  }

  void _recalculateUnread() {
    unreadCount.value = notifications.where((n) => !n.isRead).length;
    NotificationService.instance.updateUnreadBadge(unreadCount.value);
  }

  Future<void> markAsRead(NotificationModel item) async {
    item.isRead = true;
    notifications.refresh();
    _recalculateUnread();

    if (item.id.isNotEmpty) {
      final repo = Get.isRegistered<NotificationRepository>() ? Get.find<NotificationRepository>() : Get.put(NotificationRepository());
      await repo.markAsRead(item.id);
    }
  }

  Future<void> deleteNotification(NotificationModel item) async {
    notifications.removeWhere((n) => n.id == item.id);
    notifications.refresh();
    _recalculateUnread();

    if (item.id.isNotEmpty) {
      final repo = Get.isRegistered<NotificationRepository>() ? Get.find<NotificationRepository>() : Get.put(NotificationRepository());
      await repo.deleteNotification(item.id);
    }
  }

  Future<void> markAllAsRead() async {
    for (var n in notifications) {
      n.isRead = true;
    }
    notifications.refresh();
    _recalculateUnread();

    final repo = Get.isRegistered<NotificationRepository>() ? Get.find<NotificationRepository>() : Get.put(NotificationRepository());
    await repo.markAllAsRead();
  }

  Future<void> clearAllNotifications() async {
    notifications.clear();
    _recalculateUnread();

    final repo = Get.isRegistered<NotificationRepository>() ? Get.find<NotificationRepository>() : Get.put(NotificationRepository());
    await repo.clearAllNotifications();
  }
}
