import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../commons/widgets/loader/loaders.dart';
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../../data/services/notification_service.dart';
import '../models/driver_model.dart';
import '../../personalization/screens/verification/didit_verification_screen.dart';

class SignupController extends GetxController {
  final firstName = TextEditingController();
  final lastName = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();
  final licensePlate = TextEditingController();
  final licenseNumber = TextEditingController();
  final vehicleModel = TextEditingController();
  final RxString selectedVehicleType = 'truck'.obs;
  final hidePassword = true.obs;
  final isLoading = false.obs;
  final signupFormKey = GlobalKey<FormState>();

  // Account Type: 'individual' (Driver KYC) vs 'business' (Company Fleet KYB)
  final RxString accountType = 'individual'.obs;
  final RxBool privacyPolicyAccepted = false.obs;

  // Company / Fleet Specific Fields
  final companyName = TextEditingController();
  final registrationNumber = TextEditingController(); // TIN / Business Reg No
  final businessAddress = TextEditingController();

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is Map && args['accountType'] != null) {
      accountType.value = args['accountType'].toString();
    } else if (args is String && (args == 'business' || args == 'individual')) {
      accountType.value = args;
    }
  }

  @override
  void onClose() {
    firstName.dispose();
    lastName.dispose();
    email.dispose();
    phone.dispose();
    password.dispose();
    licensePlate.dispose();
    licenseNumber.dispose();
    vehicleModel.dispose();
    companyName.dispose();
    registrationNumber.dispose();
    businessAddress.dispose();
    super.onClose();
  }

  Future<void> signup() async {
    try {
      if (!signupFormKey.currentState!.validate()) return;

      if (!privacyPolicyAccepted.value) {
        Get.snackbar(
          'Agreement Required',
          'Please agree to the Haujzo Pro Terms of Service and Privacy Policy to continue.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.red.shade800,
          colorText: Colors.white,
        );
        return;
      }

      isLoading.value = true;
      final authRepo = Get.find<AuthenticationRepository>();
      authRepo.isSigningUp = true;
      try {
        final userCred = await authRepo.registerWithEmailAndPassword(email.text.trim(), password.text.trim());

        final isBusiness = accountType.value == 'business';

        final newDriver = DriverModel(
          id: userCred.user!.uid,
          firstName: firstName.text.trim(),
          lastName: lastName.text.trim(),
          email: email.text.trim(),
          phoneNumber: phone.text.trim(),
          vehicleType: isBusiness ? 'fleet' : selectedVehicleType.value,
          licensePlate: isBusiness ? '' : licensePlate.text.trim(),
          licenseNumber: isBusiness ? '' : licenseNumber.text.trim(),
          vehicleModel: isBusiness ? '' : vehicleModel.text.trim(),
          status: 'offline',
          accountType: accountType.value,
          companyName: isBusiness ? companyName.text.trim() : '',
          registrationNumber: isBusiness ? registrationNumber.text.trim() : '',
          businessAddress: isBusiness ? businessAddress.text.trim() : '',
          verificationStatus: 'unverified',
          verificationType: isBusiness ? 'kyb' : 'kyc',
          diditStatus: 'Not Started',
          diditVerified: false,
        );

        await authRepo.saveDriverRecord(newDriver);

        if (Get.isRegistered<NotificationService>()) {
          unawaited(NotificationService.instance.syncCurrentUserToken());
        }

        isLoading.value = false;

        Get.snackbar(
          'Registration Successful',
          isBusiness
              ? 'Company Fleet profile created! Please complete DIDIT KYB verification.'
              : 'Driver profile created! Please complete DIDIT KYC verification.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: Colors.green,
          colorText: Colors.white,
          duration: const Duration(seconds: 4),
        );

        Get.offAll(() => const DiditVerificationScreen());
      } finally {
        authRepo.isSigningUp = false;
      }
    } catch (e) {
      isLoading.value = false;
      AvailLoaders.errorSnackBar(
        title: 'Registration Failed',
        message: AuthenticationRepository.mapAuthError(
          e,
          fallback: 'Unable to create your account right now. Please try again.',
        ),
      );
    }
  }
}
