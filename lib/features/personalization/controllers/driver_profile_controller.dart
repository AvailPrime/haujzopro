import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../authentication/models/driver_model.dart';
import '../../shop/controllers/driver_earnings_controller.dart';

class DriverProfileController extends GetxController {
  static DriverProfileController get instance => Get.find();

  final Rx<DriverModel?> driver = Rx<DriverModel?>(null);
  final RxBool isLoading = true.obs;
  final RxBool isSaving = false.obs;
  dynamic _streamSub;

  // Performance Stats
  final RxInt completedTripsCount = 0.obs;
  final RxDouble netEarnings = 0.0.obs;

  @override
  void onInit() {
    super.onInit();
    fetchDriverProfile();
    _startRealtimeStream();
  }

  @override
  void onClose() {
    _streamSub?.cancel();
    super.onClose();
  }

  void _startRealtimeStream() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      _streamSub?.cancel();
      _streamSub = FirebaseFirestore.instance.collection('Users').doc(uid).snapshots().listen((snap) {
        if (snap.exists && snap.data() != null) {
          driver.value = DriverModel.fromSnapshot(snap);
          driver.refresh();
        }
      });
    }
  }

  Future<void> fetchDriverProfile() async {
    isLoading.value = true;
    try {
      final authRepo = Get.find<AuthenticationRepository>();
      final fetchedDriver = await authRepo.fetchDriverDetails();

      if (fetchedDriver != null) {
        driver.value = fetchedDriver;
        completedTripsCount.value = fetchedDriver.completedTrips;

        if (kReleaseMode &&
            fetchedDriver.id.isNotEmpty &&
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS ||
                defaultTargetPlatform == TargetPlatform.macOS)) {
          FirebaseCrashlytics.instance.setUserIdentifier(fetchedDriver.id);
        }
      } else {
        driver.value = DriverModel.empty();
      }

      // Sync stats from DriverEarningsController if registered
      if (Get.isRegistered<DriverEarningsController>()) {
        final earningsCtrl = Get.find<DriverEarningsController>();
        netEarnings.value = earningsCtrl.totalNetEarnings.value;
        if (earningsCtrl.completedTripsCount.value > completedTripsCount.value) {
          completedTripsCount.value = earningsCtrl.completedTripsCount.value;
        }
      }
    } catch (e) {
      if (kDebugMode) print('Error loading driver profile: $e');
    } finally {
      isLoading.value = false;
    }
  }

  /// Upload and update profile photo from Camera or Gallery
  Future<void> uploadProfilePicture(ImageSource source) async {
    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 600,
      );

      if (image == null) return;

      isSaving.value = true;
      Get.dialog(
        const Center(child: CircularProgressIndicator()),
        barrierDismissible: false,
      );

      final file = File(image.path);
      final ref = FirebaseStorage.instance.ref().child('driver_profiles/$uid/profile.jpg');
      await ref.putFile(file);

      final photoUrl = await ref.getDownloadURL();

      final updateData = {
        'profilePicture': photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));

      if (driver.value != null) {
        driver.value!.profilePicture = photoUrl;
        driver.refresh();
      }

      if (Get.isDialogOpen == true) Get.back();

      Get.snackbar(
        'Photo Updated',
        'Your profile photo has been updated successfully.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );
    } catch (e) {
      if (Get.isDialogOpen == true) Get.back();
      if (kDebugMode) print('Error uploading profile image: $e');

      String errorMsg = 'Failed to upload photo: $e';
      if (e.toString().contains('channel-error') || e.toString().contains('MissingPluginException')) {
        errorMsg = 'Newly added plugin needs a full app build. Please stop and re-run the app to use native camera/gallery picking, or paste image URL.';
      }

      Get.snackbar(
        'Upload Notice',
        errorMsg,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade900,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
    } finally {
      isSaving.value = false;
    }
  }

  /// Update Profile Picture with direct URL
  Future<bool> updateProfilePictureUrl(String photoUrl) async {
    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || photoUrl.trim().isEmpty) return false;

    isSaving.value = true;
    try {
      final updateData = {
        'profilePicture': photoUrl.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));

      if (driver.value != null) {
        driver.value!.profilePicture = photoUrl.trim();
        driver.refresh();
      }

      Get.snackbar('Photo Updated', 'Profile photo URL updated successfully.', snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.green, colorText: Colors.white);
      return true;
    } catch (e) {
      Get.snackbar('Error', 'Failed to update photo URL: $e', snackPosition: SnackPosition.BOTTOM);
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  /// Remove profile photo
  Future<void> removeProfilePicture() async {
    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      isSaving.value = true;
      final updateData = {
        'profilePicture': '',
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));

      if (driver.value != null) {
        driver.value!.profilePicture = '';
        driver.refresh();
      }

      Get.snackbar('Photo Removed', 'Profile photo removed successfully.', snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      Get.snackbar('Error', 'Failed to remove photo: $e', snackPosition: SnackPosition.BOTTOM);
    } finally {
      isSaving.value = false;
    }
  }

  /// Update Commercial Driving License Number directly
  Future<bool> updateLicenseNumber(String newLicenseNo) async {
    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || newLicenseNo.trim().isEmpty) return false;

    isSaving.value = true;
    try {
      final updateData = {
        'licenseNumber': newLicenseNo.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));

      if (driver.value != null) {
        driver.value!.licenseNumber = newLicenseNo.trim();
        driver.refresh();
      }

      Get.snackbar(
        'License Saved',
        'Commercial Driving License number updated successfully.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
      );

      return true;
    } catch (e) {
      Get.snackbar('Error', 'Failed to update license number: $e', snackPosition: SnackPosition.BOTTOM);
      return false;
    } finally {
      isSaving.value = false;
    }
  }

  /// Update Full Driver or Company Profile in Firestore
  Future<bool> updateProfileDetails({
    required String firstName,
    required String lastName,
    required String phone,
    String licensePlate = '',
    String licenseNumber = '',
    String vehicleModel = '',
    String vehicleType = 'truck',
    String? emergencyContact,
    String? companyName,
    String? registrationNumber,
    String? businessAddress,
  }) async {
    isSaving.value = true;
    try {
      final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return false;

      final updateData = <String, dynamic>{
        'firstName': firstName,
        'lastName': lastName,
        'phoneNumber': phone,
        'licensePlate': licensePlate,
        'licenseNumber': licenseNumber,
        'vehicleModel': vehicleModel,
        'vehicleType': vehicleType,
        'emergencyContact': emergencyContact ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (companyName != null) updateData['companyName'] = companyName;
      if (registrationNumber != null) updateData['registrationNumber'] = registrationNumber;
      if (businessAddress != null) updateData['businessAddress'] = businessAddress;

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));

      // Refresh local driver model
      if (driver.value != null) {
        driver.value!.firstName = firstName;
        driver.value!.lastName = lastName;
        driver.value!.phoneNumber = phone;
        driver.value!.licensePlate = licensePlate;
        driver.value!.licenseNumber = licenseNumber;
        driver.value!.vehicleModel = vehicleModel;
        driver.value!.vehicleType = vehicleType;
        if (companyName != null) driver.value!.companyName = companyName;
        if (registrationNumber != null) driver.value!.registrationNumber = registrationNumber;
        if (businessAddress != null) driver.value!.businessAddress = businessAddress;
        driver.refresh();
      }

      Get.snackbar(
        'Profile Updated',
        'Your profile details have been saved successfully.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green,
        colorText: Colors.white,
        duration: const Duration(seconds: 3),
      );

      return true;
    } catch (e) {
      Get.snackbar('Update Error', 'Failed to update profile: $e', snackPosition: SnackPosition.BOTTOM);
      return false;
    } finally {
      isSaving.value = false;
    }
  }
}
