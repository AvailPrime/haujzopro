import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../features/authentication/models/driver_model.dart';
import '../../../features/shop/controllers/driver/driver_dashboard_controller.dart';
import '../../../features/shop/controllers/active_jobs_controller.dart';
import '../../../routes/routes.dart';

class AuthenticationRepository extends GetxController {
  static AuthenticationRepository get instance => Get.find();

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final deviceStorage = GetStorage();

  double _lastValidHeading = 0.0;
  LatLng? _lastLocation;

  late final Rx<User?> firebaseUser;

  User? get authUser => _auth.currentUser;

  bool isSplashFinished = true;

  @override
  void onReady() {
    super.onReady();
    firebaseUser = Rx<User?>(_auth.currentUser);
    firebaseUser.bindStream(_auth.authStateChanges());
    ever(firebaseUser, screenRedirect);
    screenRedirect(firebaseUser.value);
  }

  /// Redirect Driver based on Auth State
  void screenRedirect(User? user, {bool allowFromSplash = false}) {
    if (deviceStorage.read('is_company_driver') == true) {
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
      return;
    }

    if (user == null) {
      if (Get.currentRoute != AvailRoutes.signIn) {
        Get.offAllNamed(AvailRoutes.signIn);
      }
    } else {
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    }
  }

  /// Register Driver
  Future<UserCredential> registerWithEmailAndPassword(String email, String password) async {
    try {
      return await _auth.createUserWithEmailAndPassword(email: email, password: password);
    } catch (e) {
      throw 'Registration failed: $e';
    }
  }

  /// Login Driver
  Future<UserCredential> loginWithEmailAndPassword(String email, String password) async {
    try {
      return await _auth.signInWithEmailAndPassword(email: email, password: password);
    } catch (e) {
      throw 'Login failed: $e';
    }
  }

  /// Logout Driver
  Future<void> logout() async {
    try {
      await updateDriverStatus('offline');
      deviceStorage.remove('is_company_driver');
      deviceStorage.remove('company_driver_id');
      deviceStorage.remove('company_id');
      deviceStorage.remove('company_name');
      deviceStorage.remove('company_driver_name');
      deviceStorage.remove('company_driver_phone');
      deviceStorage.remove('company_driver_truck_plate');
      deviceStorage.remove('company_driver_truck_id');
      deviceStorage.remove('company_driver_license');
      deviceStorage.remove('company_driver_current_booking_id');
      deviceStorage.remove('company_phone');
      deviceStorage.remove('cached_active_jobs_v1');

      if (Get.isRegistered<DriverDashboardController>()) {
        Get.find<DriverDashboardController>().resetOnLogout();
      }
      if (Get.isRegistered<ActiveJobsController>()) {
        Get.find<ActiveJobsController>().activeBookings.clear();
        Get.find<ActiveJobsController>().allBookings.clear();
        Get.find<ActiveJobsController>().completedBookings.clear();
      }

      if (_auth.currentUser != null) {
        await _auth.signOut();
      } else {
        if (Get.currentRoute != AvailRoutes.signIn) {
          Get.offAllNamed(AvailRoutes.signIn);
        }
      }
    } catch (e) {
      throw 'Logout failed: $e';
    }
  }

  /// Permanently Delete Driver Account while Preserving Audit, Vehicle & Ledger Records
  Future<void> deleteAccount({String? password, String? reason, String? notes}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw 'No authenticated account found.';
    }

    final uid = user.uid;
    final email = user.email ?? '';

    // 1. Re-authenticate if password is provided (verify credentials before modifying data)
    if (password != null && password.isNotEmpty && email.isNotEmpty) {
      final cred = EmailAuthProvider.credential(email: email, password: password);
      await user.reauthenticateWithCredential(cred);
    }

    // 2. Fetch current driver snapshot so we can log a complete audit record
    final driverSnapshot = await fetchDriverDetails();

    // 3. Log permanent deletion audit record in account_deletion_requests
    try {
      await _db.collection('account_deletion_requests').add({
        'driverId': uid,
        'email': email.isNotEmpty ? email : (driverSnapshot?.email ?? ''),
        'reason': (reason != null && reason.trim().isNotEmpty)
            ? reason.trim()
            : 'Self-service immediate account deletion',
        'notes': (notes ?? '').trim(),
        'status': 'completed',
        'requestedAt': FieldValue.serverTimestamp(),
        'platform': 'Haujzo Pro',
      });
    } catch (_) {}

