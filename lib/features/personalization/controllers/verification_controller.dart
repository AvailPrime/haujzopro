import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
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

  // Default Didit Verification Portal URLs & Workflow UUIDs (matching platform)
  String kycUrl = 'https://verify.didit.me/u/feF_OTZ5Qum4aKXGsawKIw';
  String kybUrl = 'https://verify.didit.me/u/J3SsDesfQUaE2Ufnr8-azQ';
  String kycWorkflowId = '7de17f39-3679-42e9-b868-a5c6b1ac0a23';
  String kybWorkflowId = '2774ac0d-eb1f-4146-84d9-47e7afcf9acd';

  final isLoading = false.obs;

  @override
  void onInit() {
    super.onInit();
    loadCurrentDriver();
    fetchDiditSettingsFromFirestore();
    _startRealtimeDriverStream();
  }

  @override
  void onClose() {
    _userStreamSubscription?.cancel();
    _driverStreamSubscription?.cancel();
    super.onClose();
  }

  /// Fetch Didit configuration (API Keys / Custom Portal URLs / Workflow UUIDs) from Firestore settings
  Future<void> fetchDiditSettingsFromFirestore() async {
    try {
      final doc1 = await FirebaseFirestore.instance.collection('Settings').doc('didit_settings').get();
      final doc2 = await FirebaseFirestore.instance.collection('app_settings').doc('didit_settings').get();

      final data = (doc1.exists && doc1.data() != null)
          ? doc1.data()!
          : ((doc2.exists && doc2.data() != null) ? doc2.data()! : null);

      if (data != null) {
        if (data['diditKycUrl'] != null && data['diditKycUrl'].toString().isNotEmpty) {
          kycUrl = data['diditKycUrl'].toString().trim();
        }
        if (data['diditKybUrl'] != null && data['diditKybUrl'].toString().isNotEmpty) {
          kybUrl = data['diditKybUrl'].toString().trim();
        }
        if (data['diditKycWorkflowId'] != null && data['diditKycWorkflowId'].toString().isNotEmpty) {
          kycWorkflowId = data['diditKycWorkflowId'].toString().trim();
        }
        if (data['diditKybWorkflowId'] != null && data['diditKybWorkflowId'].toString().isNotEmpty) {
          kybWorkflowId = data['diditKybWorkflowId'].toString().trim();
        }
        if (data['diditApiKey'] != null && data['diditApiKey'].toString().isNotEmpty) {
          diditService.setApiKey(data['diditApiKey'].toString().trim());
        }
        debugPrint('[DIDIT SETTINGS LOADED] kycUrl: $kycUrl | kybUrl: $kybUrl | HasApiKey: ${diditService.apiKey.isNotEmpty}');
      }
    } catch (e) {
      debugPrint('[DIDIT SETTINGS LOAD ERROR] $e');
    }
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

            debugPrint('[DIDIT REALTIME STREAM UPDATE] VerificationStatus: ${updatedDriver.verificationStatus} | DiditStatus: ${updatedDriver.diditStatus} | DiditVerified: ${updatedDriver.diditVerified}');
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
          debugPrint('[DIDIT LOAD DRIVER SUCCESS] UID: $uid | Status: ${driver.verificationStatus} / ${driver.diditStatus}');
        }
      }
    } catch (e, stackTrace) {
      debugPrint('[DIDIT LOAD DRIVER ERROR] $e\n$stackTrace');
    }
  }

  /// Start or resume Didit Real-Time Automated Verification Portal (KYC for Individuals or KYB for Companies)
  Future<void> startDiditVerification({bool? isKyb}) async {
    try {
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        debugPrint('[DIDIT START ERROR] Network not connected');
        AvailLoaders.warningSnackBar(title: 'No Internet', message: 'Please check your connection and try again.');
        return;
      }

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        debugPrint('[DIDIT START ERROR] User ID is null or empty');
        AvailLoaders.errorSnackBar(title: 'Error', message: 'Driver account not found.');
        return;
      }

      // Fetch latest settings in case updated in Firestore
      await fetchDiditSettingsFromFirestore();

      final current = driverModel.value;
      final bool runKyb = isKyb ?? current.isBusiness;
      final String baseUrl = runKyb ? kybUrl : kycUrl;
      final String targetWorkflowId = runKyb ? kybWorkflowId : kycWorkflowId;

      // Unique timestamped session vendor ID so Didit never blocks re-testing with old completed session lock
      final String vendorSessionUid = '${uid}_${DateTime.now().millisecondsSinceEpoch}';

      final Uri parsedBaseUri = Uri.parse(baseUrl);
      final newParams = Map<String, String>.from(parsedBaseUri.queryParameters);
      newParams['vendor_data'] = vendorSessionUid;
      final Uri uri = parsedBaseUri.replace(queryParameters: newParams);
      String selectedUrl = uri.toString();
      String? actualSessionId;

      // Try dynamic session creation via Didit API if API key is provided
      if (diditService.apiKey.isNotEmpty && diditService.apiKey != 'YOUR_DIDIT_API_KEY') {
        try {
          final sessionData = await diditService.createVerificationSession(
            vendorData: vendorSessionUid,
            workflowId: targetWorkflowId,
          );
          if (sessionData['session_id'] != null && sessionData['session_id'].toString().isNotEmpty) {
            actualSessionId = sessionData['session_id'].toString();
          }
          if (sessionData['url'] != null && sessionData['url'].toString().isNotEmpty) {
            selectedUrl = sessionData['url'].toString();
          } else if (sessionData['session_url'] != null && sessionData['session_url'].toString().isNotEmpty) {
            selectedUrl = sessionData['session_url'].toString();
          }
        } catch (e) {
          debugPrint('[DIDIT API DYNAMIC SESSION FALLBACK] $e');
        }
      }

      debugPrint('[DIDIT START VERIFICATION] Type: ${runKyb ? "KYB" : "KYC"} | UID: $uid | VendorSession: $vendorSessionUid | SessionID: $actualSessionId | URL: $selectedUrl');

      AvailFullScreenLoader.openLoadingDialog(
        'Initiating Didit ${runKyb ? "Company (KYB)" : "Individual Driver (KYC)"} Verification...',
      );

      final Map<String, dynamic> updateData = {
        'diditStatus': 'In Progress',
        'verificationStatus': 'pending',
        'diditVendorData': vendorSessionUid,
        if (actualSessionId != null && actualSessionId.isNotEmpty) ...{
          'diditSessionId': actualSessionId,
          if (runKyb) 'diditBusinessSessionId': actualSessionId,
        } else ...{
          if (runKyb) 'diditBusinessSessionId': vendorSessionUid else 'diditSessionId': vendorSessionUid,
        },
        'diditVerified': false,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateData, SetOptions(merge: true));
      await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateData, SetOptions(merge: true));
      await loadCurrentDriver();

      AvailFullScreenLoader.stopLoading();

      // Launch in In-App WebView
      debugPrint('[DIDIT LAUNCHING IN-APP WEBVIEW] URL: $selectedUrl');
      await Get.to(() => DiditWebViewScreen(
        url: selectedUrl,
        title: runKyb ? 'Didit Company (KYB) Verification' : 'Didit Driver Identity (KYC)',
      ));

      debugPrint('[DIDIT RETURNED FROM WEBVIEW] Auto-syncing status for UID: $uid');
      await syncDiditVerificationStatus();
    } catch (e, stackTrace) {
      debugPrint('[DIDIT START VERIFICATION EXCEPTION] $e\n$stackTrace');
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(title: 'Error', message: e.toString());
    }
  }

  /// Sync/Reload verification status directly from Didit API, Firestore & Webhook Logs
  Future<void> syncDiditVerificationStatus() async {
    try {
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) return;

      AvailFullScreenLoader.openLoadingDialog('Syncing Verification Status...');

      final uid = FirebaseAuth.instance.currentUser?.uid;
      debugPrint('[DIDIT SYNC START] Target UID: $uid');

      if (uid != null && uid.isNotEmpty) {
        // 1. Reload current driver record from Firestore
        await loadCurrentDriver();
        final current = driverModel.value;

        debugPrint('[DIDIT SYNC BEFORE] Firestore diditStatus: ${current.diditStatus} | verificationStatus: ${current.verificationStatus} | diditVerified: ${current.diditVerified}');

        bool foundApproved = false;
        String approvedSessionId = '';

        // 2. Direct Didit REST API Check: Query live sessions from Didit Platform
        if (diditService.apiKey.isNotEmpty) {
          try {
            // A. Check specific session decision directly if session ID is known
            final candidateSessionId = current.diditSessionId.isNotEmpty
                ? current.diditSessionId
                : current.diditBusinessSessionId;

            if (candidateSessionId.isNotEmpty && candidateSessionId.contains('-')) {
              debugPrint('[DIDIT SYNC API] Checking specific session decision: $candidateSessionId');
              final decision = await diditService.getSessionDecision(candidateSessionId);
              if (decision != null) {
                final status = (decision['status'] ?? '').toString();
                debugPrint('[DIDIT SYNC API SPECIFIC DECISION] Session: $candidateSessionId | Status: $status');
                if (status.toLowerCase() == 'approved') {
                  foundApproved = true;
                  approvedSessionId = candidateSessionId;
                }
              }
            }

            // B. Query Business Sessions (KYB)
            if (!foundApproved) {
              debugPrint('[DIDIT SYNC API] Querying GET /v3/sessions/?session_kind=business ...');
              final bizSessions = await diditService.fetchSessions(sessionKind: 'business');
              debugPrint('[DIDIT SYNC API] Fetched ${bizSessions.length} business sessions from Didit API');

              for (var session in bizSessions) {
                final status = (session['status'] ?? session['kyb_status'] ?? '').toString();
                final vendorData = (session['vendor_data'] ?? '').toString();
                final sessionId = (session['session_id'] ?? '').toString();

                debugPrint('[DIDIT SYNC API BIZ SESSION ITEM] ID: $sessionId | Status: $status | VendorData: $vendorData');

                if (vendorData == uid || vendorData.startsWith(uid)) {
                  if (status.toLowerCase() == 'approved') {
                    foundApproved = true;
                    approvedSessionId = sessionId;
                    debugPrint('[DIDIT SYNC MATCH SUCCESS] Approved Business Session found on Didit API! SessionID: $sessionId | VendorData: $vendorData');
                    break;
                  }
                }
              }
            }

            // C. Query Individual Sessions (KYC)
            if (!foundApproved) {
              debugPrint('[DIDIT SYNC API] Querying GET /v3/sessions/?session_kind=user ...');
              final userSessions = await diditService.fetchSessions(sessionKind: 'user');
              debugPrint('[DIDIT SYNC API] Fetched ${userSessions.length} user sessions from Didit API');

              for (var session in userSessions) {
                final status = (session['status'] ?? '').toString();
                final vendorData = (session['vendor_data'] ?? '').toString();
                final sessionId = (session['session_id'] ?? '').toString();

                debugPrint('[DIDIT SYNC API USER SESSION ITEM] ID: $sessionId | Status: $status | VendorData: $vendorData');

                if (vendorData == uid || vendorData.startsWith(uid)) {
                  if (status.toLowerCase() == 'approved') {
                    foundApproved = true;
                    approvedSessionId = sessionId;
                    debugPrint('[DIDIT SYNC MATCH SUCCESS] Approved User Session found on Didit API! SessionID: $sessionId | VendorData: $vendorData');
                    break;
                  }
                }
              }
            }
          } catch (e, stackTrace) {
            debugPrint('[DIDIT SYNC API ERROR] $e\n$stackTrace');
          }
        }

        // 3. Fallback: inspect DiditWebhookLogs & DiditWebhookEvents in Firestore
        if (!foundApproved && !current.diditVerified && current.verificationStatus != 'approved') {
          debugPrint('[DIDIT SYNC FIRESTORE FALLBACK] Inspecting DiditWebhookLogs and DiditWebhookEvents...');
          final logsQuery = await FirebaseFirestore.instance
              .collection('DiditWebhookLogs')
              .limit(50)
              .get();

          debugPrint('[DIDIT SYNC LOGS COUNT] Found ${logsQuery.docs.length} documents in DiditWebhookLogs');

          if (logsQuery.docs.isNotEmpty) {
            for (var doc in logsQuery.docs) {
              final data = doc.data();
              final status = (data['status'] ?? '').toString();
              if (status.toLowerCase() != 'approved') continue;

              final vendorData = (data['vendorData'] ?? data['vendor_data'] ?? '').toString();
              final rawBody = (data['rawBody'] ?? '').toString();
              final payload = data['payload'] is Map ? data['payload'] as Map : {};
              final payloadVendorData = (payload['vendor_data'] ?? payload['vendorData'] ?? '').toString();

              debugPrint('[DIDIT SYNC WEBHOOK LOG ITEM] ID: ${doc.id} | Status: $status | VendorData: $vendorData');

              if (vendorData == uid ||
                  vendorData.startsWith(uid) ||
                  payloadVendorData == uid ||
                  payloadVendorData.startsWith(uid) ||
                  rawBody.contains(uid)) {
                foundApproved = true;
                debugPrint('[DIDIT SYNC MATCH LOGS] Approved Webhook Log found for UID: $uid');
                break;
              }
            }
          }

          if (!foundApproved) {
            final eventsQuery = await FirebaseFirestore.instance
                .collection('DiditWebhookEvents')
                .where('status', isEqualTo: 'Approved')
                .limit(20)
                .get();

            debugPrint('[DIDIT SYNC EVENTS COUNT] Found ${eventsQuery.docs.length} documents in DiditWebhookEvents');

            if (eventsQuery.docs.isNotEmpty) {
              for (var doc in eventsQuery.docs) {
                final data = doc.data();
                final vendorData = (data['vendorData'] ?? data['vendor_data'] ?? '').toString();
                if (vendorData == uid || vendorData.startsWith(uid)) {
                  foundApproved = true;
                  debugPrint('[DIDIT SYNC MATCH EVENTS] Approved Event found for UID: $uid');
                  break;
                }
              }
            }
          }
        }

        // 4. Update Firestore documents in 'Users' and 'drivers' collections if Approved
        if (foundApproved || current.diditStatus.toLowerCase() == 'approved') {
          debugPrint('[DIDIT SYNC UPDATING FIRESTORE] Updating Users/$uid & drivers/$uid to Approved...');

          Map<String, dynamic>? decisionDetails;
          if (approvedSessionId.isNotEmpty && approvedSessionId.contains('-')) {
            decisionDetails = await diditService.getSessionDecision(approvedSessionId);
          }

          final Map<String, dynamic> updateApproved = {
            'diditStatus': 'Approved',
            'diditVerified': true,
            'verificationStatus': 'approved',
            if (approvedSessionId.isNotEmpty) 'diditSessionId': approvedSessionId,
            if (approvedSessionId.isNotEmpty && current.isBusiness) 'diditBusinessSessionId': approvedSessionId,
            'verifiedAt': DateTime.now().toIso8601String(),
            'updatedAt': FieldValue.serverTimestamp(),
          };

          // Extract KYB business details if available from Didit decision
          if (decisionDetails != null) {
            final registryChecks = decisionDetails['registry_checks'] as List?;
            if (registryChecks != null && registryChecks.isNotEmpty) {
              final company = registryChecks[0]['company'] as Map?;
              if (company != null) {
                if (company['company_name'] != null && company['company_name'].toString().isNotEmpty) {
                  updateApproved['companyName'] = company['company_name'].toString();
                }
                if (company['registration_number'] != null && company['registration_number'].toString().isNotEmpty) {
                  updateApproved['businessRegistrationNumber'] = company['registration_number'].toString();
                }
                if (company['tax_number'] != null && company['tax_number'].toString().isNotEmpty) {
                  updateApproved['taxNumber'] = company['tax_number'].toString();
                }
                if (company['registered_address'] != null && company['registered_address'].toString().isNotEmpty) {
                  updateApproved['businessAddress'] = company['registered_address'].toString();
                }
              }
            }
          }

          await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateApproved, SetOptions(merge: true));
          await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateApproved, SetOptions(merge: true));
          await loadCurrentDriver();
        }
      }

      AvailFullScreenLoader.stopLoading();

      final current = driverModel.value;
      final currentStatus = current.diditStatus;
      debugPrint('[DIDIT FINAL SYNC STATUS] Status: $currentStatus | Verified: ${current.diditVerified} | AdminStatus: ${current.adminApprovalStatus}');

      if (current.canWork) {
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
    } catch (e, stackTrace) {
      debugPrint('[DIDIT MANUAL SYNC ERROR] $e\n$stackTrace');
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(title: 'Error', message: e.toString());
    }
  }

  /// Helper method to manually set verification status for testing/debugging
  Future<void> debugSetVerificationStatus(String status) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        final isApproved = status.toLowerCase() == 'approved';
        final updateMap = {
          'diditStatus': status,
          'diditVerified': isApproved,
          'verificationStatus': isApproved ? 'approved' : status.toLowerCase(),
          'verifiedAt': isApproved ? DateTime.now().toIso8601String() : null,
          'updatedAt': FieldValue.serverTimestamp(),
        };

        await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateMap, SetOptions(merge: true));
        await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateMap, SetOptions(merge: true));
        await loadCurrentDriver();
      }
    } catch (e) {
      debugPrint('[DIDIT DEBUG SET STATUS ERROR] $e');
    }
  }

  /// Helper method to manually set Admin Operations Approval status for testing/debugging
  Future<void> debugSetAdminApprovalStatus(String status, {String rejectionReason = ''}) async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        final isApproved = status.toLowerCase() == 'approved';
        final updateMap = {
          'adminApprovalStatus': status.toLowerCase(),
          'adminApproved': isApproved,
          'adminApprovalDate': isApproved ? DateTime.now().toIso8601String() : '',
          'adminRejectionReason': rejectionReason,
          'updatedAt': FieldValue.serverTimestamp(),
        };

        await FirebaseFirestore.instance.collection('Users').doc(uid).set(updateMap, SetOptions(merge: true));
        await FirebaseFirestore.instance.collection('drivers').doc(uid).set(updateMap, SetOptions(merge: true));
        await loadCurrentDriver();
      }
    } catch (e) {
      debugPrint('[DIDIT DEBUG SET ADMIN STATUS ERROR] $e');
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
        message: 'Account configured as ${isBusiness ? "Corporate Fleet (KYB Required)" : "Individual Driver (KYC Required)"}.',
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
