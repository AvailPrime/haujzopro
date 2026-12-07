import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import '../../../features/shop/models/booking_model.dart';
import '../../../utils/formatters/formatter.dart';
import '../authentication/authentication_repository.dart';
import '../notifications/notification_repository.dart';
import '../pricing/pricing_repository.dart';

class BookingRepository extends GetxController {
  static BookingRepository get instance => Get.find();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  final _storage = GetStorage();

  NotificationRepository get _notifRepo => Get.isRegistered<NotificationRepository>()
      ? Get.find<NotificationRepository>()
      : Get.put(NotificationRepository());

  /// Stream of unassigned pending bookings available for drivers
  Stream<List<BookingModel>> getAvailableBookingsStream() {
    // Company drivers must NEVER see open marketplace jobs. All other jobs are hidden!
    if (_storage.read('is_company_driver') == true) {
      return Stream.value([]);
    }

    final uid = AuthenticationRepository.instance.authUser?.uid ??
        Get.find<AuthenticationRepository>().authUser?.uid ??
        FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      return Stream.value([]);
    }

    // Split status filters into small `whereIn` queries (<= 4 items each) matching
    // `isBookingOpenStatus` in firestore.rules so Firestore Security Rules never
    // exceed the 10-call `get()`/`exists()` evaluation limit on `in` queries.
    final primaryOpenStream = _db
        .collection('bookings')
        .where('status', whereIn: const [
          'pending',
          'available',
          'open',
          'unassigned',
        ])
        .snapshots()
        .map(_parseAndFilterAvailableSnapshot);

    final secondaryOpenStream = _db
        .collection('bookings')
        .where('status', whereIn: const [
          'Pending',
          'Available',
        ])
        .snapshots()
        .map(_parseAndFilterAvailableSnapshot);

    late final StreamController<List<BookingModel>> controller;
    StreamSubscription<List<BookingModel>>? sub1;
    StreamSubscription<List<BookingModel>>? sub2;
    List<BookingModel> list1 = const [];
    List<BookingModel> list2 = const [];
    bool has1 = false;
    bool has2 = false;

    void emitCombined() {
      if (controller.isClosed) return;
      if (_storage.read('is_company_driver') == true) {
        controller.add(<BookingModel>[]);
        return;
      }
      final merged = <String, BookingModel>{};
      for (final b in list1) {
        merged[b.id] = b;
      }
      for (final b in list2) {
        merged[b.id] = b;
      }
      final result = merged.values.toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      controller.add(result);
    }

