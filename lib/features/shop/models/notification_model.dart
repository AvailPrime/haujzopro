import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationModel {
  String id;
  String title;
  String message;
  String type; // 'job', 'payment', 'chat', 'system', 'geofence'
  DateTime timestamp;
  bool isRead;
  String? targetId; // Associated Booking ID or Chat Session ID for direct navigation

  NotificationModel({
    required this.id,
    required this.title,
    required this.message,
    this.type = 'system',
    required this.timestamp,
    this.isRead = false,
    this.targetId,
  });

  static NotificationModel empty() => NotificationModel(
        id: '',
        title: '',
        message: '',
        timestamp: DateTime.now(),
      );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'message': message,
      'type': type,
      'timestamp': timestamp.toIso8601String(),
      'isRead': isRead,
      'targetId': targetId,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  factory NotificationModel.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> document) {
    if (document.data() == null) {
      return NotificationModel.empty();
    }
    return NotificationModel.fromMap(document.data()!, document.id);
  }

  factory NotificationModel.fromMap(Map<String, dynamic> data, [String? docId]) {
    DateTime parseTime(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final id = docId ?? data['id']?.toString() ?? '';

    final rawTarget = data['targetId'] ??
        data['bookingId'] ??
        data['tripId'] ??
        data['chatId'];
    final targetId = rawTarget?.toString().trim();

    return NotificationModel(
      id: id,
      title: data['title']?.toString() ?? 'Notification',
      message: data['message']?.toString() ?? data['body']?.toString() ?? '',
      type: data['type']?.toString().toLowerCase() ?? 'system',
      timestamp: parseTime(data['timestamp'] ?? data['createdAt'] ?? data['date']),
      isRead: data['isRead'] == true || data['read'] == true,
      targetId: (targetId != null && targetId.isNotEmpty) ? targetId : null,
    );
  }
}
