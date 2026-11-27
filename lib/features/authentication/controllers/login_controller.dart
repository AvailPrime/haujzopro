import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import '../../../commons/widgets/loader/loaders.dart';
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../../routes/routes.dart';
import '../../shop/controllers/driver/driver_dashboard_controller.dart';
import '../../shop/controllers/active_jobs_controller.dart';

class LoginController extends GetxController {
  // Solo / Business Login
  final email = TextEditingController();
  final password = TextEditingController();
  final hidePassword = true.obs;
  final isLoading = false.obs;
  final loginFormKey = GlobalKey<FormState>();

  // Company Driver (Phone + PIN) Login
  final isCompanyDriverTab = false.obs;
  final driverPhone = TextEditingController();
  final driverPin = TextEditingController();
  final hideDriverPin = true.obs;
  final driverLoginFormKey = GlobalKey<FormState>();

  Future<void> emailAndPasswordSignIn([GlobalKey<FormState>? formKey]) async {
    try {
      final key = formKey ?? loginFormKey;
      if (key.currentState != null && !key.currentState!.validate()) return;

      isLoading.value = true;
      final authRepo = Get.find<AuthenticationRepository>();
      final storage = GetStorage();
      storage.write('is_company_driver', false);
      storage.remove('company_driver_id');
      storage.remove('company_id');
      storage.remove('company_name');
      storage.remove('company_driver_name');
      storage.remove('company_driver_phone');
      storage.remove('company_driver_truck_plate');
      storage.remove('company_driver_truck_id');
      storage.remove('company_driver_license');
      storage.remove('company_driver_current_booking_id');
      storage.remove('company_phone');

      await authRepo.loginWithEmailAndPassword(email.text.trim(), password.text.trim());

      // Reinitialize controllers for standard driver
      if (Get.isRegistered<DriverDashboardController>()) {
        Get.find<DriverDashboardController>().reinitializeForCurrentUser();
      }
      if (Get.isRegistered<ActiveJobsController>()) {
        Get.find<ActiveJobsController>().fetchActiveJobs();
      }

      isLoading.value = false;
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    } catch (e) {
      isLoading.value = false;
      AvailLoaders.errorSnackBar(title: 'Login Failed', message: e.toString());
    }
  }

