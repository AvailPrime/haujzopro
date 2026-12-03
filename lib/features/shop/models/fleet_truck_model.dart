import 'package:cloud_firestore/cloud_firestore.dart';

class FleetTruckModel {
  final String id;
  final String companyId;
  String truckName; // e.g. 'Truck #1 - Mercedes Actros'
  String licensePlate; // e.g. 'GW-4920-24'
  String truckType; // 'flatbed', 'container', 'box_truck', 'tipper', 'heavy_rigid', 'van', 'tanker'
  String truckModel; // e.g. 'Mercedes-Benz Actros 3340'
  String capacity; // e.g. '30 Tons', '40ft Container'
  String status; // 'available', 'on_trip', 'maintenance'
  String? assignedDriverId;
  String? assignedDriverName;
  String? assignedDriverPhone;
  String? currentBookingId;
  DateTime? createdAt;

  FleetTruckModel({
    required this.id,
    required this.companyId,
    required this.truckName,
    required this.licensePlate,
    this.truckType = 'flatbed',
    this.truckModel = '',
    this.capacity = '30 Tons',
    this.status = 'available',
    this.assignedDriverId,
    this.assignedDriverName,
    this.assignedDriverPhone,
    this.currentBookingId,
    this.createdAt,
  });

  bool get isAvailable => status.toLowerCase() == 'available';
  bool get isOnTrip => status.toLowerCase() == 'on_trip';
  bool get isInMaintenance => status.toLowerCase() == 'maintenance';

  Map<String, dynamic> toJson() => {
        'id': id,
        'companyId': companyId,
        'truckName': truckName,
        'licensePlate': licensePlate,
        'truckType': truckType,
        'truckModel': truckModel,
        'capacity': capacity,
        'status': status,
        'assignedDriverId': assignedDriverId,
        'assignedDriverName': assignedDriverName,
        'assignedDriverPhone': assignedDriverPhone,
        'currentBookingId': currentBookingId,
        'createdAt': createdAt != null ? Timestamp.fromDate(createdAt!) : FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  /// Partial update map that omits immutable fields (`id`, `companyId`, `createdAt`)
  /// so Firestore security rules (`areImmutableFieldsUnchanged`) never reject edits
  /// due to Timestamp nanosecond-to-microsecond rounding.
  Map<String, dynamic> toUpdateJson() => {
        'truckName': truckName,
        'licensePlate': licensePlate,
        'truckType': truckType,
        'truckModel': truckModel,
        'capacity': capacity,
        'status': status,
        'assignedDriverId': assignedDriverId,
        'assignedDriverName': assignedDriverName,
        'assignedDriverPhone': assignedDriverPhone,
        'currentBookingId': currentBookingId,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  factory FleetTruckModel.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return FleetTruckModel.fromMap(data, doc.id);
  }

  factory FleetTruckModel.fromMap(Map<String, dynamic> data, String docId) {
    DateTime? parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val);
      return null;
    }

    return FleetTruckModel(
      id: docId,
      companyId: (data['companyId'] ?? '').toString(),
      truckName: (data['truckName'] ?? data['name'] ?? 'Truck').toString(),
      licensePlate: (data['licensePlate'] ?? data['plate'] ?? '').toString(),
      truckType: (data['truckType'] ?? 'flatbed').toString(),
      truckModel: (data['truckModel'] ?? data['model'] ?? '').toString(),
      capacity: (data['capacity'] ?? '30 Tons').toString(),
      status: (data['status'] ?? 'available').toString(),
      assignedDriverId: data['assignedDriverId']?.toString(),
      assignedDriverName: data['assignedDriverName']?.toString(),
      assignedDriverPhone: data['assignedDriverPhone']?.toString(),
      currentBookingId: data['currentBookingId']?.toString(),
      createdAt: parseDate(data['createdAt']),
    );
  }
}
