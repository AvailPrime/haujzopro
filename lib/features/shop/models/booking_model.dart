import 'package:cloud_firestore/cloud_firestore.dart';

class BookingModel {
  String id;
  String userId;
  String cargoType;
  String containerSize;
  String containerStatus; // 'Empty' or 'Loaded'
  String loadDescription;
  String senderName;
  String senderPhone;
  String receiverName;
  String receiverPhone;
  String status;
  DateTime timestamp;
  List<Map<String, String>> documents;

  // Professional fields
  String truckType;
  double price;
  String pickupAddress;
  String dropoffAddress;
  double weight;
  double distance;
  String bookingId;
  GeoPoint? pickupLocation;
  GeoPoint? dropoffLocation;

  // Logistics Options
  bool isFragile;
  bool isInsured;
  bool requiresLoadingAssistance;

  // Shipping Details
  DateTime? scheduledDate;
  double? cargoValue;
  String? paymentMethod;
  String paymentStatus;
  bool paidOnline;
  bool paidCash;
  DateTime? cashReportedAt;
  String? cashConfirmedBy;
  DateTime? cashConfirmedAt;
  String? cashDisputeReason;
  String? paymentReference;
  String? driverPayoutStatus;

  // Driver & Vehicle Details (Assigned once confirmed)
  String? driverId;
  String? driverName;
  String? driverPhone;
  String? driverImage;
  String? vehiclePlate;
  String? vehicleModel;
  double? driverRating;
  String? chatSessionId;

  // Fleet & Company Assignment Fields (For Corporate Fleet Accounts)
  String? companyId;
  String? companyName;
  String? assignedTruckId;
  String? assignedDriverId;

  // Journey classification & fee fields from Pricing Engine
  String journeyCategory;
  double? platformFee;
  double? platformCommissionPercent;
  double? driverPayout;

  // Inventory & Stops
  List<Map<String, dynamic>> inventory;
  List<Map<String, dynamic>> stops;

  BookingModel({
    required this.id,
    required this.userId,
    this.cargoType = 'Container',
    this.containerSize = '',
    this.containerStatus = 'Empty',
    this.loadDescription = '',
    this.senderName = '',
    this.senderPhone = '',
    this.receiverName = '',
    this.receiverPhone = '',
    this.status = 'pending',
    required this.timestamp,
    this.documents = const [],
    this.truckType = '',
    this.price = 0.0,
    this.pickupAddress = '',
    this.dropoffAddress = '',
    this.weight = 0.0,
    this.distance = 0.0,
    this.bookingId = '',
    this.pickupLocation,
    this.dropoffLocation,
    this.isFragile = false,
    this.isInsured = false,
    this.requiresLoadingAssistance = false,
    this.scheduledDate,
    this.cargoValue,
    this.paymentMethod = 'Cash on Delivery',
    this.paymentStatus = 'unpaid',
    this.paidOnline = false,
    this.paidCash = false,
    this.cashReportedAt,
    this.cashConfirmedBy,
    this.cashConfirmedAt,
    this.cashDisputeReason,
    this.paymentReference,
    this.driverPayoutStatus,
    this.driverId,
    this.driverName,
    this.driverPhone,
    this.driverImage,
    this.vehiclePlate,
    this.vehicleModel,
    this.driverRating,
    this.chatSessionId,
    this.companyId,
    this.companyName,
    this.assignedTruckId,
    this.assignedDriverId,
    this.journeyCategory = '',
    this.platformFee,
    this.platformCommissionPercent,
    this.driverPayout,
    this.inventory = const [],
    this.stops = const [],
  });

  bool get isPaidOnline =>
      paidOnline ||
      paymentStatus.toLowerCase().trim() == 'paid' ||
      ((paymentMethod ?? '').toLowerCase().contains('paystack') &&
          (paymentReference ?? '').isNotEmpty);

  bool get isPaidCash =>
      !isPaidOnline &&
      (paidCash || paymentStatus.toLowerCase().trim() == 'paid_cash');

  bool get isCashPendingConfirmation =>
      !isPaidOnline &&
      !isPaidCash &&
      paymentStatus.toLowerCase().trim() == 'cash_pending_confirmation';

  bool get isCashDisputed =>
      !isPaidOnline &&
      !isPaidCash &&
      paymentStatus.toLowerCase().trim() == 'cash_disputed';

  bool get isPaymentSettled => isPaidOnline || isPaidCash;

  static const Set<String> _activeNormalizedStatuses = {
    'confirmed',
    'accepted',
    'assigned',
    'dispatched',
    'onthewaytopickup',
    'enroute',
    'enroutepickup',
    'arrivedpickup',
    'arrivedatpickup',
    'arrived',
    'loading',
    'pickedup',
    'loaded',
    'intransit',
    'inprogress',
    'started',
    'arriveddropoff',
    'unloading',
  };

