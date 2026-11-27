import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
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
  dynamic _fallbackUserStreamSub;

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
    _fallbackUserStreamSub?.cancel();
    super.onClose();
  }

  void _startRealtimeStream() {
    if (GetStorage().read('is_company_driver') == true) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      _streamSub?.cancel();
      _fallbackUserStreamSub?.cancel();

      // Primary driver profile lives in `drivers/{uid}` (matches AuthenticationRepository.fetchDriverDetails)
      _streamSub = FirebaseFirestore.instance.collection('drivers').doc(uid).snapshots().listen(
        (snap) {
          if (snap.exists && snap.data() != null) {
            driver.value = DriverModel.fromSnapshot(snap);
            driver.refresh();
          } else {
            _listenToFallbackUsersDoc(uid);
          }
        },
        onError: (e) {
          if (kDebugMode) debugPrint('[PROFILE STREAM] drivers/$uid error: $e');
          _listenToFallbackUsersDoc(uid);
        },
      );
    }
  }

  void _listenToFallbackUsersDoc(String uid) {
    if (_fallbackUserStreamSub != null) return;
    _fallbackUserStreamSub = FirebaseFirestore.instance.collection('Users').doc(uid).snapshots().listen(
      (snap) {
        if (snap.exists && snap.data() != null && (driver.value == null || driver.value!.id.isEmpty)) {
          driver.value = DriverModel.fromSnapshot(snap);
          driver.refresh();
        }
      },
      onError: (_) {},
    );
  }

  String? _resolveAuthUid() {
    if (GetStorage().read('is_company_driver') == true) return null;
    final uid = AuthenticationRepository.instance.authUser?.uid ?? FirebaseAuth.instance.currentUser?.uid;
    return (uid != null && uid.isNotEmpty) ? uid : null;
  }

  /// Persists changed fields to primary `drivers/{uid}` first, then mirrors to existing `Users/{uid}` without
  /// failing the whole operation if the secondary mirror doc is absent or restricted.
  Future<void> _persistProfileFields(String uid, Map<String, dynamic> updateData) async {
    final db = FirebaseFirestore.instance;
    final driverRef = db.collection('drivers').doc(uid);
    final userRef = db.collection('Users').doc(uid);

    bool wrotePrimary = false;
    Object? primaryError;

    try {
      final driverSnap = await driverRef.get();
      if (driverSnap.exists) {
        await driverRef.update(updateData);
      } else {
        await driverRef.set(updateData, SetOptions(merge: true));
      }
      wrotePrimary = true;
    } catch (e) {
      primaryError = e;
      if (kDebugMode) debugPrint('[PROFILE WRITE] Failed updating drivers/$uid: $e');
    }

    bool wroteMirror = false;
    Object? mirrorError;

    try {
      final userSnap = await userRef.get();
      if (userSnap.exists) {
        await userRef.update(updateData);
        wroteMirror = true;
      }
    } catch (e) {
      mirrorError = e;
      if (kDebugMode) debugPrint('[PROFILE WRITE] Failed mirroring to Users/$uid: $e');
    }

    if (!wrotePrimary && !wroteMirror) {
      throw primaryError ?? mirrorError ?? StateError('Failed to save profile update to Firestore.');
    }
  }

  String _inferContentType(XFile image) {
    final mime = (image.mimeType ?? '').toLowerCase().trim();
    if (mime.startsWith('image/')) return mime;
    final lower = image.name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<void> _evictImageCache(String? url) async {
    if (url == null || url.trim().isEmpty) return;
    try {
      await CachedNetworkImage.evictFromCache(url.trim());
    } catch (_) {}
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

  /// Upload and update profile photo from Camera or Gallery (cross-platform: Android, iOS, Web)
  Future<void> uploadProfilePicture(ImageSource source) async {
    if (GetStorage().read('is_company_driver') == true) {
      Get.snackbar(
        'Fleet Driver Account',
        'Profile photos for company fleet drivers are managed by your Fleet Manager.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade900,
        colorText: Colors.white,
      );
      return;
    }

    final uid = _resolveAuthUid();
    if (uid == null) {
      Get.snackbar(
        'Sign-In Required',
        'Please sign in again before updating your profile photo.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade800,
        colorText: Colors.white,
      );
      return;
    }

    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 800,
        maxHeight: 800,
      );

      if (image == null) return;

      final Uint8List bytes = await image.readAsBytes();
      if (bytes.isEmpty) {
        throw StateError('Selected image file is empty.');
      }
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        Get.snackbar(
          'Image Too Large',
          'Please select an image smaller than 5 MB.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.orange.shade900,
          colorText: Colors.white,
        );
        return;
      }

      isSaving.value = true;
      Get.dialog(
        const Center(child: CircularProgressIndicator()),
        barrierDismissible: false,
      );

      final contentType = _inferContentType(image);
      final ref = FirebaseStorage.instance.ref().child('driver_profiles/$uid/profile.jpg');
      final uploadTask = await ref.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );

      final photoUrl = await uploadTask.ref.getDownloadURL();
      final oldUrl = driver.value?.profilePicture;

      final updateData = <String, dynamic>{
        'profilePicture': photoUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await _persistProfileFields(uid, updateData);
      await _evictImageCache(oldUrl);
      await _evictImageCache(photoUrl);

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
    } on FirebaseException catch (e) {
      if (Get.isDialogOpen == true) Get.back();
      if (kDebugMode) {
        debugPrint('[PROFILE UPLOAD FIREBASE ERROR] plugin=${e.plugin} code=${e.code} message=${e.message}');
      }

      String errorMsg;
      if (e.plugin == 'firebase_storage' && (e.code == 'unauthorized' || e.code == 'permission-denied')) {
        errorMsg = 'Storage upload blocked by Firebase Storage permissions (path: driver_profiles/$uid/profile.jpg). Please verify Firebase Storage rules and App Check.';
      } else if (e.plugin == 'cloud_firestore' && e.code == 'permission-denied') {
        errorMsg = 'Firestore rejected saving your profile photo URL. Please ensure updated Firestore rules are deployed.';
      } else {
        errorMsg = e.message ?? 'Upload failed (${e.code}).';
      }

      Get.snackbar(
        'Upload Failed',
        errorMsg,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade900,
        colorText: Colors.white,
        duration: const Duration(seconds: 6),
      );
    } catch (e) {
      if (Get.isDialogOpen == true) Get.back();
      if (kDebugMode) debugPrint('Error uploading profile image: $e');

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
    final uid = _resolveAuthUid();
    final trimmed = photoUrl.trim();
    if (uid == null || trimmed.isEmpty) return false;

    if (!(trimmed.startsWith('https://') || trimmed.startsWith('http://')) || trimmed.length > 2048) {
      Get.snackbar(
        'Invalid Image URL',
        'Please enter a valid http:// or https:// image URL.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade900,
        colorText: Colors.white,
      );
      return false;
    }

    isSaving.value = true;
    try {
      final oldUrl = driver.value?.profilePicture;
      final updateData = <String, dynamic>{
        'profilePicture': trimmed,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await _persistProfileFields(uid, updateData);
      await _evictImageCache(oldUrl);
      await _evictImageCache(trimmed);

      if (driver.value != null) {
        driver.value!.profilePicture = trimmed;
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
    final uid = _resolveAuthUid();
    if (uid == null) return;

    try {
      isSaving.value = true;
      final oldUrl = driver.value?.profilePicture;
      final updateData = <String, dynamic>{
        'profilePicture': '',
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await _persistProfileFields(uid, updateData);
      await _evictImageCache(oldUrl);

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
    final uid = _resolveAuthUid();
    if (uid == null || newLicenseNo.trim().isEmpty) return false;

    isSaving.value = true;
    try {
      final updateData = <String, dynamic>{
        'licenseNumber': newLicenseNo.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await _persistProfileFields(uid, updateData);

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
      final uid = _resolveAuthUid();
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

      await _persistProfileFields(uid, updateData);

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
