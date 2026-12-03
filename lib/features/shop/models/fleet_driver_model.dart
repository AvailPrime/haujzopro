import 'package:cloud_firestore/cloud_firestore.dart';

class FleetDriverModel {
  final String id;
  final String companyId;
  String fullName;
  String phoneNumber;
  String licenseNumber;
  String licenseClass;
  String status; // 'available', 'on_trip', 'off_duty'
  String pin; // 4-6 digit passcode for driver mobile app login
  String? assignedTruckId;
  String? assignedTruckPlate;
  String? currentBookingId;
  double rating;
  int completedTrips;
  String profilePicture;
  DateTime? createdAt;

  FleetDriverModel({
    required this.id,
    required this.companyId,
    required this.fullName,
    required this.phoneNumber,
    this.licenseNumber = '',
    this.licenseClass = 'Class C - Heavy Goods (Rigid)',
    this.status = 'available',
    this.pin = '123456',
    this.assignedTruckId,
    this.assignedTruckPlate,
    this.currentBookingId,
    this.rating = 5.0,
    this.completedTrips = 0,
    this.profilePicture = '',
    this.createdAt,
  });

  bool get isAvailable => status.toLowerCase() == 'available';
  bool get isOnTrip => status.toLowerCase() == 'on_trip';
  bool get isOffDuty => status.toLowerCase() == 'off_duty';

  Map<String, dynamic> toJson() => {
        'id': id,
        'companyId': companyId,
        'fullName': fullName,
        'phoneNumber': phoneNumber,
        'licenseNumber': licenseNumber,
        'licenseClass': licenseClass,
        'status': status,
        'pin': pin,
        'assignedTruckId': assignedTruckId,
        'assignedTruckPlate': assignedTruckPlate,
        'currentBookingId': currentBookingId,
        'rating': rating,
        'completedTrips': completedTrips,
        'profilePicture': profilePicture,
        'createdAt': createdAt != null ? Timestamp.fromDate(createdAt!) : FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  /// Partial update map that omits immutable fields (`id`, `companyId`, `createdAt`)
  /// so Firestore security rules (`areImmutableFieldsUnchanged`) never reject edits
  /// due to Timestamp nanosecond-to-microsecond rounding.
  Map<String, dynamic> toUpdateJson() => {
        'fullName': fullName,
        'phoneNumber': phoneNumber,
        'licenseNumber': licenseNumber,
        'licenseClass': licenseClass,
        'status': status,
        'pin': pin,
        'assignedTruckId': assignedTruckId,
        'assignedTruckPlate': assignedTruckPlate,
        'currentBookingId': currentBookingId,
        'rating': rating,
        'completedTrips': completedTrips,
        'profilePicture': profilePicture,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory FleetDriverModel.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return FleetDriverModel.fromMap(data, doc.id);
  }

  factory FleetDriverModel.fromMap(Map<String, dynamic> data, String docId) {
    DateTime? parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val);
      return null;
    }

    return FleetDriverModel(
      id: docId,
      companyId: (data['companyId'] ?? '').toString(),
      fullName: (data['fullName'] ?? data['name'] ?? 'Driver').toString(),
      phoneNumber: (data['phoneNumber'] ?? data['phone'] ?? '').toString(),
      licenseNumber: (data['licenseNumber'] ?? '').toString(),
      licenseClass: (data['licenseClass'] ?? 'Class C - Heavy Goods (Rigid)').toString(),
      status: (data['status'] ?? 'available').toString(),
      pin: (data['pin'] ?? data['accessPin'] ?? '123456').toString(),
      assignedTruckId: data['assignedTruckId']?.toString(),
      assignedTruckPlate: data['assignedTruckPlate']?.toString(),
      currentBookingId: data['currentBookingId']?.toString(),
      rating: (data['rating'] as num?)?.toDouble() ?? 5.0,
      completedTrips: (data['completedTrips'] as num?)?.toInt() ?? 0,
      profilePicture: (data['profilePicture'] ?? data['ProfilePicture'] ?? data['driverImage'] ?? '').toString(),
      createdAt: parseDate(data['createdAt']),
    );
  }
}
