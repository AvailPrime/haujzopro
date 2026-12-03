import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../commons/widgets/loader/loaders.dart';
import '../../../features/authentication/models/driver_model.dart';
import '../../../features/shop/controllers/driver/driver_dashboard_controller.dart';
import '../../../features/shop/controllers/active_jobs_controller.dart';
import '../../../routes/routes.dart';

class AuthFailureException implements Exception {
  final String code;
  final String message;

  const AuthFailureException(this.code, this.message);

  bool get isAccountNotFound =>
      code == 'user-not-found' ||
      code == 'invalid-credential' ||
      code == 'invalid-login-credentials' ||
      code == 'account-deleted';

  bool get isUnauthorizedRole =>
      code == 'unauthorized-role' ||
      code == 'unauthorized-shipper' ||
      code == 'unauthorized-admin' ||
      code == 'company-driver-tab-required';

  bool get shouldSuggestSignUp =>
      isAccountNotFound || code == 'unauthorized-role' || code == 'unauthorized-shipper';

  @override
  String toString() => message;
}

class AuthenticationRepository extends GetxController {
  static AuthenticationRepository get instance => Get.find();

  static const Set<String> allowedDriverRoles = {
    'driver',
    'business_driver',
  };

  static const Set<String> adminRoles = {
    'admin',
    'administrator',
    'superadmin',
    'super_admin',
    'finance',
    'support',
    'customer_service',
    'operations',
    'fleet_manager',
    'marketing',
    'staff_admin',
  };

  static const Set<String> shipperRoles = {
    'user',
    'client',
    'shipper',
    'owner',
    'business_shipper',
    'agent',
  };

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  final deviceStorage = GetStorage();

  double _lastValidHeading = 0.0;
  LatLng? _lastLocation;

  late final Rx<User?> firebaseUser;

  User? get authUser => _auth.currentUser;

  bool isSplashFinished = true;
  bool isSigningUp = false;
  bool isDeletingAccount = false;
  bool isValidatingLogin = false;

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
    if (isSigningUp || isDeletingAccount || isValidatingLogin) return;

    if (deviceStorage.read('is_company_driver') == true) {
      _verifyPersistedCompanyDriverAndRedirect();
      return;
    }