  /// Canonical lowercase alphanumeric status token (strips spaces, underscores, hyphens).
  String get normalizedStatus =>
      status.toLowerCase().trim().replaceAll(RegExp(r'[\s_\-]+'), '');

  /// True for synthetic cancellation history entries stored under drivers/{uid}/cancelled_trips.
  bool get isCancelledRecord => id.startsWith('cx_');

  bool get isCancelledStatus {
    if (isCancelledRecord) return true;
    final s = normalizedStatus;
    return s.contains('cancel') ||
        s == 'released' ||
        s == 'rejected' ||
        s == 'aborted' ||
        s == 'void' ||
        s == 'voided' ||
        s == 'expired' ||
        s == 'refunded' ||
        s == 'failed';
  }

  bool get isCompletedStatus {
    if (isCancelledStatus) return false;
    final s = normalizedStatus;
    return s == 'delivered' ||
        s == 'completed' ||
        s == 'finished' ||
        s == 'done';
  }

  bool get isOpenMarketplaceStatus {
    if (isCancelledStatus || isCompletedStatus) return false;
    final s = normalizedStatus;
    return s.isEmpty ||
        s == 'pending' ||
        s == 'available' ||
        s == 'open' ||
        s == 'unassigned';
  }

  /// Strictly true ONLY for genuinely ongoing, assigned dispatch trips.
  /// Never matches cancelled, released, completed, open/pending, or `cx_` records.
  bool get isActiveStatus {
    if (isCancelledStatus || isCompletedStatus || isOpenMarketplaceStatus) {
      return false;
    }
    return _activeNormalizedStatuses.contains(normalizedStatus);
  }

  bool get isEnded => isCompletedStatus || isCancelledStatus;

  /// Chat is strictly active only while the booking is ongoing (not open/unassigned, completed, or cancelled).
  bool get isChatActive => isActiveStatus && !isCancelledRecord;

