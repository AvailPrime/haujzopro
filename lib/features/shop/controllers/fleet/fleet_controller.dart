import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../commons/widgets/loader/loaders.dart';
import '../../models/fleet_driver_model.dart';
import '../../models/fleet_truck_model.dart';

class FleetController extends GetxController {
  static FleetController get instance => Get.find();

  final RxList<FleetTruckModel> trucks = <FleetTruckModel>[].obs;
  final RxList<FleetDriverModel> drivers = <FleetDriverModel>[].obs;
  final RxBool isLoading = false.obs;

  StreamSubscription? _trucksSubscription;
  StreamSubscription? _driversSubscription;
  StreamSubscription? _authSubscription;

  @override
  void onInit() {
    super.onInit();
    startFleetStreams();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        startFleetStreams();
      } else {
        resetOnLogout();
      }
    });
  }

  /// Cancels fleet Firestore streams and clears cached fleet roster before sign-out.
  void resetOnLogout() {
    _trucksSubscription?.cancel();
    _trucksSubscription = null;
    _driversSubscription?.cancel();
    _driversSubscription = null;
    trucks.clear();
    drivers.clear();
    isLoading.value = false;
  }

  @override
  void onClose() {
    resetOnLogout();
    _authSubscription?.cancel();
    super.onClose();
  }

  String? get currentCompanyId => FirebaseAuth.instance.currentUser?.uid;

  /// Start real-time streams for company trucks and drivers
  void startFleetStreams() {
    final companyId = currentCompanyId;
    if (companyId == null || companyId.isEmpty) return;

    // 1. Trucks Stream
    _trucksSubscription?.cancel();
    _trucksSubscription = FirebaseFirestore.instance
        .collection('drivers')
        .doc(companyId)
        .collection('trucks')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen(
      (snapshot) {
        trucks.value = snapshot.docs.map((doc) => FleetTruckModel.fromSnapshot(doc)).toList();
        if (trucks.any((t) => t.isOnTrip)) {
          reconcileFleetStatus();
        }
      },
      onError: (error) {
        debugPrint('[FLEET CONTROLLER] Trucks stream error: $error');
      },
    );

    // 2. Fleet Drivers Stream
    _driversSubscription?.cancel();
    _driversSubscription = FirebaseFirestore.instance
        .collection('drivers')
        .doc(companyId)
        .collection('fleet_drivers')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .listen(
      (snapshot) {
        drivers.value = snapshot.docs.map((doc) => FleetDriverModel.fromSnapshot(doc)).toList();
        if (drivers.any((d) => d.isOnTrip)) {
          reconcileFleetStatus();
        }
      },
      onError: (error) {
        debugPrint('[FLEET CONTROLLER] Drivers stream error: $error');
      },
    );

    // Initial check to heal any stale 'on_trip' resources from previous cancellations
    reconcileFleetStatus();
  }

  List<FleetTruckModel> get availableTrucks => trucks.where((t) => t.isAvailable).toList();
  List<FleetTruckModel> get onTripTrucks => trucks.where((t) => t.isOnTrip).toList();
  List<FleetTruckModel> get maintenanceTrucks => trucks.where((t) => t.isInMaintenance).toList();

  List<FleetDriverModel> get availableDrivers => drivers.where((d) => d.isAvailable).toList();
  List<FleetDriverModel> get onTripDrivers => drivers.where((d) => d.isOnTrip).toList();
  List<FleetDriverModel> get offDutyDrivers => drivers.where((d) => d.isOffDuty).toList();

  /// Drivers not dedicated to any truck
  List<FleetDriverModel> get unassignedDrivers =>
      drivers.where((d) => d.assignedTruckId == null || d.assignedTruckId!.isEmpty).toList();

  /// Available drivers not dedicated to any truck
  List<FleetDriverModel> get availableUnassignedDrivers =>
      drivers.where((d) => d.isAvailable && (d.assignedTruckId == null || d.assignedTruckId!.isEmpty)).toList();

  /// Trucks with no dedicated driver assigned
  List<FleetTruckModel> get unassignedTrucks =>
      trucks.where((t) => t.assignedDriverId == null || t.assignedDriverId!.isEmpty).toList();

  /// Available trucks with no dedicated driver
  List<FleetTruckModel> get availableUnassignedTrucks =>
      trucks.where((t) => t.isAvailable && (t.assignedDriverId == null || t.assignedDriverId!.isEmpty)).toList();

  // ===========================================================================
  // TRUCK ACTIONS
  // ===========================================================================

  Future<bool> addTruck({
    required String truckName,
    required String licensePlate,
    required String truckType,
    required String capacity,
    String truckModel = '',
    String? assignedDriverId,
    String? assignedDriverName,
    String? assignedDriverPhone,
  }) async {
    final companyId = currentCompanyId;
    if (companyId == null) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'You must be logged in to manage your fleet.');
      return false;
    }

    try {
      isLoading.value = true;
      final docRef = FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('trucks')
          .doc();

      final newTruck = FleetTruckModel(
        id: docRef.id,
        companyId: companyId,
        truckName: truckName.trim(),
        licensePlate: licensePlate.trim().toUpperCase(),
        truckType: truckType,
        truckModel: truckModel.trim(),
        capacity: capacity.trim(),
        status: 'available',
        assignedDriverId: assignedDriverId,
        assignedDriverName: assignedDriverName,
        assignedDriverPhone: assignedDriverPhone,
        createdAt: DateTime.now(),
      );

      await docRef.set(newTruck.toJson());

      // If assigned to a driver, update driver's assignedTruckId
      if (assignedDriverId != null && assignedDriverId.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(assignedDriverId)
            .set({
          'assignedTruckId': docRef.id,
          'assignedTruckPlate': licensePlate.trim().toUpperCase(),
        }, SetOptions(merge: true));
      }

      AvailLoaders.successSnackBar(title: 'Truck Added', message: '${newTruck.truckName} (${newTruck.licensePlate}) added to your fleet!');
      return true;
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error adding truck: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to add truck: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> updateTruck(FleetTruckModel truck, {String? previousDriverId}) async {
    final companyId = currentCompanyId;
    if (companyId == null) return false;

    try {
      isLoading.value = true;
      final batch = FirebaseFirestore.instance.batch();

      // 1. Update truck document (set merge is safe against missing doc)
      final truckRef = FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('trucks')
          .doc(truck.id);
      batch.set(truckRef, truck.toUpdateJson(), SetOptions(merge: true));

      // 2. If previous driver changed or was removed, unassign old driver safely
      if (previousDriverId != null && previousDriverId.isNotEmpty && previousDriverId != truck.assignedDriverId) {
        final oldDriverRef = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(previousDriverId);
        final oldSnap = await oldDriverRef.get();
        if (oldSnap.exists) {
          batch.set(oldDriverRef, {
            'assignedTruckId': FieldValue.delete(),
            'assignedTruckPlate': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }

      // 3. If new driver assigned, link new driver
      if (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty) {
        final newDriverRef = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(truck.assignedDriverId);
        batch.set(newDriverRef, {
          'assignedTruckId': truck.id,
          'assignedTruckPlate': truck.licensePlate,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      await batch.commit();

      AvailLoaders.successSnackBar(title: 'Updated', message: 'Truck details updated successfully.');
      return true;
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error updating truck: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to update truck: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  /// Explicitly unassign a driver from a truck
  Future<bool> unassignDriverFromTruck(String truckId) async {
    final companyId = currentCompanyId;
    if (companyId == null) return false;

    try {
      isLoading.value = true;
      final truck = trucks.firstWhereOrNull((t) => t.id == truckId);
      final driverId = truck?.assignedDriverId;

      final batch = FirebaseFirestore.instance.batch();

      // Clear truck assignment fields using set with merge so it never throws NOT_FOUND
      final truckRef = FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('trucks')
          .doc(truckId);
      batch.set(truckRef, {
        'assignedDriverId': FieldValue.delete(),
        'assignedDriverName': FieldValue.delete(),
        'assignedDriverPhone': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Clear driver assignment fields only if the driver document exists in Firestore
      if (driverId != null && driverId.isNotEmpty) {
        final driverRef = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('fleet_drivers')
            .doc(driverId);
        final dSnap = await driverRef.get();
        if (dSnap.exists) {
          batch.set(driverRef, {
            'assignedTruckId': FieldValue.delete(),
            'assignedTruckPlate': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }

      await batch.commit();

      AvailLoaders.successSnackBar(
        title: 'Driver Unassigned',
        message: 'Driver was successfully unassigned from ${truck?.truckName ?? "the truck"}. It is now a floating pool truck.',
      );
      return true;
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error unassigning driver: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to unassign driver: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> toggleTruckMaintenance(FleetTruckModel truck) async {
    final companyId = currentCompanyId;
    if (companyId == null) return;

    try {
      final newStatus = truck.isInMaintenance ? 'available' : 'maintenance';
      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('trucks')
          .doc(truck.id)
          .set({'status': newStatus, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));

      AvailLoaders.successSnackBar(
        title: 'Status Updated',
        message: '${truck.truckName} is now ${newStatus == 'maintenance' ? 'marked for maintenance' : 'available for trips'}.',
      );
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error updating truck maintenance: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to update truck status: $e');
    }
  }

  Future<void> deleteTruck(String truckId) async {
    final companyId = currentCompanyId;
    if (companyId == null) return;

    try {
      final truck = trucks.firstWhereOrNull((t) => t.id == truckId);
      if (truck?.assignedDriverId != null && truck!.assignedDriverId!.isNotEmpty) {
        try {
          final dRef = FirebaseFirestore.instance
              .collection('drivers')
              .doc(companyId)
              .collection('fleet_drivers')
              .doc(truck.assignedDriverId);
          final dSnap = await dRef.get();
          if (dSnap.exists) {
            await dRef.set({
              'assignedTruckId': FieldValue.delete(),
              'assignedTruckPlate': FieldValue.delete(),
            }, SetOptions(merge: true));
          }
        } catch (_) {}
      }

      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('trucks')
          .doc(truckId)
          .delete();

      AvailLoaders.successSnackBar(title: 'Truck Removed', message: 'The vehicle was removed from your fleet.');
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error removing truck: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to remove truck: $e');
    }
  }

  // ===========================================================================
  // DRIVER ACTIONS
  // ===========================================================================

  Future<bool> addDriver({
    required String fullName,
    required String phoneNumber,
    required String licenseNumber,
    required String licenseClass,
    String pin = '123456',
    String? assignedTruckId,
    String? assignedTruckPlate,
  }) async {
    final companyId = currentCompanyId;
    if (companyId == null) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'You must be logged in to manage your fleet.');
      return false;
    }

    try {
      isLoading.value = true;
      final docRef = FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('fleet_drivers')
          .doc();

      final newDriver = FleetDriverModel(
        id: docRef.id,
        companyId: companyId,
        fullName: fullName.trim(),
        phoneNumber: phoneNumber.trim(),
        licenseNumber: licenseNumber.trim().toUpperCase(),
        licenseClass: licenseClass.trim(),
        status: 'available',
        pin: pin.trim().isEmpty ? '123456' : pin.trim(),
        assignedTruckId: assignedTruckId,
        assignedTruckPlate: assignedTruckPlate,
        createdAt: DateTime.now(),
      );

      await docRef.set(newDriver.toJson());

      // If assigned to a truck, link the truck to this driver
      if (assignedTruckId != null && assignedTruckId.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('trucks')
            .doc(assignedTruckId)
            .set({
          'assignedDriverId': docRef.id,
          'assignedDriverName': fullName.trim(),
          'assignedDriverPhone': phoneNumber.trim(),
        }, SetOptions(merge: true));
      }

      AvailLoaders.successSnackBar(title: 'Driver Added', message: '${newDriver.fullName} added to your roster!');
      return true;
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error adding driver: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to add driver: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> updateDriver(FleetDriverModel driver, {String? previousTruckId}) async {
    final companyId = currentCompanyId;
    if (companyId == null) return false;

    try {
      isLoading.value = true;
      final batch = FirebaseFirestore.instance.batch();

      // 1. Update driver doc (set merge is safe against missing doc)
      final existingDriver = drivers.firstWhereOrNull((d) => d.id == driver.id);
      final updatePayload = driver.toUpdateJson();
      if (existingDriver != null && existingDriver.pin.trim() != driver.pin.trim()) {
        // Clear server-side scrypt hash when owner changes PIN so companyDriverLogin re-hashes the new PIN
        updatePayload['pinHash'] = FieldValue.delete();
      }
      final driverRef = FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('fleet_drivers')
          .doc(driver.id);
      batch.set(driverRef, updatePayload, SetOptions(merge: true));

      // 2. If previous truck changed or removed, unassign old truck safely
      if (previousTruckId != null && previousTruckId.isNotEmpty && previousTruckId != driver.assignedTruckId) {
        final oldTruckRef = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('trucks')
            .doc(previousTruckId);
        final oldTSnap = await oldTruckRef.get();
        if (oldTSnap.exists) {
          batch.set(oldTruckRef, {
            'assignedDriverId': FieldValue.delete(),
            'assignedDriverName': FieldValue.delete(),
            'assignedDriverPhone': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }

      // 3. If new truck assigned, link new truck
      if (driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty) {
        final newTruckRef = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('trucks')
            .doc(driver.assignedTruckId);
        batch.set(newTruckRef, {
          'assignedDriverId': driver.id,
          'assignedDriverName': driver.fullName,
          'assignedDriverPhone': driver.phoneNumber,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      await batch.commit();

      AvailLoaders.successSnackBar(title: 'Updated', message: 'Driver details updated.');
      return true;
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error updating driver: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to update driver: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  /// Explicitly unassign a truck from a driver
  Future<bool> unassignTruckFromDriver(String driverId) async {
    final companyId = currentCompanyId;
    if (companyId == null) return false;

    try {
      isLoading.value = true;
      final driver = drivers.firstWhereOrNull((d) => d.id == driverId);
      final truckId = driver?.assignedTruckId;

      final batch = FirebaseFirestore.instance.batch();

      // Clear driver assignment fields using set with merge so it never throws NOT_FOUND
      final driverRef = FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('fleet_drivers')
          .doc(driverId);
      batch.set(driverRef, {
        'assignedTruckId': FieldValue.delete(),
        'assignedTruckPlate': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Clear truck assignment fields if truck document exists
      if (truckId != null && truckId.isNotEmpty) {
        final truckRef = FirebaseFirestore.instance
            .collection('drivers')
            .doc(companyId)
            .collection('trucks')
            .doc(truckId);
        final tSnap = await truckRef.get();
        if (tSnap.exists) {
          batch.set(truckRef, {
            'assignedDriverId': FieldValue.delete(),
            'assignedDriverName': FieldValue.delete(),
            'assignedDriverPhone': FieldValue.delete(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }

      await batch.commit();

      AvailLoaders.successSnackBar(
        title: 'Vehicle Unassigned',
        message: 'Vehicle was successfully unassigned from ${driver?.fullName ?? "the driver"}. Driver is now a floating pool driver.',
      );
      return true;
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error unassigning truck: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to unassign truck: $e');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> toggleDriverStatus(FleetDriverModel driver) async {
    final companyId = currentCompanyId;
    if (companyId == null) return;

    try {
      final newStatus = driver.isOffDuty ? 'available' : 'off_duty';
      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('fleet_drivers')
          .doc(driver.id)
          .set({'status': newStatus, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));

      AvailLoaders.successSnackBar(
        title: 'Status Updated',
        message: '${driver.fullName} is now marked ${newStatus == 'off_duty' ? 'Off Duty' : 'Available'}.',
      );
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error toggling driver status: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to update driver status: $e');
    }
  }

  Future<void> deleteDriver(String driverId) async {
    final companyId = currentCompanyId;
    if (companyId == null) return;

    try {
      final driver = drivers.firstWhereOrNull((d) => d.id == driverId);
      if (driver?.assignedTruckId != null && driver!.assignedTruckId!.isNotEmpty) {
        try {
          final tRef = FirebaseFirestore.instance
              .collection('drivers')
              .doc(companyId)
              .collection('trucks')
              .doc(driver.assignedTruckId);
          final tSnap = await tRef.get();
          if (tSnap.exists) {
            await tRef.set({
              'assignedDriverId': FieldValue.delete(),
              'assignedDriverName': FieldValue.delete(),
              'assignedDriverPhone': FieldValue.delete(),
            }, SetOptions(merge: true));
          }
        } catch (_) {}
      }

      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('fleet_drivers')
          .doc(driverId)
          .delete();

      AvailLoaders.successSnackBar(title: 'Driver Removed', message: 'Driver removed from your roster.');
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error removing driver: $e');
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to remove driver: $e');
    }
  }

  /// Reconcile and recover any fleet trucks or drivers that are marked 'on_trip'
  /// when their associated booking is already cancelled, delivered, or no longer active.
  /// Also reconciles orphaned driver/truck pairings if one side was deleted or missing.
  Future<void> reconcileFleetStatus() async {
    final companyId = currentCompanyId;
    if (companyId == null || companyId.isEmpty) return;

    try {
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
      bool hasRepairs = false;

      // 1. Reconcile Trucks
      for (final truck in trucks) {
        if (!truck.isOnTrip) continue;
        bool shouldReset = false;

        if (truck.currentBookingId == null || truck.currentBookingId!.isEmpty) {
          shouldReset = true;
        } else {
          try {
            final snap = await db.collection('bookings').doc(truck.currentBookingId).get();
            if (!snap.exists) {
              shouldReset = true;
            } else {
              final bStatus = (snap.data()?['status'] ?? '').toString().toLowerCase().trim();
              if (bStatus == 'cancelled' || bStatus == 'delivered' || bStatus == 'completed' || bStatus == 'pending') {
                shouldReset = true;
              }
            }
          } catch (_) {
            shouldReset = true;
          }
        }

        if (shouldReset) {
          final ref = db.collection('drivers').doc(companyId).collection('trucks').doc(truck.id);
          batch.set(ref, {
            'status': 'available',
            'currentBookingId': null,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          hasRepairs = true;
        }
      }

      // 2. Reconcile Drivers
      for (final drv in drivers) {
        if (!drv.isOnTrip) continue;
        bool shouldReset = false;

        if (drv.currentBookingId == null || drv.currentBookingId!.isEmpty) {
          shouldReset = true;
        } else {
          try {
            final snap = await db.collection('bookings').doc(drv.currentBookingId).get();
            if (!snap.exists) {
              shouldReset = true;
            } else {
              final bStatus = (snap.data()?['status'] ?? '').toString().toLowerCase().trim();
              if (bStatus == 'cancelled' || bStatus == 'delivered' || bStatus == 'completed' || bStatus == 'pending') {
                shouldReset = true;
              }
            }
          } catch (_) {
            shouldReset = true;
          }
        }

        if (shouldReset) {
          final ref = db.collection('drivers').doc(companyId).collection('fleet_drivers').doc(drv.id);
          batch.set(ref, {
            'status': 'available',
            'currentBookingId': null,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          hasRepairs = true;
        }
      }

      // 3. Reconcile Orphaned Truck-Driver Pairings (if referenced driver or truck was deleted)
      for (final truck in trucks) {
        if (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty) {
          final driverExists = drivers.any((d) => d.id == truck.assignedDriverId);
          if (!driverExists) {
            try {
              final drvDoc = await db
                  .collection('drivers')
                  .doc(companyId)
                  .collection('fleet_drivers')
                  .doc(truck.assignedDriverId)
                  .get();
              if (!drvDoc.exists) {
                final truckRef = db.collection('drivers').doc(companyId).collection('trucks').doc(truck.id);
                batch.set(truckRef, {
                  'assignedDriverId': FieldValue.delete(),
                  'assignedDriverName': FieldValue.delete(),
                  'assignedDriverPhone': FieldValue.delete(),
                  'updatedAt': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true));
                hasRepairs = true;
              }
            } catch (_) {}
          }
        }
      }

      for (final drv in drivers) {
        if (drv.assignedTruckId != null && drv.assignedTruckId!.isNotEmpty) {
          final truckExists = trucks.any((t) => t.id == drv.assignedTruckId);
          if (!truckExists) {
            try {
              final trkDoc = await db
                  .collection('drivers')
                  .doc(companyId)
                  .collection('trucks')
                  .doc(drv.assignedTruckId)
                  .get();
              if (!trkDoc.exists) {
                final driverRef = db.collection('drivers').doc(companyId).collection('fleet_drivers').doc(drv.id);
                batch.set(driverRef, {
                  'assignedTruckId': FieldValue.delete(),
                  'assignedTruckPlate': FieldValue.delete(),
                  'updatedAt': FieldValue.serverTimestamp(),
                }, SetOptions(merge: true));
                hasRepairs = true;
              }
            } catch (_) {}
          }
        }
      }

      if (hasRepairs) {
        await batch.commit();
        debugPrint('[FLEET CONTROLLER] Reconciled and released stale fleet resources back to available.');
      }
    } catch (e) {
      debugPrint('[FLEET CONTROLLER] Error during fleet status reconciliation: $e');
    }
  }

  /// Manually reset a truck status back to 'available'
  Future<void> resetTruckStatus(String truckId) async {
    final companyId = currentCompanyId;
    if (companyId == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('trucks')
          .doc(truckId)
          .set({
        'status': 'available',
        'currentBookingId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      AvailLoaders.successSnackBar(title: 'Status Reset', message: 'Truck is now available.');
    } catch (e) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to reset truck status: $e');
    }
  }

  /// Manually reset a driver status back to 'available'
  Future<void> resetDriverStatus(String driverId) async {
    final companyId = currentCompanyId;
    if (companyId == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('drivers')
          .doc(companyId)
          .collection('fleet_drivers')
          .doc(driverId)
          .set({
        'status': 'available',
        'currentBookingId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      AvailLoaders.successSnackBar(title: 'Status Reset', message: 'Driver is now available.');
    } catch (e) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to reset driver status: $e');
    }
  }
}