    // 4. Remove live RTDB tracking node & public map telemetry so driver disappears from live dispatch
    try {
      await FirebaseDatabase.instance.ref('drivers_live/$uid').remove();
    } catch (_) {}

    try {
      await _db.collection('drivers_public').doc(uid).delete();
    } catch (_) {}

    // 5. Purge sensitive saved payout wallets & push notifications
    //    (Note: `transactions` and `cancelled_trips` subcollections are intentionally retained for financial/waybill audit)
    for (final sub in ['payment_methods', 'notifications']) {
      try {
        final snap = await _db.collection('drivers').doc(uid).collection(sub).get();
        for (final doc in snap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}
    }

    // 6. Archive primary `drivers/$uid` & `Users/$uid` documents:
    //    - Preserves: basic identity/contact snapshot (name, phone, email, companyName),
    //      vehicle & license details (licensePlate, licenseNumber, vehicleType, vehicleModel),
    //      and trip/financial totals (completedTrips, completedTripsCount, totalGrossEarnings, totalCommissionPaid, rating).
    //    - Clears: live GPS coordinates, FCM/device push tokens, profile picture, and sets status='offline' & deletionRequested=true.
    final archiveUpdate = <String, dynamic>{
      'status': 'offline',
      'isOnline': false,
      'deletionRequested': true,
      'deletionRequestedAt': FieldValue.serverTimestamp(),
      'currentLocation': null,
      'fcmToken': '',
      'deviceToken': '',
      'profilePicture': '',
      'updatedAt': FieldValue.serverTimestamp(),
    };

    try {
      await _db.collection('drivers').doc(uid).set(archiveUpdate, SetOptions(merge: true));
    } catch (_) {}

    try {
      await _db.collection('Users').doc(uid).set(archiveUpdate, SetOptions(merge: true));
    } catch (_) {}

    // 7. Delete Firebase Auth User (throws FirebaseAuthException('requires-recent-login') if session is stale)
    await user.delete();

    // 8. Clear local storage & controllers
    deviceStorage.remove('is_company_driver');
    deviceStorage.remove('company_driver_id');
    deviceStorage.remove('company_id');
    deviceStorage.remove('company_name');
    deviceStorage.remove('company_driver_name');
    deviceStorage.remove('company_driver_phone');
    deviceStorage.remove('company_driver_truck_plate');
    deviceStorage.remove('company_driver_truck_id');
    deviceStorage.remove('company_driver_license');
    deviceStorage.remove('company_driver_current_booking_id');
    deviceStorage.remove('company_phone');
    deviceStorage.remove('cached_active_jobs_v1');

    if (Get.isRegistered<DriverDashboardController>()) {
      Get.find<DriverDashboardController>().resetOnLogout();
    }
    if (Get.isRegistered<ActiveJobsController>()) {
      Get.find<ActiveJobsController>().activeBookings.clear();
      Get.find<ActiveJobsController>().allBookings.clear();
      Get.find<ActiveJobsController>().completedBookings.clear();
    }

    if (Get.currentRoute != AvailRoutes.signIn) {
      Get.offAllNamed(AvailRoutes.signIn);
    }
  }

  /// Save Driver Record in Firestore
  Future<void> saveDriverRecord(DriverModel driver) async {
    try {
      await _db.collection('Users').doc(driver.id).set(driver.toJson(), SetOptions(merge: true));
      await _db.collection('drivers').doc(driver.id).set(driver.toJson(), SetOptions(merge: true));
    } catch (e) {
      throw 'Failed to save driver details: $e';
    }
  }