    controller = StreamController<List<BookingModel>>(
      onListen: () {
        sub1 = primaryOpenStream.listen(
          (items) {
            list1 = items;
            has1 = true;
            emitCombined();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!controller.isClosed) {
              controller.addError(error, stackTrace);
            }
          },
        );
        sub2 = secondaryOpenStream.listen(
          (items) {
            list2 = items;
            has2 = true;
            if (has1 || has2) {
              emitCombined();
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!has1 && !controller.isClosed) {
              controller.addError(error, stackTrace);
            }
          },
        );
      },
      onCancel: () async {
        await sub1?.cancel();
        await sub2?.cancel();
      },
    );

    return controller.stream;
  }

  List<BookingModel> _parseAndFilterAvailableSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    if (_storage.read('is_company_driver') == true) {
      return <BookingModel>[];
    }
    return snapshot.docs
        .map((doc) {
          try {
            return BookingModel.fromSnapshot(doc);
          } catch (_) {
            return null;
          }
        })
        .whereType<BookingModel>()
        .where((b) {
          final status = b.status.toLowerCase().trim();
          final isAvailableStatus = status == 'pending' ||
              status == 'available' ||
              status == 'open' ||
              status == 'unassigned';

          final rawDriverId = (b.driverId ?? '').trim().toLowerCase();
          final rawAssignedId = (b.assignedDriverId ?? '').trim().toLowerCase();
          final isUnassigned =
              (rawDriverId.isEmpty || rawDriverId == 'null') &&
              (rawAssignedId.isEmpty || rawAssignedId == 'null');

          return isAvailableStatus && isUnassigned;
        })
        .toList();
  }

  /// Stream of active tasks assigned to the logged-in driver
  Stream<List<BookingModel>> getDriverActiveBookingsStream() {
    final driverId = AuthenticationRepository.instance.authUser?.uid ?? Get.find<AuthenticationRepository>().authUser?.uid;
    final isCompanyDriver = _storage.read('is_company_driver') == true;
    final companyDriverId = (_storage.read('company_driver_id') ?? '').toString().trim();
    if (isCompanyDriver && companyDriverId.isEmpty) return Stream.value([]);
    if (!isCompanyDriver && (driverId == null || driverId.isEmpty)) return Stream.value([]);

    final Query<Map<String, dynamic>> query = isCompanyDriver
        ? _db.collection('bookings').where('assignedDriverId', isEqualTo: companyDriverId)
        : _db.collection('bookings').where('driverId', isEqualTo: driverId);

    return query
        .snapshots()
        .map((snapshot) {
          final isCompany = _storage.read('is_company_driver') == true;
          final companyDriverId = (_storage.read('company_driver_id') ?? '').toString();
          final companyTruckId = (_storage.read('company_driver_truck_id') ?? '').toString();
          final companyTruckPlate = (_storage.read('company_driver_truck_plate') ?? '').toString();
          final companyDriverPhone = (_storage.read('company_driver_phone') ?? '').toString();
          final currentBookingId = (_storage.read('company_driver_current_booking_id') ?? '').toString();

          return snapshot.docs
              .map((doc) {
                try {
                  return BookingModel.fromSnapshot(doc);
                } catch (_) {
                  return null;
                }
              })
              .whereType<BookingModel>()
              .where((b) {
                if (!b.isActiveStatus) return false;

                if (isCompany) {
                  return isBookingAssignedToCompanyDriver(
                    b,
                    companyDriverId: companyDriverId,
                    companyTruckId: companyTruckId,
                    companyTruckPlate: companyTruckPlate,
                    companyDriverPhone: companyDriverPhone,
                    currentBookingId: currentBookingId,
                  );
                }

                return (b.driverId != null && b.driverId == driverId) || (b.userId == driverId);
              })
              .toList();
        });
  }

  /// Stream of ALL tasks assigned to the logged-in driver (Active, Completed, Cancelled)
  Stream<List<BookingModel>> getDriverAllBookingsStream() {
    final driverId = AuthenticationRepository.instance.authUser?.uid ?? Get.find<AuthenticationRepository>().authUser?.uid;
    final isCompanyDriver = _storage.read('is_company_driver') == true;
    final companyDriverId = (_storage.read('company_driver_id') ?? '').toString().trim();
    if (isCompanyDriver && companyDriverId.isEmpty) return Stream.value([]);
    if (!isCompanyDriver && (driverId == null || driverId.isEmpty)) return Stream.value([]);

    final Query<Map<String, dynamic>> query = isCompanyDriver
        ? _db.collection('bookings').where('assignedDriverId', isEqualTo: companyDriverId)
        : _db.collection('bookings').where('driverId', isEqualTo: driverId);

    return query
        .snapshots()
        .map((snapshot) {
          final isCompany = _storage.read('is_company_driver') == true;
          final companyDriverId = (_storage.read('company_driver_id') ?? '').toString();
          final companyTruckId = (_storage.read('company_driver_truck_id') ?? '').toString();
          final companyTruckPlate = (_storage.read('company_driver_truck_plate') ?? '').toString();
          final companyDriverPhone = (_storage.read('company_driver_phone') ?? '').toString();
          final currentBookingId = (_storage.read('company_driver_current_booking_id') ?? '').toString();

          return snapshot.docs
              .map((doc) {
                try {
                  return BookingModel.fromSnapshot(doc);
                } catch (_) {
                  return null;
                }
              })
              .whereType<BookingModel>()
              .where((b) {
                if (isCompany) {
                  final status = b.status.toLowerCase().trim();
                  final isPendingOrAvailable = status == 'pending' ||
                      status == 'available' ||
                      status == 'open' ||
                      status == 'unassigned';
                  if (isPendingOrAvailable) return false;

                  return isBookingAssignedToCompanyDriver(
                    b,
                    companyDriverId: companyDriverId,
                    companyTruckId: companyTruckId,
                    companyTruckPlate: companyTruckPlate,
                    companyDriverPhone: companyDriverPhone,
                    currentBookingId: currentBookingId,
                  );
                }

                return (b.driverId != null && b.driverId == driverId) || (b.userId == driverId);
              })
              .toList();
        });
  }

  /// Helper to reliably match bookings assigned to a company driver via any valid attribute
  bool isBookingAssignedToCompanyDriver(
    BookingModel b, {
    required String companyDriverId,
    required String companyTruckId,
    required String companyTruckPlate,
    required String companyDriverPhone,
    required String currentBookingId,
  }) {
    // 0. Direct booking ID match from fleet_drivers document
    if (currentBookingId.isNotEmpty && b.id == currentBookingId) return true;

    // 1. Explicit assignedDriverId match or driverId match
    if (companyDriverId.isNotEmpty && (b.assignedDriverId == companyDriverId || b.driverId == companyDriverId)) return true;

    // 2. Explicit assignedTruckId match
    if (companyTruckId.isNotEmpty && b.assignedTruckId == companyTruckId) return true;

    // 3. License plate match (case & whitespace insensitive)
    if (companyTruckPlate.isNotEmpty && b.vehiclePlate != null && b.vehiclePlate!.isNotEmpty) {
      final cleanBookingPlate = b.vehiclePlate!.replaceAll(RegExp(r'[\s\-_]'), '').toUpperCase();
      final cleanCompanyPlate = companyTruckPlate.replaceAll(RegExp(r'[\s\-_]'), '').toUpperCase();
      if (cleanBookingPlate.isNotEmpty && cleanBookingPlate == cleanCompanyPlate) return true;
    }

    // 4. Phone number match (matches normalized digits, accommodating +233 vs 0 prefix)
    if (companyDriverPhone.isNotEmpty && b.driverPhone != null && b.driverPhone!.isNotEmpty) {
      final p1 = b.driverPhone!.replaceAll(RegExp(r'\D'), '');
      final p2 = companyDriverPhone.replaceAll(RegExp(r'\D'), '');
      if (p1.isNotEmpty && p2.isNotEmpty) {
        if (p1 == p2) return true;
        if (p1.length >= 9 && p2.length >= 9) {
          final s1 = p1.substring(p1.length - 9);
          final s2 = p2.substring(p2.length - 9);
          if (s1 == s2) return true;
        }
      }
    }

    return false;
  }

  /// Checks whether the currently authenticated driver (individual, fleet owner, or company driver)
  /// is currently assigned to the given booking.
  bool isCurrentDriverAssignedToBooking(BookingModel booking) {
    final isCompany = _storage.read('is_company_driver') == true;
    final uid = AuthenticationRepository.instance.authUser?.uid ??
        FirebaseAuth.instance.currentUser?.uid ??
        '';

    if (isCompany) {
      if (booking.isOpenMarketplaceStatus) return false;
      final companyDriverId = (_storage.read('company_driver_id') ?? '').toString();
      final companyTruckId = (_storage.read('company_driver_truck_id') ?? '').toString();
      final companyTruckPlate = (_storage.read('company_driver_truck_plate') ?? '').toString();
      final companyDriverPhone = (_storage.read('company_driver_phone') ?? '').toString();
      final currentBookingId = (_storage.read('company_driver_current_booking_id') ?? '').toString();

      if (uid.isNotEmpty && (booking.driverId == uid || booking.assignedDriverId == uid)) {
        return true;
      }

      return isBookingAssignedToCompanyDriver(
        booking,
        companyDriverId: companyDriverId,
        companyTruckId: companyTruckId,
        companyTruckPlate: companyTruckPlate,
        companyDriverPhone: companyDriverPhone,
        currentBookingId: currentBookingId,
      );
    }

    if (uid.isEmpty) return false;
    return booking.driverId == uid ||
        booking.assignedDriverId == uid ||
        booking.companyId == uid;
  }

  /// Resolves a booking from Firestore by document ID or bookingId, safely handling
  /// permission-denied (e.g. released/reassigned bookings) by falling back to the
  /// driver's private cancelled_trips history.
  Future<BookingModel?> resolveBookingByTargetId(String targetId) async {
    final cleanId = targetId.trim();
    if (cleanId.isEmpty) return null;

    // 1. Try direct global booking document lookup
    try {
      final doc = await _db.collection('bookings').doc(cleanId).get();
      if (doc.exists && doc.data() != null) {
        return BookingModel.fromSnapshot(doc);
      }
    } catch (_) {
      // Permission denied (e.g. booking was released and taken by another driver) or unavailable
    }

    // 2. Fallback: look in the driver's private cancelled_trips subcollection
    final uid = AuthenticationRepository.instance.authUser?.uid ??
        FirebaseAuth.instance.currentUser?.uid ??
        '';
    if (uid.isNotEmpty) {
      try {
        final cancelledSnap = await _db
            .collection('drivers')
            .doc(uid)
            .collection('cancelled_trips')
            .get();
        for (final doc in cancelledSnap.docs) {
          final data = doc.data();
          final bId = data['bookingId']?.toString().trim() ?? '';
          if (doc.id == cleanId ||
              doc.id.startsWith('cx_${cleanId}_') ||
              bId == cleanId) {
            return BookingModel.fromMap(data, doc.id);
          }
        }
      } catch (_) {}
    }

    return null;
  }

  /// Stream of cancelled/released tasks for the logged-in driver
  Stream<List<BookingModel>> getDriverCancelledBookingsStream() {
    final driverId = AuthenticationRepository.instance.authUser?.uid ?? Get.find<AuthenticationRepository>().authUser?.uid;
    if (driverId == null || driverId.isEmpty) return Stream.value([]);

    return _db
        .collection('drivers')
        .doc(driverId)
        .collection('cancelled_trips')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) {
              try {
                final booking = BookingModel.fromMap(doc.data(), doc.id);
                // Any entry under drivers/{uid}/cancelled_trips is always a cancelled trip
                if (booking.status.trim().isEmpty || !booking.status.toLowerCase().contains('cancel')) {
                  booking.status = 'cancelled';
                }
                return booking;
              } catch (_) {
                return null;
              }
            })
            .whereType<BookingModel>()
            .toList());
  }

  /// Accept a booking with a fresh chat session ID
  Future<void> acceptBooking(
    BookingModel booking,
    String driverId,
    String driverName,
    String driverPhone,
    String plate,
    String model, {
    double rating = 5.0,
    String? companyId,
    String? companyName,
    String? assignedTruckId,
    String? assignedDriverId,
    String? truckType,
    String? driverImage,
  }) async {
    final chatSessionId = '${driverId}_${DateTime.now().millisecondsSinceEpoch}';
    final cleanImage = (driverImage ?? '').trim();
    try {
      await _db.collection('bookings').doc(booking.id).update({
        'status': 'confirmed',
        'driverId': driverId,
        'driver_id': driverId,
        'assignedDriverId': assignedDriverId ?? driverId,
        'driverName': driverName,
        'driverPhone': driverPhone,
        if (cleanImage.isNotEmpty) 'driverImage': cleanImage,
        if (cleanImage.isNotEmpty) 'driverProfilePicture': cleanImage,
        'vehiclePlate': plate,
        'vehicleModel': model,
        if (truckType != null && truckType.isNotEmpty) 'truckType': truckType,
        if (companyId != null && companyId.isNotEmpty) 'companyId': companyId,
        if (companyName != null && companyName.isNotEmpty) 'companyName': companyName,
        if (assignedTruckId != null && assignedTruckId.isNotEmpty) 'assignedTruckId': assignedTruckId,
        'driverRating': rating,
        'chatSessionId': chatSessionId,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      booking.status = 'confirmed';
      booking.driverId = driverId;
      booking.assignedDriverId = assignedDriverId ?? driverId;
      booking.driverName = driverName;
      booking.driverPhone = driverPhone;
      booking.driverImage = cleanImage;
      booking.vehiclePlate = plate;
      booking.vehicleModel = model;
      booking.driverRating = rating;
      booking.chatSessionId = chatSessionId;

      final timestampMs = DateTime.now().millisecondsSinceEpoch;
      final chatDocRef = _db
          .collection('bookings')
          .doc(booking.id)
          .collection('chats')
          .doc(chatSessionId);

      // Initialize the private trip chat session with a welcome dispatch message
      final welcomeText =
          '🚚 Trip confirmed! I am $driverName (${plate.isNotEmpty && plate != "N/A" ? "$plate • " : ""}$model) and have accepted your freight dispatch. You can message me here for pickup & delivery coordination.';

      await chatDocRef.set({
        'driverId': driverId,
        'chatSessionId': chatSessionId,
        'driverName': driverName,
        'lastMessage': welcomeText,
        'lastSenderRole': 'driver',
        'lastUpdated': FieldValue.serverTimestamp(),
        'createdAtMs': timestampMs,
        'bookingId': booking.id,
      }, SetOptions(merge: true));

      final welcomePayload = {
        'senderId': driverId,
        'chatSessionId': chatSessionId,
        'senderName': driverName,
        'senderRole': 'driver',
        'type': 'text',
        'text': welcomeText,
        'status': 'sent',
        'isSeen': false,
        'isDelivered': true,
        'timestamp': FieldValue.serverTimestamp(),
        'createdAtMs': timestampMs,
      };

      final msgDoc = await chatDocRef.collection('messages').add(welcomePayload);
      try {
        await _db
            .collection('bookings')
            .doc(booking.id)
            .collection('messages')
            .doc(msgDoc.id)
            .set(welcomePayload);
      } catch (_) {}

      // If assigned to a specific fleet truck, update its status to 'on_trip'
      if (assignedTruckId != null && assignedTruckId.isNotEmpty) {
        try {
          await _db
              .collection('drivers')
              .doc(driverId)
              .collection('trucks')
              .doc(assignedTruckId)
              .set({'status': 'on_trip', 'currentBookingId': booking.id}, SetOptions(merge: true));
        } catch (_) {}
      }

      // If assigned to a specific fleet driver, update their status to 'on_trip'
      if (assignedDriverId != null && assignedDriverId.isNotEmpty && assignedDriverId != driverId) {
        try {
          await _db
              .collection('drivers')
              .doc(driverId)
              .collection('fleet_drivers')
              .doc(assignedDriverId)
              .set({'status': 'on_trip', 'currentBookingId': booking.id}, SetOptions(merge: true));
        } catch (_) {}
      }

      // Send Real Notification
      await _notifRepo.sendNotification(
        driverId: driverId,
        title: 'Trip Confirmed & Assigned 🚚',
        message: 'You accepted freight job #${booking.bookingId.isNotEmpty ? booking.bookingId : booking.id}. Proceed to pickup location.',
        type: 'job',
        targetId: booking.id,
      );
    } catch (e) {
      throw 'Failed to accept booking: $e';
    }
  }

  /// Release assigned fleet truck and driver back to 'available' and clear currentBookingId
  Future<void> releaseFleetResources({
    required String? companyId,
    required String? driverId,
    required String? assignedTruckId,
    required String? assignedDriverId,
    bool incrementCompletedTrips = false,
  }) async {
    final targetCompanyId = (companyId != null && companyId.isNotEmpty)
        ? companyId
        : ((driverId != null && driverId.isNotEmpty) ? driverId : null);

    if (targetCompanyId == null) return;

    final batch = _db.batch();
    bool hasUpdates = false;

    if (assignedTruckId != null && assignedTruckId.isNotEmpty) {
      final truckRef = _db
          .collection('drivers')
          .doc(targetCompanyId)
          .collection('trucks')
          .doc(assignedTruckId);
      batch.set(truckRef, {
        'status': 'available',
        'currentBookingId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      hasUpdates = true;
    }

    if (assignedDriverId != null && assignedDriverId.isNotEmpty && assignedDriverId != targetCompanyId) {
      final driverRef = _db
          .collection('drivers')
          .doc(targetCompanyId)
          .collection('fleet_drivers')
          .doc(assignedDriverId);
      final updateData = <String, dynamic>{
        'status': 'available',
        'currentBookingId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (incrementCompletedTrips) {
        updateData['completedTrips'] = FieldValue.increment(1);
      }
      batch.set(driverRef, updateData, SetOptions(merge: true));
      hasUpdates = true;
    }

    if (hasUpdates) {
      try {
        await batch.commit();
      } catch (e) {
        debugPrint('[BOOKING REPO] Error releasing fleet resources: $e');
      }
    }
  }

  /// Reassign an active fleet booking to another available truck & driver (Fleet Manager repower).
  Future<void> reassignFleetBooking({
    required BookingModel booking,
    required String companyId,
    required String newTruckId,
    required String newDriverName,
    required String newDriverPhone,
    required String newVehiclePlate,
    required String newVehicleModel,
    required String newTruckType,
    String? newAssignedDriverId,
    double newDriverRating = 5.0,
    String? newDriverImage,
  }) async {
    try {
      final batch = _db.batch();

      // 1. Release previous truck and driver if different
      final oldTruckId = (booking.assignedTruckId ?? '').trim();
      final oldDriverId = (booking.assignedDriverId ?? '').trim();

      if (oldTruckId.isNotEmpty && oldTruckId != newTruckId) {
        final oldTruckRef = _db
            .collection('drivers')
            .doc(companyId)
            .collection('trucks')
            .doc(oldTruckId);
        batch.set(oldTruckRef, {
          'status': 'available',
          'currentBookingId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (oldDriverId.isNotEmpty &&
          oldDriverId != companyId &&
          oldDriverId != (newAssignedDriverId ?? '').trim()) {
        final oldDriverRef = _db
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(oldDriverId);
        batch.set(oldDriverRef, {
          'status': 'available',
          'currentBookingId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // 2. Lock new truck and driver as on_trip
      if (newTruckId.trim().isNotEmpty) {
        final newTruckRef = _db
            .collection('drivers')
            .doc(companyId)
            .collection('trucks')
            .doc(newTruckId.trim());
        batch.set(newTruckRef, {
          'status': 'on_trip',
          'currentBookingId': booking.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (newAssignedDriverId != null && newAssignedDriverId.trim().isNotEmpty) {
        final newDriverRef = _db
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(newAssignedDriverId.trim());
        batch.set(newDriverRef, {
          'status': 'on_trip',
          'currentBookingId': booking.id,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      // 3. Update booking assignment fields (authorized by isValidFleetManagerReassignment rule)
      final bookingRef = _db.collection('bookings').doc(booking.id);
      batch.update(bookingRef, {
        'assignedTruckId': newTruckId.trim(),
        'assignedDriverId': (newAssignedDriverId ?? '').trim(),
        'driverName': newDriverName,
        'driverPhone': newDriverPhone,
        'driverImage': (newDriverImage ?? '').trim(),
        'driverProfilePicture': (newDriverImage ?? '').trim(),
        'vehiclePlate': newVehiclePlate,
        'vehicleModel': newVehicleModel,
        'truckType': newTruckType,
        'driverRating': newDriverRating,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await batch.commit();
    } catch (e) {
      throw 'Failed to reassign fleet shipment: $e';
    }
  }

  /// Update booking status (e.g. 'onTheWayToPickup', 'pickedUp', 'inTransit', 'delivered')
  Future<void> updateBookingStatus(
    String bookingId,
    String status, {
    GeoPoint? driverLocation,
    String? statusUpdatedBy,
    String? statusOverrideReason,
  }) async {
    try {
      await _db.collection('bookings').doc(bookingId).update({
        'status': status,
        if (driverLocation != null) 'driverLocation': driverLocation,
        if (driverLocation != null) 'lastUpdated': FieldValue.serverTimestamp(),
        if (status == 'delivered' || status == 'completed') 'completedAt': FieldValue.serverTimestamp(),
        if (statusUpdatedBy != null && statusUpdatedBy.trim().isNotEmpty)
          'statusUpdatedBy': statusUpdatedBy.trim(),
        if (statusOverrideReason != null && statusOverrideReason.trim().isNotEmpty) ...{
          'statusOverrideReason': statusOverrideReason.trim(),
          'statusOverrideAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final isTerminal = status == 'delivered' || status == 'completed' || status == 'cancelled';
      if (isTerminal) {
        try {
          final snap = await _db.collection('bookings').doc(bookingId).get();
          if (snap.exists) {
            final data = snap.data() ?? {};
            await releaseFleetResources(
              companyId: data['companyId']?.toString(),
              driverId: data['driverId']?.toString() ?? data['driver_id']?.toString(),
              assignedTruckId: data['assignedTruckId']?.toString(),
              assignedDriverId: data['assignedDriverId']?.toString(),
              incrementCompletedTrips: (status == 'delivered' || status == 'completed'),
            );
          }
        } catch (_) {}
      }
    } catch (e) {
      throw 'Failed to update status: $e';
    }
  }

  /// Complete trip and calculate dynamic platform commission fee per journey type.
  /// If paid in Cash, adds the dynamic platform fee to driver's commissionOwed and marks isCommissionBlocked: true
  Future<void> completeTripAndCalculateCommission(
    BookingModel booking,
    String driverId, {
    GeoPoint? driverLocation,
    String? statusUpdatedBy,
    String? statusOverrideReason,
  }) async {
    try {
      final double grossFare = booking.price;
      // For company drivers (auth UID `fleet_<id>`), financial accruals & transactions
      // belong to the parent corporate fleet account (`booking.companyId`).
      final String ledgerDriverId =
          ((driverId.isEmpty || driverId.startsWith('fleet_')) &&
                  booking.companyId != null &&
                  booking.companyId!.trim().isNotEmpty)
              ? booking.companyId!.trim()
              : driverId;

      debugPrint(
        '[COMPLETE TRIP] Starting settlement booking=${booking.id} '
        'authDriverId=$driverId ledgerDriverId=$ledgerDriverId '
        'companyId=${booking.companyId} assignedDriverId=${booking.assignedDriverId} '
        'assignedTruckId=${booking.assignedTruckId}',
      );

      // 1. Determine dynamic platform fee and commission percentage
      double commissionFee = 0.0;
      double commissionPercent = 15.0;
      String journeyCategory = booking.journeyCategory;

      if (booking.platformFee != null && booking.platformFee! > 0) {
        commissionFee = booking.platformFee!;
        commissionPercent = booking.platformCommissionPercent ??
            (grossFare > 0 ? (commissionFee / grossFare) * 100.0 : 15.0);
      } else {
        // Fetch dynamic pricing & rate configuration from Firestore (app_settings/pricing_config)
        try {
          final pricingRepo = Get.isRegistered<PricingRepository>()
              ? Get.find<PricingRepository>()
              : Get.put(PricingRepository(), permanent: true);
          final pricingConfig = await pricingRepo
              .getPricingConfig()
              .timeout(const Duration(seconds: 5));

          final categoryConfig = pricingConfig.getCategoryForDistance(booking.distance);
          journeyCategory = categoryConfig.categoryName;
          commissionPercent = categoryConfig.platformCommissionPercent;
        } catch (e) {
          debugPrint('[COMPLETE TRIP] Pricing config fallback (using $commissionPercent%): $e');
        }
        commissionFee = double.parse((grossFare * (commissionPercent / 100.0)).toStringAsFixed(2));
      }

      final double driverNetPayout = double.parse((grossFare - commissionFee).toStringAsFixed(2));
      final bool isPaidOnline = booking.isPaidOnline;
      final String lowerPayMethod = (booking.paymentMethod ?? '').toLowerCase().trim();
      final bool isCashPayment = !isPaidOnline &&
          !booking.isCashDisputed &&
          (booking.isPaidCash ||
              booking.isCashPendingConfirmation ||
              lowerPayMethod.isEmpty ||
              lowerPayMethod.contains('cash') ||
              lowerPayMethod.contains('pod'));
      final timestampMs = DateTime.now().millisecondsSinceEpoch;

      // Sync computed fee breakdown onto in-memory model for immediate receipt display
      booking.journeyCategory = journeyCategory;
      booking.platformFee = commissionFee;
      booking.platformCommissionPercent = commissionPercent;
      booking.driverPayout = driverNetPayout;

      // 2. Mark booking as delivered in main collection
      debugPrint('[COMPLETE TRIP] Step 1/5: Updating bookings/${booking.id} -> delivered');
      await _db.collection('bookings').doc(booking.id).update({
        'status': 'delivered',
        if (driverLocation != null) 'driverLocation': driverLocation,
        if (driverLocation != null) 'lastUpdated': FieldValue.serverTimestamp(),
        'completedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'journeyCategory': journeyCategory,
        'commissionFee': commissionFee,
        'platformFee': commissionFee,
        'platformCommissionPercent': commissionPercent,
        'driverNetPayout': driverNetPayout,
        'driverPayout': driverNetPayout,
        if (isPaidOnline) 'driverPayoutStatus': 'ready_for_payout',
        if (statusUpdatedBy != null && statusUpdatedBy.trim().isNotEmpty)
          'statusUpdatedBy': statusUpdatedBy.trim(),
        if (statusOverrideReason != null && statusOverrideReason.trim().isNotEmpty) ...{
          'statusOverrideReason': statusOverrideReason.trim(),
          'statusOverrideAt': FieldValue.serverTimestamp(),
        },
      });

      // 3. Release fleet truck and fleet driver back to 'available' and increment completed trips
      debugPrint('[COMPLETE TRIP] Step 2/5: Releasing fleet resources');
      await releaseFleetResources(
        companyId: booking.companyId,
        driverId: ledgerDriverId,
        assignedTruckId: booking.assignedTruckId,
        assignedDriverId: booking.assignedDriverId,
        incrementCompletedTrips: true,
      );

      // 4. Update Driver's (or Fleet Company's) financial document
      if (ledgerDriverId.isNotEmpty) {
        debugPrint('[COMPLETE TRIP] Step 3/5: Accruing ledger on drivers/$ledgerDriverId');
        final driverRef = _db.collection('drivers').doc(ledgerDriverId);
        final driverSnap = await driverRef.get();
        final driverData = driverSnap.data() ?? {};

        double currentCommissionOwed = (driverData['commissionOwed'] as num?)?.toDouble() ?? 0.0;
        double currentGrossEarnings = (driverData['totalGrossEarnings'] as num?)?.toDouble() ?? 0.0;
        int completedTrips = (driverData['completedTripsCount'] as num?)?.toInt() ?? 0;

        if (isCashPayment) {
          currentCommissionOwed += commissionFee;
        }

        currentGrossEarnings += grossFare;
        completedTrips += 1;

        try {
          await driverRef.set({
            'commissionOwed': currentCommissionOwed,
            'totalGrossEarnings': currentGrossEarnings,
            'completedTripsCount': completedTrips,
            'isCommissionBlocked': currentCommissionOwed > 0.005, // Blocked from accepting new trips until fee is settled
            'lastTripCompletedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[COMPLETE TRIP] Client driver ledger write warning (will reconcile via Cloud Function): $e');
        }

        // 5. Record transaction in driver's / fleet company's private transaction ledger
        debugPrint('[COMPLETE TRIP] Step 4/5: Recording tx_${booking.id}_$timestampMs');
        try {
          await driverRef.collection('transactions').doc('tx_${booking.id}_$timestampMs').set({
            'id': 'tx_${booking.id}_$timestampMs',
            'bookingId': booking.bookingId.isNotEmpty ? booking.bookingId : booking.id,
            'type': 'trip_earnings',
            'paymentMethod': booking.paymentMethod,
            'grossFare': grossFare,
            'commissionFee': commissionFee,
            'netPayout': driverNetPayout,
            'status': 'completed',
            'timestamp': FieldValue.serverTimestamp(),
            'createdAtMs': timestampMs,
          }, SetOptions(merge: true));
        } catch (e) {
          debugPrint('[COMPLETE TRIP] Client transaction write warning: $e');
        }

        // 5b. Authoritative server-side reconciliation for cash trips (guarantees commissionOwed & commissionAccrued)
        if (isCashPayment) {
          try {
            await FirebaseFunctions.instance
                .httpsCallable('syncDriverPendingCashCommissions')
                .call()
                .timeout(const Duration(seconds: 6));
          } catch (e) {
            debugPrint('[COMPLETE TRIP] Non-blocking server commission sync warning: $e');
          }
        }

        // 6. Send Real Notification (best-effort; never block or fail delivery settlement)
        debugPrint('[COMPLETE TRIP] Step 5/5: Sending earnings notification');
        try {
          await _notifRepo
              .sendNotification(
                driverId: ledgerDriverId,
                title: 'Delivery Completed 🎉',
                message: 'Trip completed! Earned ${AvailFormatter.formatCurrency(driverNetPayout)} net payout. Official receipt generated.',
                type: 'earnings',
                targetId: booking.id,
              )
              .timeout(const Duration(seconds: 3));
        } catch (e) {
          debugPrint('[COMPLETE TRIP] Non-blocking notification error: $e');
        }
      }

      debugPrint('[COMPLETE TRIP] Settlement completed successfully for booking=${booking.id}');
    } catch (e, st) {
      debugPrint('[COMPLETE TRIP] ERROR for booking=${booking.id}: $e\n$st');
      rethrow;
    }
  }

  /// Process Driver Paystack / Mobile Money Payment to settle pending commission fee (idempotent by reference)
  Future<void> settleDriverCommissionFee(
    String driverId,
    double paymentAmount,
    String phone,
    String network, {
    String? reference,
    double? amountGhs,
  }) async {
    try {
      final timestampMs = DateTime.now().millisecondsSinceEpoch;
      final txId = (reference != null && reference.trim().isNotEmpty)
          ? 'paystack_${reference.trim()}'
          : 'momo_$timestampMs';

      final driverRef = _db.collection('drivers').doc(driverId);
      final txRef = driverRef.collection('transactions').doc(txId);

      // Check if Cloud Function (`verifyPaystackPayment` or `paystackWebhook`) already recorded this settlement
      final existingTxSnap = await txRef.get();
      if (!existingTxSnap.exists) {
        final driverSnap = await driverRef.get();
        final driverData = driverSnap.data() ?? {};

        double currentCommissionOwed = (driverData['commissionOwed'] as num?)?.toDouble() ?? 0.0;
        double currentCommissionPaid = (driverData['totalCommissionPaid'] as num?)?.toDouble() ?? 0.0;

        double newCommissionOwed = (currentCommissionOwed - paymentAmount).clamp(0.0, double.infinity);
        double newCommissionPaid = currentCommissionPaid + paymentAmount;

        // Update Driver Profile
        await driverRef.set({
          'commissionOwed': newCommissionOwed,
          'totalCommissionPaid': newCommissionPaid,
          'isCommissionBlocked': newCommissionOwed > 0.005, // Unlocked if fee is 0!
          'lastSettledAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        // Add Settlement Transaction Receipt
        await txRef.set({
          'id': txId,
          if (reference != null && reference.isNotEmpty) 'reference': reference,
          'type': 'commission_settlement',
          'amount': paymentAmount,
          if (amountGhs != null) 'amountGhs': amountGhs,
          'network': network,
          'phone': phone,
          'status': 'success',
          'timestamp': FieldValue.serverTimestamp(),
          'createdAtMs': timestampMs,
        }, SetOptions(merge: true));
      }

      // Send Real Notification
      await _notifRepo.sendNotification(
        driverId: driverId,
        title: 'Platform Fee Settled 💳',
        message: '${AvailFormatter.formatCurrency(paymentAmount)} platform fee settled via $network${phone.isNotEmpty ? " ($phone)" : ""}. Account active.',
        type: 'payment',
        targetId: txId,
      );
    } catch (e) {
      throw 'Failed to settle commission fee: $e';
    }
  }

  /// Cancel/release trip by driver: records a unique cancellation entry in driver's private cancelled_trips subcollection,
  /// then resets global booking in pool back to pending for other drivers on the map, and releases fleet resources.
  Future<void> cancelTripByDriver(BookingModel booking, String driverId) async {
    final isCompanyDriver = _storage.read('is_company_driver') == true;
    if (isCompanyDriver) {
      throw 'Company drivers cannot cancel trips. Please contact your company fleet manager.';
    }

    try {
      final timestampMs = DateTime.now().millisecondsSinceEpoch;

      String targetDocId = booking.id;
      if (targetDocId.startsWith('cx_')) {
        final parts = targetDocId.split('_');
        if (parts.length > 1) {
          targetDocId = parts[1];
        }
      }

      // Fetch the booking doc first to get assigned fleet truck/driver info if not on the model
      final bookingSnap = await _db.collection('bookings').doc(targetDocId).get();
      final bookingData = bookingSnap.data() ?? {};

      final effectiveCompanyId = booking.companyId ?? bookingData['companyId']?.toString() ?? driverId;
      final effectiveTruckId = booking.assignedTruckId ?? bookingData['assignedTruckId']?.toString();
      final effectiveDriverId = booking.assignedDriverId ?? bookingData['assignedDriverId']?.toString();

      // 1. Reset main booking in global pool to pending FIRST so a rejected/offline update
      //    never leaves duplicate cancelled_trips history or prematurely releases fleet resources.
      await _db.collection('bookings').doc(targetDocId).update({
        'status': 'pending',
        'driverId': FieldValue.delete(),
        'driver_id': FieldValue.delete(),
        'assignedDriverId': FieldValue.delete(),
        'assignedTruckId': FieldValue.delete(),
        'companyId': FieldValue.delete(),
        'companyName': FieldValue.delete(),
        'driver': FieldValue.delete(),
        'driverName': FieldValue.delete(),
        'driverPhone': FieldValue.delete(),
        'driverImage': FieldValue.delete(),
        'driverProfilePicture': FieldValue.delete(),
        'vehiclePlate': FieldValue.delete(),
        'vehicleModel': FieldValue.delete(),
        'driverRating': FieldValue.delete(),
        'chatSessionId': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // 2. Release fleet truck and driver back to 'available'
      await releaseFleetResources(
        companyId: effectiveCompanyId,
        driverId: driverId,
        assignedTruckId: effectiveTruckId,
        assignedDriverId: effectiveDriverId,
        incrementCompletedTrips: false,
      );

      final uniqueCancelHistoryId = 'cx_${targetDocId}_$timestampMs';

      // 3. Record unique cancellation history entry in Driver's private subcollection
      await _db
          .collection('drivers')
          .doc(driverId)
          .collection('cancelled_trips')
          .doc(uniqueCancelHistoryId)
          .set({
        'id': uniqueCancelHistoryId,
        'bookingId': booking.bookingId.isNotEmpty ? booking.bookingId : targetDocId,
        'pickupAddress': booking.pickupAddress,
        'dropoffAddress': booking.dropoffAddress,
        'price': booking.price,
        'truckType': booking.truckType,
        'weight': booking.weight,
        'distance': booking.distance,
        'containerSize': booking.containerSize,
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'createdAtMs': timestampMs,
      }, SetOptions(merge: true));

      // Send Real Notification
      await _notifRepo.sendNotification(
        driverId: driverId,
        title: 'Freight Job Released ⚠️',
        message: 'Trip #${booking.bookingId.isNotEmpty ? booking.bookingId : targetDocId} was released back to the map pool.',
        type: 'job',
        targetId: targetDocId,
      );

      // Notify Shipper via Cloud Function (especially critical when booking was already Paid Online)
      try {
        await FirebaseFunctions.instance
            .httpsCallable('notifyShipperOfDriverCancellation')
            .call({'bookingId': targetDocId});
      } catch (_) {}
    } catch (e) {
      throw 'Failed to cancel trip: $e';
    }
  }

  /// Confirm or dispute cash payment for a delivered booking via Cloud Function.
  Future<Map<String, dynamic>> confirmCashPayment({
    required String bookingId,
    required bool received,
    String reason = '',
  }) async {
    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'confirmCashPaymentByDriver',
      );
      final response = await callable.call(<String, dynamic>{
        'bookingId': bookingId,
        'action': received ? 'confirm' : 'dispute',
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      });
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
      return {'success': true};
    } on FirebaseFunctionsException catch (e) {
      throw e.message ?? 'Could not update cash payment status. Please try again.';
    } catch (e) {
      throw 'Could not update cash payment status: $e';
    }
  }
}