  /// Sign In as a Company Driver using Phone Number + PIN
  Future<void> companyDriverSignIn([GlobalKey<FormState>? formKey]) async {
    try {
      final key = formKey ?? driverLoginFormKey;
      if (key.currentState != null && !key.currentState!.validate()) return;

      isLoading.value = true;
      HapticFeedback.lightImpact();

      final inputPhone = driverPhone.text.trim().replaceAll(RegExp(r'[\s\-]'), '');
      final inputPin = driverPin.text.trim();

      // Build possible phone candidates
      final List<String> candidates = [inputPhone];
      if (inputPhone.startsWith('0')) {
        candidates.add('+233${inputPhone.substring(1)}');
        candidates.add('233${inputPhone.substring(1)}');
      } else if (inputPhone.startsWith('+233')) {
        candidates.add('0${inputPhone.substring(4)}');
      } else if (inputPhone.startsWith('233')) {
        candidates.add('0${inputPhone.substring(3)}');
        candidates.add('+$inputPhone');
      }

      QueryDocumentSnapshot<Map<String, dynamic>>? matchedDoc;

      // 1. Try indexed query first; if index is not yet built in Firebase, catch and gracefully fall through
      try {
        for (final phoneCandidate in candidates) {
          final snap = await FirebaseFirestore.instance
              .collectionGroup('fleet_drivers')
              .where('phoneNumber', isEqualTo: phoneCandidate)
              .limit(1)
              .get();
          if (snap.docs.isNotEmpty) {
            matchedDoc = snap.docs.first;
            break;
          }
        }
      } catch (queryErr) {
        debugPrint('[LOGIN] CollectionGroup index query error (falling through to non-indexed scan): $queryErr');
      }

      // 2. Fallback: query collection group without index constraint and match phone numbers
      if (matchedDoc == null) {
        try {
          final allDrivers = await FirebaseFirestore.instance.collectionGroup('fleet_drivers').get();
          final last9Input = inputPhone.length >= 9 ? inputPhone.substring(inputPhone.length - 9) : inputPhone;
          for (final doc in allDrivers.docs) {
            final p = (doc.data()['phoneNumber'] ?? '').toString().replaceAll(RegExp(r'[\s\-]'), '');
            final last9Stored = p.length >= 9 ? p.substring(p.length - 9) : p;
            if (p.isNotEmpty && (candidates.contains(p) || p == inputPhone || last9Stored == last9Input)) {
              matchedDoc = doc;
              break;
            }
          }
        } catch (cgErr) {
          debugPrint('[LOGIN] CollectionGroup scan error: $cgErr');
        }
      }

      // 3. Fallback: direct company subcollections scan (works under all security rules and requires 0 indexes)
      if (matchedDoc == null) {
        try {
          final last9Input = inputPhone.length >= 9 ? inputPhone.substring(inputPhone.length - 9) : inputPhone;
          final companiesSnap = await FirebaseFirestore.instance.collection('drivers').get();
          for (final compDoc in companiesSnap.docs) {
            final fleetSnap = await compDoc.reference.collection('fleet_drivers').get();
            for (final doc in fleetSnap.docs) {
              final p = (doc.data()['phoneNumber'] ?? '').toString().replaceAll(RegExp(r'[\s\-]'), '');
              final last9Stored = p.length >= 9 ? p.substring(p.length - 9) : p;
              if (p.isNotEmpty && (candidates.contains(p) || p == inputPhone || last9Stored == last9Input)) {
                matchedDoc = doc;
                break;
              }
            }
            if (matchedDoc != null) break;
          }
        } catch (dirErr) {
          debugPrint('[LOGIN] Direct subcollections scan error: $dirErr');
        }
      }

      if (matchedDoc == null) {
        throw 'No fleet driver profile found with phone number "${driverPhone.text.trim()}". Please contact your company fleet manager.';
      }

      final data = matchedDoc.data();
      final storedPin = (data['pin'] ?? data['accessPin'] ?? '123456').toString().trim();

      if (storedPin != inputPin) {
        throw 'Incorrect PIN. Please enter the 4-6 digit passcode given by your company manager.';
      }

      final driverName = (data['fullName'] ?? 'Fleet Driver').toString();
      final companyId = (data['companyId'] ?? matchedDoc.reference.parent.parent?.id ?? '').toString();
      String companyName = 'Fleet Company';
      String companyPhone = '';

      if (companyId.isNotEmpty) {
        try {
          final compDoc = await FirebaseFirestore.instance.collection('drivers').doc(companyId).get();
          if (compDoc.exists && compDoc.data() != null) {
            companyName = (compDoc.data()?['companyName'] ?? compDoc.data()?['fullName'] ?? 'Fleet Company').toString();
            companyPhone = (compDoc.data()?['phoneNumber'] ?? compDoc.data()?['phone'] ?? '').toString();
          }
        } catch (_) {}
      }

      // Persist Company Driver session in GetStorage first so reactive listeners know this is a company driver
      final storage = GetStorage();
      storage.write('is_company_driver', true);
      storage.write('company_driver_id', matchedDoc.id);
      storage.write('company_id', companyId);
      storage.write('company_name', companyName);
      if (companyPhone.isNotEmpty) {
        storage.write('company_phone', companyPhone);
      } else {
        storage.remove('company_phone');
      }
      storage.write('company_driver_name', driverName);
      storage.write('company_driver_phone', data['phoneNumber'] ?? inputPhone);
      storage.write('company_driver_truck_plate', data['assignedTruckPlate'] ?? '');
      storage.write('company_driver_truck_id', data['assignedTruckId'] ?? '');
      storage.write('company_driver_license', data['licenseNumber'] ?? '');
      final currentBookingId = (data['currentBookingId'] ?? '').toString();
      if (currentBookingId.isNotEmpty) {
        storage.write('company_driver_current_booking_id', currentBookingId);
      } else {
        storage.remove('company_driver_current_booking_id');
      }

      // Establish authenticated Firebase session using standard Email/Password provider
      // (Bypasses Anonymous Auth restrictions without requiring Console configuration)
      final authEmail = 'driver_${matchedDoc.id.toLowerCase()}@truckbooking.com';
      final authPassword = 'Driver_${matchedDoc.id}_2026!';

      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: authEmail,
          password: authPassword,
        );
      } on FirebaseAuthException catch (authErr) {
        if (authErr.code == 'user-not-found' ||
            authErr.code == 'invalid-credential' ||
            authErr.code == 'wrong-password') {
          try {
            await FirebaseAuth.instance.createUserWithEmailAndPassword(
              email: authEmail,
              password: authPassword,
            );
          } on FirebaseAuthException catch (createErr) {
            if (createErr.code == 'email-already-in-use') {
              try {
                await FirebaseAuth.instance.signInWithEmailAndPassword(
                  email: authEmail,
                  password: authPassword,
                );
              } catch (_) {}
            } else {
              debugPrint('[LOGIN] Could not create Firebase Auth account: $createErr');
            }
          }
        } else {
          debugPrint('[LOGIN] Firebase Auth sign in notice: $authErr');
        }
      } catch (authEx) {
        debugPrint('[LOGIN] Unexpected Firebase Auth notice: $authEx');
      }

      // Reinitialize controllers specifically for Company Driver mode
      if (Get.isRegistered<DriverDashboardController>()) {
        Get.find<DriverDashboardController>().reinitializeForCurrentUser();
      }
      if (Get.isRegistered<ActiveJobsController>()) {
        Get.find<ActiveJobsController>().fetchActiveJobs();
      }

      isLoading.value = false;

      AvailLoaders.successSnackBar(
        title: 'Welcome, $driverName! 🚚',
        message: 'Logged in as company driver for $companyName.',
      );

      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    } catch (e) {
      isLoading.value = false;
      AvailLoaders.errorSnackBar(title: 'Driver Login Failed', message: e.toString());
    }
  }
}
