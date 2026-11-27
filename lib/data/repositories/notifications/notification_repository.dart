import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import '../../../features/shop/models/notification_model.dart';
import '../authentication/authentication_repository.dart';

class NotificationRepository extends GetxController {
  static NotificationRepository get instance => Get.find();

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Stream real notifications for logged-in driver from Firestore
  Stream<List<NotificationModel>> getDriverNotificationsStream() {
    final driverId = AuthenticationRepository.instance.authUser?.uid ?? Get.find<AuthenticationRepository>().authUser?.uid;
    if (driverId == null || driverId.isEmpty) return Stream.value([]);

    return _db
        .collection('drivers')
        .doc(driverId)
        .collection('notifications')
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) {
            try {
              return NotificationModel.fromSnapshot(doc);
            } catch (_) {
              return null;
            }
          })
          .whereType<NotificationModel>()
          .toList();

      // Sort newest first
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    });
  }

  /// Create and send a new notification to a driver's private notifications subcollection in Firestore
  Future<void> sendNotification({
    required String driverId,
    required String title,
    required String message,
    required String type,
    String? targetId,
  }) async {
    if (driverId.isEmpty) return;

    try {
      final docRef = _db.collection('drivers').doc(driverId).collection('notifications').doc();
      final notification = NotificationModel(
        id: docRef.id,
        title: title,
        message: message,
        type: type,
        timestamp: DateTime.now(),
        isRead: false,
        targetId: targetId,
      );

      await docRef.set(notification.toJson(), SetOptions(merge: true));
    } catch (e) {
      // Non-blocking log
    }
  }

  /// Mark a specific notification as read in Firestore
  Future<void> markAsRead(String notificationId) async {
    final driverId = AuthenticationRepository.instance.authUser?.uid;
    if (driverId == null || notificationId.isEmpty) return;

    try {
      await _db
          .collection('drivers')
          .doc(driverId)
          .collection('notifications')
          .doc(notificationId)
          .set({'isRead': true}, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Delete a single notification document from Firestore
  Future<void> deleteNotification(String notificationId) async {
    final driverId = AuthenticationRepository.instance.authUser?.uid;
    if (driverId == null || notificationId.isEmpty) return;

    try {
      await _db
          .collection('drivers')
          .doc(driverId)
          .collection('notifications')
          .doc(notificationId)
          .delete();
    } catch (_) {}
  }

  /// Batch mark all unread notifications as read in Firestore
  Future<void> markAllAsRead() async {
    final driverId = AuthenticationRepository.instance.authUser?.uid;
    if (driverId == null) return;

    try {
      final snapshot = await _db
          .collection('drivers')
          .doc(driverId)
          .collection('notifications')
          .where('isRead', isEqualTo: false)
          .get();

      final batch = _db.batch();
      for (var doc in snapshot.docs) {
        batch.set(doc.reference, {'isRead': true}, SetOptions(merge: true));
      }
      await batch.commit();
    } catch (_) {}
  }

  /// Clear all notifications for the driver in Firestore
  Future<void> clearAllNotifications() async {
    final driverId = AuthenticationRepository.instance.authUser?.uid;
    if (driverId == null) return;

    try {
      final snapshot = await _db.collection('drivers').doc(driverId).collection('notifications').get();
      final batch = _db.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {}
  }
}