    if (user == null) {
      if (Get.currentRoute != AvailRoutes.signIn) {
        Get.offAllNamed(AvailRoutes.signIn);
      }
    } else {
      _verifyPersistedDriverAndRedirect(user);
    }
  }

  Future<void> _verifyPersistedDriverAndRedirect(User user) async {
    if (isValidatingLogin || isSigningUp || isDeletingAccount) return;
    isValidatingLogin = true;
    try {
      await validateDriverAccountAccess(user, allowOfflineBypass: true);
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    } on AuthFailureException catch (e) {
      await _forceUnauthorizedSignOut(e.message);
    } catch (_) {
      // Do not lock out an already signed-in driver on transient offline errors
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    } finally {
      isValidatingLogin = false;
    }
  }

  Future<void> _verifyPersistedCompanyDriverAndRedirect() async {
    if (isValidatingLogin || isSigningUp || isDeletingAccount) return;
    final companyId = (deviceStorage.read('company_id') ?? '').toString().trim();
    final driverId = (deviceStorage.read('company_driver_id') ?? '').toString().trim();

    if (companyId.isEmpty || driverId.isEmpty) {
      await _forceUnauthorizedSignOut(
        'Your company driver session is no longer valid. Please sign in again with your phone number and PIN.',
      );
      return;
    }

    isValidatingLogin = true;
    try {
      await validateCompanyDriverSession(
        companyId: companyId,
        driverId: driverId,
        allowOfflineBypass: true,
      );
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    } on AuthFailureException catch (e) {
      await _forceUnauthorizedSignOut(e.message);
    } catch (_) {
      if (Get.currentRoute != AvailRoutes.driverNavigationMenu) {
        Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      }
    } finally {
      isValidatingLogin = false;
    }
  }

  Future<void> _forceUnauthorizedSignOut(String reason) async {
    _clearCompanyDriverStorage();
    if (Get.isRegistered<DriverDashboardController>()) {
      Get.find<DriverDashboardController>().resetOnLogout();
    }
    if (Get.isRegistered<ActiveJobsController>()) {
      Get.find<ActiveJobsController>().activeBookings.clear();
      Get.find<ActiveJobsController>().allBookings.clear();
      Get.find<ActiveJobsController>().completedBookings.clear();
    }
    try {
      if (_auth.currentUser != null) {
        await _auth.signOut();
      }
    } catch (_) {}

    if (Get.currentRoute != AvailRoutes.signIn) {
      Get.offAllNamed(AvailRoutes.signIn);
    }
    AvailLoaders.errorSnackBar(
      title: 'Access Restricted',
      message: reason,
      duration: 5,
    );
  }

  void _clearCompanyDriverStorage() {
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
  }

  /// Validates that a signed-in Firebase Auth user is strictly an authorized Driver or Business Fleet account.
  /// Blocks Shippers, Admins, deleted/archived accounts, and synthetic company-driver credentials on the Owner/Solo tab.
  Future<void> validateDriverAccountAccess(
    User user, {
    bool allowOfflineBypass = false,
  }) async {
    final normalizedEmail = (user.email ?? '').trim().toLowerCase();
    final isCompanyDriverSession = deviceStorage.read('is_company_driver') == true;
    if ((user.uid.startsWith('fleet_') ||
            (normalizedEmail.startsWith('driver_') && normalizedEmail.endsWith('@truckbooking.com'))) &&
        !isCompanyDriverSession) {
      throw const AuthFailureException(
        'company-driver-tab-required',
        'Company roster drivers must sign in on the "Company Driver" tab using their phone number and PIN.',
      );
    }

    DocumentSnapshot<Map<String, dynamic>>? driverDoc;
    DocumentSnapshot<Map<String, dynamic>>? userDoc;

    try {
      final results = await Future.wait([
        _db.collection('drivers').doc(user.uid).get(),
        _db.collection('Users').doc(user.uid).get(),
      ]);
      driverDoc = results[0];
      userDoc = results[1];
    } on FirebaseException catch (e) {
      if (allowOfflineBypass && (e.code == 'unavailable' || e.code == 'deadline-exceeded')) {
        return;
      }
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        throw const AuthFailureException(
          'network-request-failed',
          'Unable to verify your driver account right now. Please check your internet connection and try again.',
        );
      }
      rethrow;
    }

    final driverData = driverDoc.exists ? driverDoc.data() : null;
    final userData = userDoc.exists ? userDoc.data() : null;

    final userRole = (userData?['role'] ?? '').toString().trim().toLowerCase();
    final driverRole = (driverData?['role'] ?? '').toString().trim().toLowerCase();

    // 1. Always block Admin accounts from entering the Driver App
    if (userData?['isSuperAdmin'] == true ||
        adminRoles.contains(userRole) ||
        adminRoles.contains(driverRole)) {
      throw const AuthFailureException(
        'unauthorized-admin',
        'Admin accounts cannot sign in to Haujzo Pro. Please use the Haujzo Admin Portal.',
      );
    }

    const blockedStatuses = {'suspended', 'blocked', 'disabled'};

    // 2. Primary check: `drivers/{uid}` record
    if (driverData != null) {
      if (driverData['deletionRequested'] == true) {
        throw const AuthFailureException(
          'account-deleted',
          'This driver account has been deleted. Please create a new account to continue.',
        );
      }

      final driverStatus = (driverData['status'] ?? '').toString().trim().toLowerCase();
      if (blockedStatuses.contains(driverStatus)) {
        throw const AuthFailureException(
          'user-disabled',
          'Your driver account has been suspended. Please contact Haujzo Pro support for assistance.',
        );
      }

      if (driverRole.isNotEmpty && !allowedDriverRoles.contains(driverRole)) {
        if (shipperRoles.contains(driverRole)) {
          throw const AuthFailureException(
            'unauthorized-shipper',
            'This account is registered as a Shipper. Please sign in on the Haujzo Shipper app, or create a separate Driver account.',
          );
        }
        throw const AuthFailureException(
          'unauthorized-role',
          'This account is not authorized for Haujzo Pro. Only Driver and Corporate Fleet accounts can sign in here.',
        );
      }

      if (driverRole.isEmpty && shipperRoles.contains(userRole)) {
        throw const AuthFailureException(
          'unauthorized-shipper',
          'This account is registered as a Shipper. Please sign in on the Haujzo Shipper app, or create a separate Driver account.',
        );
      }

      return;
    }

    // 3. No `drivers/{uid}` record exists — inspect `Users/{uid}` to give an accurate rejection
    if (userData != null) {
      if (userData['deletionRequested'] == true) {
        throw const AuthFailureException(
          'account-deleted',
          'This account has been deleted. Please create a new account to continue.',
        );
      }

      final userStatus = (userData['status'] ?? '').toString().trim().toLowerCase();
      if (blockedStatuses.contains(userStatus)) {
        throw const AuthFailureException(
          'user-disabled',
          'Your driver account has been suspended. Please contact Haujzo Pro support for assistance.',
        );
      }

      // Allow legacy driver mirror only if explicitly marked as a driver/business_driver
      if (allowedDriverRoles.contains(userRole)) {
        return;
      }

      if (shipperRoles.contains(userRole) || userRole.isEmpty) {
        throw const AuthFailureException(
          'unauthorized-shipper',
          'This account is registered as a Shipper. Please sign in on the Haujzo Shipper app, or create a separate Driver account.',
        );
      }
    }

    throw const AuthFailureException(
      'unauthorized-role',
      'This account is not registered as a Driver or Corporate Fleet Carrier. Please create a Driver or Fleet account to continue.',
    );
  }

  /// Validates that a Company Roster Driver belongs to an active corporate fleet company.
  Future<void> validateCompanyDriverSession({
    required String companyId,
    required String driverId,
    Map<String, dynamic>? knownDriverData,
    bool allowOfflineBypass = false,
  }) async {
    if (companyId.trim().isEmpty || driverId.trim().isEmpty) {
      throw const AuthFailureException(
        'unauthorized-role',
        'Invalid company driver profile. Please contact your fleet manager.',
      );
    }

    // 1. Validate parent corporate fleet company (`drivers/{companyId}` is readable by any authenticated user)
    DocumentSnapshot<Map<String, dynamic>>? companyDoc;
    try {
      companyDoc = await _db.collection('drivers').doc(companyId).get();
    } on FirebaseException catch (e) {
      if (allowOfflineBypass &&
          (e.code == 'unavailable' || e.code == 'deadline-exceeded' || e.code == 'permission-denied')) {
        return;
      }
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') {
        throw const AuthFailureException(
          'network-request-failed',
          'Unable to verify your fleet company right now. Please check your internet connection and try again.',
        );
      }
      if (e.code != 'permission-denied') {
        rethrow;
      }
    }

    if (companyDoc != null) {
      final companyData = companyDoc.exists ? companyDoc.data() : null;
      if (companyData == null || companyData['deletionRequested'] == true) {
        throw const AuthFailureException(
          'unauthorized-role',
          'Your fleet company account is no longer active. Please contact your fleet manager.',
        );
      }

      final companyRole = (companyData['role'] ?? '').toString().trim().toLowerCase();
      final companyAccountType = (companyData['accountType'] ?? '').toString().trim().toLowerCase();
      final companyStatus = (companyData['status'] ?? '').toString().trim().toLowerCase();

      if (companyAccountType != 'business' && companyRole != 'business_driver') {
        throw const AuthFailureException(
          'unauthorized-role',
          'This driver profile is not linked to a valid corporate fleet company.',
        );
      }

      if (companyStatus == 'suspended' || companyStatus == 'blocked' || companyStatus == 'disabled') {
        throw const AuthFailureException(
          'user-disabled',
          'Your fleet company account is currently suspended. Please contact your fleet manager.',
        );
      }
    }

    // 2. Validate roster driver status (use already-fetched data if provided, else query if rules permit)
    Map<String, dynamic>? driverData = knownDriverData;
    if (driverData == null) {
      try {
        final fleetDriverDoc =
            await _db.collection('drivers').doc(companyId).collection('fleet_drivers').doc(driverId).get();
        if (!fleetDriverDoc.exists || fleetDriverDoc.data() == null) {
          throw const AuthFailureException(
            'unauthorized-role',
            'Your company driver profile was removed by your fleet manager. Please contact your company for assistance.',
          );
        }
        driverData = fleetDriverDoc.data();
      } on FirebaseException catch (e) {
        // Under strict rules, `fleet_drivers` subcollection reads may be restricted to fleet owner/admin.
        if (e.code != 'permission-denied' &&
            !(allowOfflineBypass && (e.code == 'unavailable' || e.code == 'deadline-exceeded'))) {
          rethrow;
        }
      }
    }

    if (driverData != null) {
      final driverStatus = (driverData['status'] ?? '').toString().trim().toLowerCase();
      if (driverStatus == 'suspended' ||
          driverStatus == 'blocked' ||
          driverStatus == 'disabled' ||
          driverStatus == 'inactive') {
        throw const AuthFailureException(
          'user-disabled',
          'Your company driver access has been disabled by your fleet manager.',
        );
      }
    }
  }

  /// Convert Firebase/platform auth errors into clean user-facing messages
  static String mapAuthError(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is AuthFailureException) return error.message;
    if (error is String && error.trim().isNotEmpty && !error.contains('[firebase_auth/')) {
      return error.trim();
    }

    if (error is FirebaseAuthException) {
      switch (error.code.toLowerCase()) {
        case 'user-not-found':
          return 'No account was found with this email. Please sign up or create a new account to continue.';
        case 'wrong-password':
          return 'Incorrect password. Please try again or tap "Forgot Password?" to reset it.';
        case 'invalid-credential':
        case 'invalid-login-credentials':
          return 'Account not found or incorrect email/password. Please check your details or create a new account to continue.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'user-disabled':
          return 'This account has been disabled. Please contact Haujzo Pro support for assistance.';
        case 'email-already-in-use':
          return 'An account with this email already exists. Please sign in instead.';
        case 'weak-password':
          return 'Your password is too weak. Please choose a password with at least 6 characters.';
        case 'too-many-requests':
          return 'Too many failed attempts. Please wait a few minutes and try again.';
        case 'network-request-failed':
          return 'No internet connection. Please check your network and try again.';
        case 'channel-error':
          return 'Please enter both your email address and password to continue.';
        case 'operation-not-allowed':
          return 'Email and password sign-in is currently unavailable. Please contact support.';
        default:
          return fallback;
      }
    }

    return fallback;
  }

  /// Register Driver
  Future<UserCredential> registerWithEmailAndPassword(String email, String password) async {
    try {
      return await _auth.createUserWithEmailAndPassword(email: email, password: password);
    } on FirebaseAuthException catch (e) {
      throw AuthFailureException(
        e.code.toLowerCase(),
        mapAuthError(e, fallback: 'Unable to create your account right now. Please try again.'),
      );
    } catch (_) {
      throw const AuthFailureException(
        'unknown',
        'Unable to create your account right now. Please try again.',
      );
    }
  }

  /// Login Driver (enforces Driver / Corporate Fleet role gate before allowing entry)
  Future<UserCredential> loginWithEmailAndPassword(String email, String password) async {
    isValidatingLogin = true;
    try {
      final credential = await _auth.signInWithEmailAndPassword(email: email, password: password);
      final user = credential.user;
      if (user == null) {
        throw const AuthFailureException(
          'unknown',
          'Unable to sign in right now. Please try again.',
        );
      }

      try {
        await validateDriverAccountAccess(user, allowOfflineBypass: false);
      } catch (roleError) {
        try {
          await _auth.signOut();
        } catch (_) {}
        rethrow;
      }

      return credential;
    } on AuthFailureException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw AuthFailureException(
        e.code.toLowerCase(),
        mapAuthError(e, fallback: 'Unable to sign in right now. Please check your details and try again.'),
      );
    } catch (_) {
      throw const AuthFailureException(
        'unknown',
        'Unable to sign in right now. Please check your connection and try again.',
      );
    } finally {
      isValidatingLogin = false;
    }
  }

  /// Send Password Reset Email
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailureException(
        e.code.toLowerCase(),
        mapAuthError(e, fallback: 'Could not send password reset email. Please try again.'),
      );
    } catch (_) {
      throw const AuthFailureException(
        'unknown',
        'Could not send password reset email. Please check your connection and try again.',
      );
    }
  }

  /// Logout Driver
  Future<void> logout() async {
    try {
      if (deviceStorage.read('is_company_driver') != true) {
        await updateDriverStatus('offline');
      }
      _clearCompanyDriverStorage();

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

  /// Permanently Delete Driver Account Immediately (Self-Service) while Preserving Legal Audit & Ledger Records
  Future<void> deleteAccount({String? password}) async {
    if (deviceStorage.read('is_company_driver') == true) {
      throw 'Company roster driver accounts are managed by your fleet company and cannot be self-deleted.';
    }

    final user = _auth.currentUser;
    if (user == null) {
      throw 'No authenticated account found.';
    }

    final uid = user.uid;
    final email = user.email ?? '';
    final hasPasswordProvider = user.providerData.any((p) => p.providerId == 'password');

    // 1. Verify fresh credentials BEFORE modifying or deleting any Firestore/RTDB data.
    //    This prevents partial data loss if re-authentication fails or the user cancels.
    if (password != null && password.isNotEmpty && email.isNotEmpty) {
      final cred = EmailAuthProvider.credential(email: email, password: password);
      await user.reauthenticateWithCredential(cred);
    } else if (hasPasswordProvider) {
      final tokenResult = await user.getIdTokenResult(true);
      final authTime = tokenResult.authTime;
      final isRecentLogin =
          authTime != null && DateTime.now().difference(authTime) <= const Duration(minutes: 2);
      if (!isRecentLogin) {
        throw FirebaseAuthException(
          code: 'requires-recent-login',
          message: 'Please confirm your password to permanently delete your account.',
        );
      }
    }

    // Prevent authStateChanges listener from racing with local state cleanup while deleting
    isDeletingAccount = true;
    try {
      // 2. Remove live RTDB tracking node & public map telemetry so driver disappears from live dispatch
      try {
        await FirebaseDatabase.instance.ref('drivers_live/$uid').remove();
      } catch (_) {}

      try {
        await _db.collection('drivers_public').doc(uid).delete();
      } catch (_) {}

      // 3. Purge sensitive saved payout wallets & push notifications
      //    (Note: `transactions` and `cancelled_trips` subcollections are intentionally retained for financial/waybill audit)
      for (final sub in ['payment_methods', 'notifications']) {
        try {
          final snap = await _db.collection('drivers').doc(uid).collection(sub).get();
          for (final doc in snap.docs) {
            await doc.reference.delete();
          }
        } catch (_) {}
      }

      // 4. Archive primary `drivers/$uid` & `Users/$uid` documents (no deletion request submitted):
      //    - Preserves: basic identity/contact snapshot, vehicle & license details, and trip/financial totals.
      //    - Clears: live GPS coordinates, FCM/device push tokens, profile picture, and sets status='offline'.
      //    - Keeps the `deletionRequested`/`deletionRequestedAt` archive schema fields required by Firestore rules.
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

      // 5. Permanently delete Firebase Auth User immediately (session was freshly verified in Step 1)
      await user.delete();

      // 6. Clear local storage & controllers before redirecting to sign-in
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
    } finally {
      isDeletingAccount = false;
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
        final role = (doc.data()?['role'] ?? '').toString().trim().toLowerCase();
        if (allowedDriverRoles.contains(role)) {
          return DriverModel.fromSnapshot(doc);
        }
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