  /// Fetch Current Driver Details across 'Users' & 'drivers' Firestore Collections
  Future<DriverModel?> fetchDriverDetails() async {
    try {
      // Check if logged in as a Company Driver (Phone + PIN)
      if (deviceStorage.read('is_company_driver') == true) {
        final driverId = (deviceStorage.read('company_driver_id') ?? '').toString();
        final driverName = (deviceStorage.read('company_driver_name') ?? 'Fleet Driver').toString();
        final driverPhone = (deviceStorage.read('company_driver_phone') ?? '').toString();
        final truckPlate = (deviceStorage.read('company_driver_truck_plate') ?? '').toString();
        final companyName = (deviceStorage.read('company_name') ?? 'Fleet Company').toString();
        final licenseNum = (deviceStorage.read('company_driver_license') ?? '').toString();

        final nameParts = driverName.split(' ');
        final firstName = nameParts.isNotEmpty ? nameParts.first : 'Fleet';
        final lastName = nameParts.length > 1 ? nameParts.sublist(1).join(' ') : 'Driver';

        return DriverModel(
          id: driverId.isNotEmpty ? driverId : (authUser?.uid ?? 'driver'),
          firstName: firstName,
          lastName: lastName,
          email: '$driverPhone@fleet.local',
          phoneNumber: driverPhone,
          licensePlate: truckPlate,
          licenseNumber: licenseNum,
          vehicleType: 'truck',
          status: 'online',
          accountType: 'driver',
          companyName: companyName,
          diditVerified: true,
          adminApprovalStatus: 'approved',
        );
      }

      final uid = authUser?.uid;
      if (uid == null) return null;

      final driverDoc = await _db.collection('drivers').doc(uid).get();
      if (driverDoc.exists && driverDoc.data() != null) {
        return DriverModel.fromSnapshot(driverDoc);
      }

      final doc = await _db.collection('Users').doc(uid).get();
      if (doc.exists && doc.data() != null) {
        return DriverModel.fromSnapshot(doc);
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Update Driver Details in Firestore
  Future<void> updateDriverProfile(Map<String, dynamic> updateData) async {
    try {
      final uid = authUser?.uid;
      if (uid != null) {
        await _db.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
        await _db.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));
      }
    } catch (e) {
      throw 'Failed to update profile: $e';
    }
  }

  /// Update Online / Offline status
  Future<void> updateDriverStatus(String status) async {
    try {
      final uid = authUser?.uid;
      if (uid != null) {
        await _db.collection('Users').doc(uid).set({'status': status}, SetOptions(merge: true));
        await _db.collection('drivers').doc(uid).set({'status': status}, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  /// Update Driver GeoPoint Location for Real-Time Tracking
  Future<void> updateDriverLocation(GeoPoint location, {double heading = 0.0, String? activeBookingId}) async {
    try {
      final uid = authUser?.uid;
      if (uid != null) {
        double effectiveHeading = heading;
        final double newLat = location.latitude;
        final double newLng = location.longitude;

        if (effectiveHeading == 0.0 || effectiveHeading.isNaN || effectiveHeading < 0) {
          if (_lastLocation != null) {
            final double distMeters = Geolocator.distanceBetween(
              _lastLocation!.latitude,
              _lastLocation!.longitude,
              newLat,
              newLng,
            );
            if (distMeters >= 1.0) {
              effectiveHeading = Geolocator.bearingBetween(
                _lastLocation!.latitude,
                _lastLocation!.longitude,
                newLat,
                newLng,
              );
              _lastValidHeading = effectiveHeading;
            } else {
              effectiveHeading = _lastValidHeading;
            }
          } else {
            effectiveHeading = _lastValidHeading;
          }
        } else {
          _lastValidHeading = effectiveHeading;
        }

        _lastLocation = LatLng(newLat, newLng);

        // 1. High-Speed Sub-50ms Stream to Firebase Realtime Database (node: drivers_live/$uid)
        try {
          final rtdbRef = FirebaseDatabase.instance.ref('drivers_live/$uid');
          rtdbRef.set({
            'lat': newLat,
            'lng': newLng,
            'heading': effectiveHeading,
            'bearing': effectiveHeading,
            'activeBookingId': activeBookingId ?? '',
            'updatedAt': ServerValue.timestamp,
          }).then((_) {
            if (kDebugMode) {
              print('[RTDB LIVE] Updated drivers_live/$uid -> ($newLat, $newLng)');
            }
          }).catchError((e) {
            if (kDebugMode) {
              print('[RTDB ERROR] Failed writing drivers_live/$uid: $e');
            }
          });
        } on MissingPluginException catch (e) {
          if (kDebugMode) print('[RTDB MISSING PLUGIN] $e');
        } catch (e) {
          if (kDebugMode) print('[RTDB WRITE ERROR] $e');
        }

        // 2. Cloud Firestore Background Document Sync (drivers_public is designed for non-PII live telemetry)
        try {
          await _db.collection('drivers_public').doc(uid).set({
            'id': uid,
            'driverId': uid,
            'status': 'online',
            'isOnline': true,
            'currentLocation': location,
            'heading': effectiveHeading,
            'bearing': effectiveHeading,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (_) {}

        if (activeBookingId != null && activeBookingId.isNotEmpty) {
          try {
            await _db.collection('bookings').doc(activeBookingId).update({
              'driverLocation': location,
              'driverHeading': effectiveHeading,
              'driverBearing': effectiveHeading,
              'lastUpdated': FieldValue.serverTimestamp(),
            });
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
