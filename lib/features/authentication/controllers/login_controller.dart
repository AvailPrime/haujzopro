import 'package:cloud_functions/cloud_functions.dart';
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
      final friendlyMessage = AuthenticationRepository.mapAuthError(
        e,
        fallback: 'Unable to sign in right now. Please check your details and try again.',
      );
      final isNotFound = e is AuthFailureException && e.isAccountNotFound;
      final isUnauthorized = e is AuthFailureException && e.isUnauthorizedRole;
      final showSignUpAction = e is AuthFailureException && e.shouldSuggestSignUp;

      final title = isUnauthorized
          ? 'Access Restricted'
          : (isNotFound ? 'Account Not Found' : 'Sign In Failed');

      AvailLoaders.errorSnackBar(
        title: title,
        message: friendlyMessage,
        duration: (showSignUpAction || isUnauthorized) ? 6 : 4,
        mainButton: showSignUpAction
            ? TextButton(
                onPressed: () {
                  if (Get.isSnackbarOpen) Get.back();
                  Get.toNamed(AvailRoutes.signup);
                },
                child: const Text(
                  'Sign Up',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              )
            : null,
      );
    }
  }

  /// Send a Firebase password reset link for Solo Driver / Fleet Owner accounts
  Future<bool> sendPasswordResetEmail(String rawEmail) async {
    final targetEmail = rawEmail.trim();
    if (targetEmail.isEmpty || !GetUtils.isEmail(targetEmail)) {
      AvailLoaders.errorSnackBar(
        title: 'Invalid Email',
        message: 'Please enter a valid registered email address.',
      );
      return false;
    }

    try {
      isLoading.value = true;
      await Get.find<AuthenticationRepository>().sendPasswordResetEmail(targetEmail);
      isLoading.value = false;
      AvailLoaders.successSnackBar(
        title: 'Reset Link Sent',
        message: 'Password reset instructions have been sent to $targetEmail.',
      );
      return true;
    } catch (e) {
      isLoading.value = false;
      AvailLoaders.errorSnackBar(
        title: 'Password Reset Failed',
        message: AuthenticationRepository.mapAuthError(
          e,
          fallback: 'Could not send password reset email. Please try again.',
        ),
      );
      return false;
    }
  }

  /// Sign In as a Company Driver using Phone Number + PIN via server-side Cloud Function
  /// (rate-limited, scrypt-hashed PIN verification, signed Firebase Auth Custom Token).
  Future<void> companyDriverSignIn([GlobalKey<FormState>? formKey]) async {
    try {
      final key = formKey ?? driverLoginFormKey;
      if (key.currentState != null && !key.currentState!.validate()) return;

      isLoading.value = true;
      HapticFeedback.lightImpact();

      final inputPhone = driverPhone.text.trim();
      final inputPin = driverPin.text.trim();

      debugPrint('[COMPANY DRIVER LOGIN] Calling Cloud Function companyDriverLogin | phone=$inputPhone | pinLength=${inputPin.length}');

      final callable = FirebaseFunctions.instance.httpsCallable('companyDriverLogin');
      final response = await callable.call<dynamic>({
        'phone': inputPhone,
        'pin': inputPin,
      });

      debugPrint('[COMPANY DRIVER LOGIN] Cloud Function responded | hasData=${response.data != null}');

      final rawData = response.data;
      if (rawData is! Map) {
        debugPrint('[COMPANY DRIVER LOGIN] Unexpected payload type: ${rawData.runtimeType}');
        throw const AuthFailureException(
          'unknown',
          'Unable to complete company driver sign-in right now. Please try again.',
        );
      }

      final payload = Map<String, dynamic>.from(rawData);
      final customToken = (payload['customToken'] ?? '').toString().trim();
      final driverData = payload['driver'] is Map
          ? Map<String, dynamic>.from(payload['driver'] as Map)
          : <String, dynamic>{};
      final companyData = payload['company'] is Map
          ? Map<String, dynamic>.from(payload['company'] as Map)
          : <String, dynamic>{};

      final driverId = (driverData['id'] ?? '').toString().trim();
      final driverName = (driverData['fullName'] ?? 'Fleet Driver').toString();
      final companyId = (companyData['id'] ?? '').toString().trim();
      final companyName = (companyData['name'] ?? 'Fleet Company').toString();
      final companyPhone = (companyData['phone'] ?? '').toString().trim();

      debugPrint('[COMPANY DRIVER LOGIN] Verified server payload | driverId=$driverId | companyId=$companyId | companyName=$companyName | hasToken=${customToken.isNotEmpty}');

      if (customToken.isEmpty || driverId.isEmpty || companyId.isEmpty) {
        throw const AuthFailureException(
          'unknown',
          'Incomplete company driver credentials returned by server. Please try again.',
        );
      }

      final authRepo = Get.find<AuthenticationRepository>();
      final storage = GetStorage();

      authRepo.isValidatingLogin = true;
      try {
        debugPrint('[COMPANY DRIVER LOGIN] Signing in to Firebase Auth with custom token...');
        final cred = await FirebaseAuth.instance.signInWithCustomToken(customToken);
        debugPrint('[COMPANY DRIVER LOGIN] Firebase Auth custom-token sign-in succeeded | uid=${cred.user?.uid}');

        // Persist Company Driver session in GetStorage once signed in with server-minted token
        storage.write('is_company_driver', true);
        storage.write('company_driver_id', driverId);
        storage.write('company_id', companyId);
        storage.write('company_name', companyName);
        if (companyPhone.isNotEmpty) {
          storage.write('company_phone', companyPhone);
        } else {
          storage.remove('company_phone');
        }
        storage.write('company_driver_name', driverName);
        storage.write('company_driver_phone', driverData['phoneNumber'] ?? inputPhone);
        storage.write('company_driver_truck_plate', driverData['assignedTruckPlate'] ?? '');
        storage.write('company_driver_truck_id', driverData['assignedTruckId'] ?? '');
        storage.write('company_driver_license', driverData['licenseNumber'] ?? '');
        final currentBookingId = (driverData['currentBookingId'] ?? '').toString();
        if (currentBookingId.isNotEmpty) {
          storage.write('company_driver_current_booking_id', currentBookingId);
        } else {
          storage.remove('company_driver_current_booking_id');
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
      } finally {
        authRepo.isValidatingLogin = false;
      }
    } on FirebaseFunctionsException catch (e, stackTrace) {
      isLoading.value = false;
      debugPrint('[COMPANY DRIVER LOGIN] FirebaseFunctionsException | code=${e.code} | message=${e.message} | details=${e.details}\n$stackTrace');
      final serverMessage = (e.message ?? '').trim();
      final isUnavailable = e.code == 'unavailable' || e.code == 'deadline-exceeded';
      AvailLoaders.errorSnackBar(
        title: e.code == 'resource-exhausted' ? 'Login Temporarily Locked' : 'Driver Login Failed',
        message: isUnavailable
            ? 'Unable to reach the server. Please check your internet connection and try again.'
            : (serverMessage.isNotEmpty
                ? serverMessage
                : 'Unable to sign in as a company driver right now. Please try again.'),
        duration: e.code == 'resource-exhausted' ? 6 : 4,
      );
    } on FirebaseAuthException catch (e, stackTrace) {
      isLoading.value = false;
      debugPrint('[COMPANY DRIVER LOGIN] FirebaseAuthException | code=${e.code} | message=${e.message}\n$stackTrace');
      AvailLoaders.errorSnackBar(
        title: 'Driver Login Failed',
        message: AuthenticationRepository.mapAuthError(
          e,
          fallback: 'Unable to sign in as a company driver right now. Please try again.',
        ),
      );
    } catch (e, stackTrace) {
      isLoading.value = false;
      debugPrint('[COMPANY DRIVER LOGIN] Unexpected error: $e\n$stackTrace');
      AvailLoaders.errorSnackBar(
        title: 'Driver Login Failed',
        message: AuthenticationRepository.mapAuthError(
          e,
          fallback: 'Unable to sign in as a company driver right now. Please try again.',
        ),
      );
    }
  }
}
