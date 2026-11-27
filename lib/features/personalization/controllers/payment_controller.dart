import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../commons/widgets/loader/loaders.dart';
import '../../../data/repositories/payment/payment_repository.dart';
import '../../../utils/constants/country_codes.dart';
import '../../../utils/popups/full_screen_loader.dart';
import '../../shop/models/payment_details_model.dart';
import '../../shop/models/payment_method_model.dart';

class PaymentController extends GetxController {
  static PaymentController get instance => Get.isRegistered<PaymentController>()
      ? Get.find<PaymentController>()
      : Get.put(PaymentController(), permanent: true);

  // Form fields
  final mobileNumberController = TextEditingController();
  final accountNameController = TextEditingController();
  final cardNumberController = TextEditingController();
  final expiryDateController = TextEditingController();
  final cardHolderNameController = TextEditingController();
  final cvvController = TextEditingController();
  GlobalKey<FormState> paymentFormKey = GlobalKey<FormState>();

  // Reactive selected payment
  final Rx<PaymentDetailsModel> selectedPayment = PaymentDetailsModel.empty().obs;

  final RxBool isLoading = false.obs;

  RxString selectedPaymentType = 'mobile_money'.obs;
  RxString selectedNetwork = 'mtn'.obs;

  final selectedCountryObject = Rx<AvailCountry?>(null);

  // Reactive list of saved payments
  RxList<PaymentDetailsModel> savedPayments = <PaymentDetailsModel>[].obs;

  // Repository
  final PaymentRepository paymentRepository = PaymentRepository();

  @override
  void onInit() {
    super.onInit();
    initUserCountry();
    loadUserPayments();
  }

  void initUserCountry() {
    selectedCountryObject.value = AvailCountry.momoCountries.firstWhere(
      (c) => c.name == 'Ghana',
      orElse: () => AvailCountry.momoCountries.first,
    );
  }

  void setPaymentType(String type, [String network = '']) {
    selectedPaymentType.value = type;
    if (network.isNotEmpty) {
      selectedNetwork.value = network;
    }
  }

  /// Load all saved payments for this driver
  Future<void> loadUserPayments() async {
    try {
      isLoading.value = true;
      final fetchedPayments = await paymentRepository.fetchSavedPayments();
      savedPayments.assignAll(fetchedPayments);

      if (savedPayments.isNotEmpty && selectedPayment.value.id.isEmpty) {
        selectedPayment.value = savedPayments.first;
      }
    } catch (e) {
      // Quiet fail on offline/initial
    } finally {
      isLoading.value = false;
    }
  }

  /// Select a payment method
  void selectPayment(PaymentDetailsModel payment, {bool closePopup = false}) {
    selectedPayment.value = payment;
    if (closePopup && Get.context != null) {
      Navigator.of(Get.context!).pop(payment);
    }
  }

