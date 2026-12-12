import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../commons/widgets/loader/loaders.dart';
import '../../../commons/widgets/network/network_manager.dart';
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../../data/services/didit_verification_service.dart';
import '../../../utils/popups/full_screen_loader.dart';
import '../../authentication/models/driver_model.dart';
import '../screens/verification/didit_webview_screen.dart';
import 'driver_profile_controller.dart';

class VerificationController extends GetxController {
  static VerificationController get instance => Get.find();

  final diditService = Get.put(DiditVerificationService());
  final authRepo = AuthenticationRepository.instance;

  Rx<DriverModel> driverModel = DriverModel.empty().obs;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userStreamSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _driverStreamSubscription;

  final isLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    loadCurrentDriver();
    _startRealtimeDriverStream();
  }

  @override
  void onClose() {
    _userStreamSubscription?.cancel();
    _driverStreamSubscription?.cancel();
    super.onClose();
  }

  /// Real-time Firestore Stream Listener for immediate UI update upon approval
  void _startRealtimeDriverStream() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      _userStreamSubscription?.cancel();
      _userStreamSubscription = FirebaseFirestore.instance
          .collection('Users')
          .doc(uid)
          .snapshots()
          .listen(
        (snapshot) {
          if (snapshot.exists && snapshot.data() != null) {
            final updatedDriver = DriverModel.fromSnapshot(snapshot);
            driverModel.value = updatedDriver;
            driverModel.refresh();

            // Sync with DriverProfileController if active
            if (Get.isRegistered<DriverProfileController>()) {
              final profileCtrl = DriverProfileController.instance;
              profileCtrl.driver.value = updatedDriver;
              profileCtrl.driver.refresh();
            }

            debugPrint(
              '[DIDIT REALTIME STREAM UPDATE] VerificationStatus: ${updatedDriver.verificationStatus} | DiditStatus: ${updatedDriver.diditStatus} | DiditVerified: ${updatedDriver.diditVerified}',
            );
          }
        },
        onError: (e, stackTrace) {
          debugPrint('[DIDIT FIRESTORE STREAM ERROR] $e\n$stackTrace');
        },
      );
    }
  }

  Future<void> loadCurrentDriver() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final driver = await authRepo.fetchDriverDetails();
        if (driver != null) {
          driverModel.value = driver;
          driverModel.refresh();
          if (Get.isRegistered<DriverProfileController>()) {
            final profileCtrl = DriverProfileController.instance;
            profileCtrl.driver.value = driver;
            profileCtrl.driver.refresh();
          }
          debugPrint(
            '[DIDIT LOAD DRIVER SUCCESS] UID: $uid | Status: ${driver.verificationStatus} / ${driver.diditStatus}',
          );
        }
      }
    } catch (e, stackTrace) {
      debugPrint('[DIDIT LOAD DRIVER ERROR] $e\n$stackTrace');
    }
  }

  /// Start or resume Didit Real-Time Automated Verification Portal via server-side Cloud Function
  Future<void> startDiditVerification({bool? isKyb}) async {
    try {
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        debugPrint('[DIDIT START ERROR] Network not connected');
        AvailLoaders.warningSnackBar(
          title: 'No Internet',
          message: 'Please check your connection and try again.',
        );
        return;
      }

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        debugPrint('[DIDIT START ERROR] User ID is null or empty');
        AvailLoaders.errorSnackBar(title: 'Error', message: 'Driver account not found.');
        return;
      }

      final current = driverModel.value;
      final bool runKyb = isKyb ?? current.isBusiness;

      AvailFullScreenLoader.openLoadingDialog(
        'Initiating Didit ${runKyb ? "Company (KYB)" : "Individual Driver (KYC)"} Verification...',
      );

      final sessionData = await diditService.createVerificationSession(isKyb: runKyb);
      final String selectedUrl = (sessionData['url'] ?? '').toString().trim();
      final String vendorData = (sessionData['vendorData'] ?? '').toString().trim();
      final String actualSessionId = (sessionData['actualSessionId'] ?? '').toString().trim();

      if (selectedUrl.isEmpty) {
        AvailFullScreenLoader.stopLoading();
        AvailLoaders.errorSnackBar(
          title: 'Verification Unavailable',
          message: 'Unable to launch the verification session right now. Please try again shortly.',
        );
        return;
      }

      await loadCurrentDriver();
      AvailFullScreenLoader.stopLoading();

      // Launch in In-App WebView
      debugPrint('[DIDIT LAUNCHING IN-APP WEBVIEW] URL: $selectedUrl');
      await Get.to(
        () => DiditWebViewScreen(
          url: selectedUrl,
          title: runKyb ? 'Didit Company (KYB) Verification' : 'Didit Driver Identity (KYC)',
        ),
      );

      debugPrint('[DIDIT RETURNED FROM WEBVIEW] Auto-syncing status for UID: $uid');
      await syncDiditVerificationStatus(
        isKyb: runKyb,
        expectedVendorSession: vendorData.isNotEmpty ? vendorData : null,
        expectedSessionId: actualSessionId.isNotEmpty ? actualSessionId : null,
      );
    } on FirebaseFunctionsException catch (e) {
      debugPrint('[DIDIT START VERIFICATION CF ERROR] ${e.code}: ${e.message}');
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Verification Error',
        message: e.message ?? 'Unable to start verification right now. Please try again.',
      );
    } catch (e, stackTrace) {
      debugPrint('[DIDIT START VERIFICATION EXCEPTION] $e\n$stackTrace');
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Verification Error',
        message: 'Unable to start verification right now. Please try again.',
      );
    }
  }

  /// Authoritatively sync verification status via the `syncDiditVerification` Cloud Function
  Future<void> syncDiditVerificationStatus({
    bool? isKyb,
    String? expectedVendorSession,
    String? expectedSessionId,
  }) async {
    try {
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) return;

      AvailFullScreenLoader.openLoadingDialog('Syncing Verification Status...');

      final uid = FirebaseAuth.instance.currentUser?.uid;
      debugPrint('[DIDIT SYNC START] Target UID: $uid');

      bool flaggedDuplicate = false;
      if (uid != null && uid.isNotEmpty) {
        final syncResult = await diditService.syncVerificationStatus(
          isKyb: isKyb ?? driverModel.value.isBusiness,
          expectedVendorSession: expectedVendorSession,
          expectedSessionId: expectedSessionId,
        );
        flaggedDuplicate = syncResult['flaggedDuplicate'] == true;
        await loadCurrentDriver();
      }

      AvailFullScreenLoader.stopLoading();

      final current = driverModel.value;
      final currentStatus = current.diditStatus;
      debugPrint(
        '[DIDIT FINAL SYNC STATUS] Status: $currentStatus | Verified: ${current.diditVerified} | AdminStatus: ${current.adminApprovalStatus} | Flagged: $flaggedDuplicate',
      );

      if (flaggedDuplicate && !current.canWork) {
        AvailLoaders.warningSnackBar(
          title: 'Security Review Required',
          message:
              'Your identity verification has been routed to our compliance team for manual review before activation.',
        );
      } else if (current.canWork) {
        AvailLoaders.successSnackBar(
          title: 'Fully Verified & Active',
          message: 'Your account is officially verified and approved by admin. You can now accept freight jobs!',
        );
      } else if (current.isUnderAdminReview) {
        AvailLoaders.successSnackBar(
          title: 'Identity Verified (Admin Review Pending)',
          message: 'Identity verified via Didit! Your vehicle & documents are now in queue for Admin finalization.',
        );
      } else if (current.isAdminRejected) {
        AvailLoaders.errorSnackBar(
          title: 'Admin Review Action Required',
          message: current.adminRejectionReason.isNotEmpty
              ? current.adminRejectionReason
              : 'Your application was rejected by operations. Please review your documents or contact support.',
        );
      } else if (current.isVerified) {
        AvailLoaders.successSnackBar(
          title: 'Verified',
          message: 'Driver identity is verified via Didit.',
        );
      } else if (currentStatus.toLowerCase() == 'declined' || current.verificationStatus == 'declined') {
        AvailLoaders.errorSnackBar(
          title: 'Verification Declined',
          message: 'Your verification was declined. Please try again or contact support.',
        );
      } else {
        AvailLoaders.warningSnackBar(
          title: 'Verification In Progress',
          message: 'Your verification status is being synced with Didit. Please check again in a moment.',
        );
      }
    } on FirebaseFunctionsException catch (e) {
      debugPrint('[DIDIT MANUAL SYNC CF ERROR] ${e.code}: ${e.message}');
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Sync Failed',
        message: e.message ?? 'Unable to sync verification status right now. Please try again.',
      );
    } catch (e, stackTrace) {
      debugPrint('[DIDIT MANUAL SYNC ERROR] $e\n$stackTrace');
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Sync Failed',
        message: 'Unable to sync verification status right now. Please try again.',
      );
    }
  }

  /// Update driver account type ('individual' vs 'business') and adjust verification type
  Future<void> updateAccountType(
    String newType, {
    String? companyName,
    String? registrationNumber,
    String? businessAddress,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) return;

      final isBusiness = newType.toLowerCase() == 'business';
      final updateData = <String, dynamic>{
        'accountType': newType,
        'role': isBusiness ? 'business_driver' : 'driver',
        'verificationType': isBusiness ? 'kyb' : 'kyc',
        if (companyName != null && companyName.trim().isNotEmpty) 'companyName': companyName.trim(),
        if (registrationNumber != null && registrationNumber.trim().isNotEmpty)
          'registrationNumber': registrationNumber.trim(),
        if (businessAddress != null && businessAddress.trim().isNotEmpty)
          'businessAddress': businessAddress.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));
      await loadCurrentDriver();

      AvailLoaders.successSnackBar(
        title: 'Account Type Updated',
        message:
            'Account configured as ${isBusiness ? "Corporate Fleet (KYB Required)" : "Individual Driver (KYC Required)"}.',
      );
    } catch (e) {
      AvailLoaders.errorSnackBar(title: 'Update Failed', message: e.toString());
    }
  }

  /// Save or update Driver ID (National ID/Passport) & Commercial License document details
  Future<bool> saveDriverKycDocuments({
    required String idDocumentType,
    required String idDocumentName,
    required String idDocumentNumber,
    required String idDocumentExpiry,
    required String licenseName,
    required String licenseNumber,
    required String licenseClass,
    required String licenseExpiry,
  }) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        AvailLoaders.errorSnackBar(title: 'Error', message: 'Driver session not found.');
        return false;
      }

      final updateData = <String, dynamic>{
        'idDocumentType': idDocumentType,
        'idDocumentName': idDocumentName.trim(),
        'idDocumentNumber': idDocumentNumber.trim(),
        'idDocumentExpiry': idDocumentExpiry.trim(),
        'licenseName': licenseName.trim(),
        'licenseNumber': licenseNumber.trim(),
        'licenseClass': licenseClass.trim(),
        'licenseExpiry': licenseExpiry.trim(),
        'kycFormSubmitted': true,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));
      await loadCurrentDriver();

      AvailLoaders.successSnackBar(
        title: 'Credentials Saved',
        message: 'Document details registered. Ready for DIDIT Live Scan.',
      );
      return true;
    } catch (e) {
      AvailLoaders.errorSnackBar(title: 'Save Failed', message: e.toString());
      return false;
    }
  }
}