  static BookingModel empty() => BookingModel(
        id: '',
        userId: '',
        timestamp: DateTime.now(),
      );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'cargoType': cargoType,
      'containerSize': containerSize,
      'containerStatus': containerStatus,
      'loadDescription': loadDescription,
      'senderName': senderName,
      'senderPhone': senderPhone,
      'receiverName': receiverName,
      'receiverPhone': receiverPhone,
      'status': status,
      'timestamp': timestamp.toIso8601String(),
      'documents': documents,
      'truckType': truckType,
      'price': price,
      'pickupAddress': pickupAddress,
      'dropoffAddress': dropoffAddress,
      'weight': weight,
      'distance': distance,
      'bookingId': bookingId,
      'pickupLocation': pickupLocation != null ? {'latitude': pickupLocation!.latitude, 'longitude': pickupLocation!.longitude} : null,
      'dropoffLocation': dropoffLocation != null ? {'latitude': dropoffLocation!.latitude, 'longitude': dropoffLocation!.longitude} : null,
      'isFragile': isFragile,
      'isInsured': isInsured,
      'requiresLoadingAssistance': requiresLoadingAssistance,
      'scheduledDate': scheduledDate?.toIso8601String(),
      'cargoValue': cargoValue,
      'paymentMethod': paymentMethod,
      'paymentStatus': paymentStatus,
      'paidOnline': paidOnline,
      'paidCash': paidCash,
      if (cashReportedAt != null) 'cashReportedAt': cashReportedAt!.toIso8601String(),
      if (cashConfirmedBy != null) 'cashConfirmedBy': cashConfirmedBy,
      if (cashConfirmedAt != null) 'cashConfirmedAt': cashConfirmedAt!.toIso8601String(),
      if (cashDisputeReason != null) 'cashDisputeReason': cashDisputeReason,
      if (paymentReference != null) 'paymentReference': paymentReference,
      if (driverPayoutStatus != null) 'driverPayoutStatus': driverPayoutStatus,
      'driverId': driverId,
      'driverName': driverName,
      'driverPhone': driverPhone,
      if (driverImage != null && driverImage!.isNotEmpty) 'driverImage': driverImage,
      if (driverImage != null && driverImage!.isNotEmpty) 'driverProfilePicture': driverImage,
      'vehiclePlate': vehiclePlate,
      'vehicleModel': vehicleModel,
      'driverRating': driverRating,
      'chatSessionId': chatSessionId,
      'companyId': companyId,
      'companyName': companyName,
      'assignedTruckId': assignedTruckId,
      'assignedDriverId': assignedDriverId,
      'journeyCategory': journeyCategory,
      'platformFee': platformFee,
      'platformCommissionPercent': platformCommissionPercent,
      'driverPayout': driverPayout,
      'inventory': inventory,
      'stops': stops,
    };
  }

  factory BookingModel.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> document) {
    if (document.data() == null) {
      return BookingModel.empty();
    }
    return BookingModel.fromMap(document.data()!, document.id);
  }

  factory BookingModel.fromMap(Map<String, dynamic> data, [String? docId]) {
    try {
      double parseDouble(dynamic val) {
        if (val == null) return 0.0;
        if (val is num) return val.toDouble();
        if (val is String) {
          if (val.trim().isEmpty) return 0.0;
          final direct = double.tryParse(val);
          if (direct != null) return direct;
          final cleaned = val.replaceAll(RegExp(r'[^0-9.]'), '');
          return double.tryParse(cleaned) ?? 0.0;
        }
        if (val is Map) {
          return parseDouble(val['amount'] ?? val['total'] ?? val['price'] ?? val['grossFare'] ?? val['value']);
        }
        return 0.0;
      }

      GeoPoint? parseGeoPoint(dynamic val, [dynamic altLat, dynamic altLng]) {
        if (val is GeoPoint) return val;
        if (val is Map) {
          final lat = parseDouble(val['latitude'] ?? val['lat'] ?? val['lat_val']);
          final lng = parseDouble(val['longitude'] ?? val['lng'] ?? val['lng_val']);
          if (lat != 0 || lng != 0) return GeoPoint(lat, lng);
        }
        if (altLat != null && altLng != null) {
          final lat = parseDouble(altLat);
          final lng = parseDouble(altLng);
          if (lat != 0 || lng != 0) return GeoPoint(lat, lng);
        }
        return null;
      }

      DateTime parseDateTime(dynamic val) {
        if (val == null) return DateTime.now();
        if (val is Timestamp) return val.toDate();
        if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
        if (val is num) return DateTime.fromMillisecondsSinceEpoch(val.toInt());
        if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
        return DateTime.now();
      }

      DateTime? parseNullableDateTime(dynamic val) {
        if (val == null) return null;
        if (val is Timestamp) return val.toDate();
        if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
        if (val is num) return DateTime.fromMillisecondsSinceEpoch(val.toInt());
        if (val is String) return DateTime.tryParse(val);
        return null;
      }

      List<Map<String, String>> parseDocuments(dynamic val) {
        if (val is! List) return [];
        return val.map((e) {
          if (e is Map) {
            return e.map((k, v) => MapEntry(k.toString(), v.toString()));
          }
          return <String, String>{};
        }).toList();
      }

      List<Map<String, dynamic>> parseListMaps(dynamic val) {
        if (val is! List) return [];
        return val.map((e) {
          if (e is Map) {
            return Map<String, dynamic>.from(e);
          }
          return <String, dynamic>{};
        }).toList();
      }

      final id = docId ?? data['id']?.toString() ?? data['bookingId']?.toString() ?? '';
      final rawStatus = data['status']?.toString().trim() ?? '';
      final resolvedStatus = id.startsWith('cx_') && rawStatus.isEmpty
          ? 'cancelled'
          : (rawStatus.isNotEmpty ? rawStatus : 'pending');

      return BookingModel(
        id: id,
        userId: data['userId']?.toString() ?? '',
        cargoType: data['cargoType']?.toString() ?? 'Container',
        containerSize: data['containerSize']?.toString() ?? '',
        containerStatus: data['containerStatus']?.toString() ?? 'Empty',
        loadDescription: data['loadDescription']?.toString() ?? '',
        senderName: data['senderName']?.toString() ?? '',
        senderPhone: data['senderPhone']?.toString() ?? '',
        receiverName: data['receiverName']?.toString() ?? '',
        receiverPhone: data['receiverPhone']?.toString() ?? '',
        status: resolvedStatus,
        timestamp: parseDateTime(
          data['cancelledAt'] ??
          data['completedAt'] ??
          data['deliveredAt'] ??
          data['timestamp'] ??
          data['createdAt'] ??
          data['createdAtMs'] ??
          data['updatedAt']
        ),
        documents: parseDocuments(data['documents']),
        truckType: data['truckType']?.toString() ?? '',
        price: parseDouble(
          data['price'] ??
          data['amount'] ??
          data['totalPrice'] ??
          data['total_price'] ??
          data['grossFare'] ??
          data['gross_fare'] ??
          data['fare'] ??
          data['fareAmount'] ??
          data['tripPrice'] ??
          data['cost'] ??
          data['total'] ??
          data['estimatedPrice'] ??
          (data['fareDetails'] is Map ? data['fareDetails']['total'] ?? data['fareDetails']['amount'] : null) ??
          (data['pricing'] is Map ? data['pricing']['total'] ?? data['pricing']['amount'] : null)
        ),
        pickupAddress: data['pickupAddress']?.toString() ?? '',
        dropoffAddress: data['dropoffAddress']?.toString() ?? '',
        weight: parseDouble(data['weight']),
        distance: parseDouble(data['distance']),
        bookingId: data['bookingId']?.toString() ?? id,
        pickupLocation: parseGeoPoint(data['pickupLocation'] ?? data['pickup_location'], data['pickupLat'] ?? data['pickup_lat'], data['pickupLng'] ?? data['pickup_lng']),
        dropoffLocation: parseGeoPoint(data['dropoffLocation'] ?? data['dropoff_location'], data['dropoffLat'] ?? data['dropoff_lat'], data['dropoffLng'] ?? data['dropoff_lng']),
        isFragile: data['isFragile'] == true,
        isInsured: data['isInsured'] == true,
        requiresLoadingAssistance: data['requiresLoadingAssistance'] == true,
        scheduledDate: parseNullableDateTime(data['scheduledDate']),
        cargoValue: parseDouble(data['cargoValue']),
        paymentMethod: data['paymentMethod']?.toString() ?? 'Cash on Delivery',
        paymentStatus: (data['paymentStatus'] ?? (data['paidOnline'] == true ? 'paid' : 'unpaid')).toString(),
        paidOnline: data['paidOnline'] == true || (data['paymentStatus']?.toString().toLowerCase() == 'paid'),
        paidCash: data['paidCash'] == true || (data['paymentStatus']?.toString().toLowerCase() == 'paid_cash'),
        cashReportedAt: parseNullableDateTime(data['cashReportedAt']),
        cashConfirmedBy: data['cashConfirmedBy']?.toString(),
        cashConfirmedAt: parseNullableDateTime(data['cashConfirmedAt']),
        cashDisputeReason: data['cashDisputeReason']?.toString(),
        paymentReference: data['paymentReference']?.toString(),
        driverPayoutStatus: data['driverPayoutStatus']?.toString(),
        driverId: data['driverId']?.toString() ??
                  data['driver_id']?.toString() ??
                  data['assignedDriverId']?.toString() ??
                  (data['driver'] is Map ? data['driver']['id']?.toString() : null),
        driverName: data['driverName']?.toString(),
        driverPhone: data['driverPhone']?.toString(),
        driverImage: (data['driverImage'] ??
                data['driverProfilePicture'] ??
                data['driverPhotoUrl'] ??
                (data['driver'] is Map
                    ? (data['driver']['profilePicture'] ?? data['driver']['image'])
                    : null) ??
                '')
            .toString(),
        vehiclePlate: data['vehiclePlate']?.toString(),
        vehicleModel: data['vehicleModel']?.toString(),
        driverRating: parseDouble(data['driverRating']),
        chatSessionId: data['chatSessionId']?.toString(),
        companyId: data['companyId']?.toString(),
        companyName: data['companyName']?.toString(),
        assignedTruckId: data['assignedTruckId']?.toString(),
        assignedDriverId: data['assignedDriverId']?.toString(),
        journeyCategory: (data['journeyCategory'] ??
                (data['pricing'] is Map ? data['pricing']['journeyCategory'] : null) ??
                (data['fareDetails'] is Map ? data['fareDetails']['journeyCategory'] : null) ??
                '')
            .toString(),
        platformFee: data['platformFee'] != null ||
                data['commissionFee'] != null ||
                (data['pricing'] is Map && data['pricing']['platformCommission'] != null)
            ? parseDouble(
                data['platformFee'] ??
                data['commissionFee'] ??
                (data['pricing'] is Map ? data['pricing']['platformCommission'] : null) ??
                (data['fareDetails'] is Map ? data['fareDetails']['platformCommission'] : null))
            : null,
        platformCommissionPercent: data['platformCommissionPercent'] != null ||
                (data['pricing'] is Map && data['pricing']['platformCommissionPercent'] != null)
            ? parseDouble(
                data['platformCommissionPercent'] ??
                (data['pricing'] is Map ? data['pricing']['platformCommissionPercent'] : null))
            : null,
        driverPayout: data['driverPayout'] != null ||
                data['driverNetPayout'] != null ||
                (data['pricing'] is Map && data['pricing']['driverPayout'] != null)
            ? parseDouble(
                data['driverPayout'] ??
                data['driverNetPayout'] ??
                (data['pricing'] is Map ? data['pricing']['driverPayout'] : null) ??
                (data['fareDetails'] is Map ? data['fareDetails']['driverPayout'] : null))
            : null,
        inventory: parseListMaps(data['inventory']),
        stops: parseListMaps(data['stops']),
      );
    } catch (e) {
      return BookingModel.empty()..id = docId ?? '';
    }
  }
}