  /// Add new Mobile Money payment method
  Future<bool> addNewPayment() async {
    try {
      final isMobile = selectedPaymentType.value == 'mobile_money';

      if (!isMobile) {
        throw 'Card saving is disabled. Use Paystack Checkout to pay with card.';
      }

      final rawPhone = mobileNumberController.text.trim();
      if (rawPhone.isEmpty) {
        throw 'Please enter your mobile money number';
      }

      final holderName = accountNameController.text.trim();
      if (holderName.length < 2) {
        throw 'Please enter the exact registered Account Name on this Mobile Money wallet';
      }

      if (selectedNetwork.value.isEmpty) {
        throw 'Please select a network (MTN, Telecel, AirtelTigo)';
      }

      final payment = createPaymentModel();

      // Check duplicates
      final existingPayment = savedPayments.firstWhereOrNull((p) {
        if (p.method.type != 'mobile_money') return false;
        final newNumber = PaymentDetailsModel.normalizePhone(payment.mobileNumber);
        final existingNumber = PaymentDetailsModel.normalizePhone(p.mobileNumber);
        return newNumber == existingNumber && p.network?.toLowerCase() == payment.network?.toLowerCase();
      });

      if (existingPayment != null) {
        if ((existingPayment.accountName ?? '').trim().isEmpty) {
          AvailFullScreenLoader.openLoadingDialog('Updating Wallet Account Name...', 'assets/logos/haujzo_pro.png');
          await paymentRepository.updatePaymentAccountName(existingPayment.id, holderName);
          await loadUserPayments();
          AvailFullScreenLoader.stopLoading();
          AvailLoaders.successSnackBar(
            title: 'Account Name Updated',
            message: 'Registered account name "$holderName" saved to your existing wallet.',
          );
          clearFormFields();
          if (Get.context != null && Navigator.of(Get.context!).canPop()) {
            Navigator.of(Get.context!).pop(true);
          }
          return true;
        }
        selectedPayment.value = existingPayment;
        AvailLoaders.successSnackBar(
          title: 'Already Saved',
          message: 'This Mobile Money number is already saved in your wallet list.',
        );
        clearFormFields();
        return false;
      }

      AvailFullScreenLoader.openLoadingDialog('Saving Payment Method...', 'assets/logos/haujzo_pro.png');

      final id = await paymentRepository.storePaymentDetails(payment);
      payment.id = id;

      savedPayments.add(payment);
      selectedPayment.value = payment;

      AvailFullScreenLoader.stopLoading();

      AvailLoaders.successSnackBar(
        title: 'Success',
        message: 'Payment method saved securely to your wallet.',
      );

      clearFormFields();
      if (Get.context != null && Navigator.of(Get.context!).canPop()) {
        Navigator.of(Get.context!).pop(true);
      }
      return true;
    } catch (e) {
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Error Saving Payment',
        message: e.toString(),
      );
      return false;
    }
  }

  /// Prepare the form to edit an existing wallet
  void prepareEditPayment(PaymentDetailsModel payment) {
    selectedPaymentType.value = payment.method.type.isNotEmpty ? payment.method.type : 'mobile_money';
    selectedNetwork.value = (payment.network ?? payment.method.code).toLowerCase();
    accountNameController.text = (payment.accountName ?? '').trim();

    // Parse and prefill mobile number & country
    final rawNumber = (payment.mobileNumber ?? '').trim();
    if (rawNumber.isNotEmpty) {
      final foundCountry = AvailCountry.momoCountries.firstWhereOrNull((c) {
        final codeNoPlus = c.phoneCode.replaceAll('+', '');
        return rawNumber.startsWith(c.phoneCode) || rawNumber.startsWith(codeNoPlus);
      });

      if (foundCountry != null) {
        selectedCountryObject.value = foundCountry;
        var localNum = rawNumber;
        if (localNum.startsWith(foundCountry.phoneCode)) {
          localNum = localNum.substring(foundCountry.phoneCode.length);
        } else if (localNum.startsWith(foundCountry.phoneCode.replaceAll('+', ''))) {
          localNum = localNum.substring(foundCountry.phoneCode.replaceAll('+', '').length);
        }
        if (!localNum.startsWith('0')) {
          localNum = '0$localNum';
        }
        mobileNumberController.text = localNum;
      } else {
        mobileNumberController.text = rawNumber;
      }
    } else {
      mobileNumberController.clear();
    }
  }

  /// Update existing Mobile Money payment method
  Future<bool> updateExistingPayment(PaymentDetailsModel originalPayment) async {
    try {
      final isMobile = selectedPaymentType.value == 'mobile_money';
      if (!isMobile) {
        throw 'Only Mobile Money wallets can be edited.';
      }

      final rawPhone = mobileNumberController.text.trim();
      if (rawPhone.isEmpty) {
        throw 'Please enter your mobile money number';
      }

      final holderName = accountNameController.text.trim();
      if (holderName.length < 2) {
        throw 'Please enter the exact registered Account Name on this Mobile Money wallet';
      }

      if (selectedNetwork.value.isEmpty) {
        throw 'Please select a network (MTN, Telecel, AirtelTigo)';
      }

      final updatedPayment = createPaymentModel(id: originalPayment.id, createdAt: originalPayment.createdAt);

      // Check duplicates against other wallets
      final duplicate = savedPayments.firstWhereOrNull((p) {
        if (p.id == originalPayment.id) return false;
        if (p.method.type != 'mobile_money') return false;
        final newNumber = PaymentDetailsModel.normalizePhone(updatedPayment.mobileNumber);
        final existingNumber = PaymentDetailsModel.normalizePhone(p.mobileNumber);
        return newNumber == existingNumber && p.network?.toLowerCase() == updatedPayment.network?.toLowerCase();
      });

      if (duplicate != null) {
        throw 'Another saved wallet already uses this Mobile Money number on ${updatedPayment.network?.toUpperCase()}.';
      }

      AvailFullScreenLoader.openLoadingDialog('Updating Wallet Details...', 'assets/logos/haujzo_pro.png');

      await paymentRepository.updatePaymentDetails(updatedPayment);

      final idx = savedPayments.indexWhere((p) => p.id == originalPayment.id);
      if (idx != -1) {
        savedPayments[idx] = updatedPayment;
      }
      if (selectedPayment.value.id == originalPayment.id) {
        selectedPayment.value = updatedPayment;
      }
      savedPayments.refresh();

      AvailFullScreenLoader.stopLoading();

      AvailLoaders.successSnackBar(
        title: 'Wallet Updated',
        message: 'Your wallet details have been successfully updated.',
      );

      clearFormFields();
      if (Get.context != null && Navigator.of(Get.context!).canPop()) {
        Navigator.of(Get.context!).pop(true);
      }
      return true;
    } catch (e) {
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Error Updating Wallet',
        message: e.toString(),
      );
      return false;
    }
  }

  void clearFormFields() {
    mobileNumberController.clear();
    accountNameController.clear();
    cardNumberController.clear();
    expiryDateController.clear();
    cvvController.clear();
  }

  /// Delete payment method
  Future<void> deletePayment(String paymentId) async {
    try {
      Get.defaultDialog(
        title: 'Delete Payment Method',
        middleText: 'Are you sure you want to remove this payment method from your wallet?',
        onConfirm: () async {
          Navigator.of(Get.overlayContext!).pop();
          AvailLoaders.customToast(message: 'Removing...');

          await paymentRepository.deletePaymentMethod(paymentId);

          savedPayments.removeWhere((element) => element.id == paymentId);

          if (selectedPayment.value.id == paymentId) {
            selectedPayment.value = savedPayments.isNotEmpty
                ? savedPayments.first
                : PaymentDetailsModel.empty();
          }

          AvailLoaders.customToast(message: 'Payment method removed successfully');
        },
        onCancel: () {},
        textConfirm: 'Delete',
        textCancel: 'Cancel',
        confirmTextColor: Colors.white,
        buttonColor: Colors.red,
      );
    } catch (e) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Failed to delete payment: $e');
    }
  }

  PaymentDetailsModel createPaymentModel({String id = '', DateTime? createdAt}) {
    final isMobile = selectedPaymentType.value == 'mobile_money';
    String? formattedNumber;

    if (isMobile) {
      final raw = mobileNumberController.text.trim();
      final phoneCode = selectedCountryObject.value?.phoneCode ?? '+233';

      var cleanedPhone = raw.replaceAll(RegExp(r'[\s\-]'), '');
      if (cleanedPhone.startsWith(phoneCode)) {
        cleanedPhone = cleanedPhone.substring(phoneCode.length);
      } else if (cleanedPhone.startsWith(phoneCode.replaceAll('+', ''))) {
        cleanedPhone = cleanedPhone.substring(phoneCode.replaceAll('+', '').length);
      }

      if (cleanedPhone.startsWith('0')) {
        cleanedPhone = cleanedPhone.substring(1);
      }

      formattedNumber = '$phoneCode$cleanedPhone';
    }

    final last4Digits = isMobile && mobileNumberController.text.length >= 4
        ? mobileNumberController.text.substring(mobileNumberController.text.length - 4)
        : null;

    final networkName = _getNetworkDisplay(selectedNetwork.value);

    return PaymentDetailsModel(
      id: id,
      method: PaymentMethodModel(
        id: id,
        name: networkName,
        image: '',
        code: selectedNetwork.value,
        type: 'mobile_money',
      ),
      network: isMobile ? selectedNetwork.value : null,
      accountName: accountNameController.text.trim(),
      mobileNumber: formattedNumber,
      last4: last4Digits,
      createdAt: createdAt ?? DateTime.now(),
    );
  }

  String _getNetworkDisplay(String networkCode) {
    switch (networkCode.toLowerCase()) {
      case 'mtn':
        return 'MTN Mobile Money';
      case 'telecel':
      case 'vodafone':
      case 'vod':
        return 'Telecel Cash';
      case 'airteltigo':
      case 'atl':
        return 'AirtelTigo Money';
      default:
        return '${networkCode.toUpperCase()} Mobile Money';
    }
  }
}
