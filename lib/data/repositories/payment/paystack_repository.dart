import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../../../features/shop/models/paystack_model.dart';

class PaystackRepository extends GetxController {
  static PaystackRepository get instance =>
      Get.isRegistered<PaystackRepository>() ? Get.find<PaystackRepository>() : Get.put(PaystackRepository());

  final FirebaseFunctions _functions = FirebaseFunctions.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final Rx<PaystackModel> paystackConfig = PaystackModel.empty().obs;

  @override
  void onInit() {
    super.onInit();
    // Note: app_settings/payment_gateway contains secret keys and is admin-restricted in firestore.rules.
    // The public key is securely returned by the `initializePayment` Cloud Function when needed.
  }

  /// Fetch Paystack livePublicKey configuration (no-op on client since payment_gateway is admin-gated;
  /// `initializeTransaction` populates `paystackConfig` from the Cloud Function response).
  Future<PaystackModel> fetchPaystackConfig() async {
    return paystackConfig.value;
  }

  /// Initialize a Paystack transaction via secure Cloud Function
  Future<Map<String, dynamic>> initializeTransaction({
    required String email,
    required double amount,
    String? callbackUrl,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      if (kDebugMode) {
        print('🔵 INITIALIZING PAYSTACK: email=$email, amount=$amount GHS');
      }
      final HttpsCallable callable = _functions.httpsCallable('initializePayment');
      final response = await callable.call({
        'email': email,
        'amount': amount,
        'callback_url': callbackUrl ?? 'https://availprime.com/paystack-redirect',
        if (metadata != null) 'metadata': metadata,
      });

      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['publicKey'] != null && data['publicKey'].toString().isNotEmpty) {
        paystackConfig.value = PaystackModel(
          testPublicKey: paystackConfig.value.testPublicKey,
          livePublicKey: data['publicKey'].toString(),
          isLive: true,
        );
      }
      if (kDebugMode) {
        print('🟢 INIT RESPONSE: $data');
      }
      return data;
    } catch (e) {
      if (kDebugMode) {
        print('🔴 INIT ERROR: $e');
        if (e is FirebaseFunctionsException) {
          print('🔴 ERROR CODE: ${e.code} | MESSAGE: ${e.message} | DETAILS: ${e.details}');
        }
      }
      if (e is FirebaseFunctionsException) {
        throw e.message ?? 'Paystack Initialization Error';
      }
      throw 'Paystack Initialization Error: $e';
    }
  }

  /// Verify a Paystack transaction via secure Cloud Function
  Future<Map<String, dynamic>> verifyTransaction({
    required String reference,
    required String userId,
    double? usdAmount,
    String? phone,
    String? network,
    String type = 'commission_settlement',
  }) async {
    try {
      final HttpsCallable callable = _functions.httpsCallable('verifyPaystackPayment');
      final response = await callable.call({
        'reference': reference,
        'userId': userId,
        if (usdAmount != null) 'usdAmount': usdAmount,
        if (phone != null) 'phone': phone,
        if (network != null) 'network': network,
        'type': type,
      });

      return Map<String, dynamic>.from(response.data as Map);
    } catch (e) {
      if (e is FirebaseFunctionsException) {
        throw e.message ?? 'Paystack Verification Error';
      }
      throw 'Paystack Verification Error: $e';
    }
  }

  /// Charge Mobile Money directly via Paystack `/charge` Cloud Function
  Future<Map<String, dynamic>> chargeMobileMoney({
    required String email,
    required double amount,
    required String phone,
    required String network,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final HttpsCallable callable = _functions.httpsCallable('chargeMobileMoney');
      final response = await callable.call({
        'email': email,
        'amount': amount,
        'phone': phone,
        'network': network,
        if (metadata != null) 'metadata': metadata,
      });

      return Map<String, dynamic>.from(response.data as Map);
    } catch (e) {
      if (e is FirebaseFunctionsException) {
        if (kDebugMode) {
          print('🔴 MOMO FUNCTION ERROR: code=${e.code}, message=${e.message}, details=${e.details}');
        }
        throw e.message ?? e.details?.toString() ?? 'Mobile Money charge failed';
      }
      throw 'Mobile Money Charge Error: $e';
    }
  }

  /// Charge with saved authorization code
  Future<Map<String, dynamic>> chargeWithAuthorization({
    required String email,
    required double amount,
    required String authorizationCode,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final HttpsCallable callable = _functions.httpsCallable('chargeWithAuthorization');
      final response = await callable.call({
        'email': email,
        'amount': amount,
        'authorization_code': authorizationCode,
        if (metadata != null) 'metadata': metadata,
      });

      return Map<String, dynamic>.from(response.data as Map);
    } catch (e) {
      if (e is FirebaseFunctionsException) {
        throw e.message ?? 'Paystack Authorization Charge Error';
      }
      throw 'Paystack Authorization Charge Error: $e';
    }
  }

  /// Submit OTP for Card Payment (Zero-Trace)
  Future<Map<String, dynamic>> verifyTransactionWithOtp({
    required String otp,
    required String reference,
  }) async {
    try {
      final HttpsCallable callable = _functions.httpsCallable('submitPaystackOtp');
      final response = await callable.call({
        'otp': otp,
        'reference': reference,
      });

      return Map<String, dynamic>.from(response.data as Map);
    } catch (e) {
      if (e is FirebaseFunctionsException) {
        throw e.message ?? 'OTP Verification Error';
      }
      throw 'OTP Verification Error: $e';
    }
  }

  /// Submit OTP for Mobile Money Payment (Zero-Trace)
  Future<Map<String, dynamic>> verifyMoMoWithOtp({
    required String otp,
    required String reference,
  }) async {
    try {
      final HttpsCallable callable = _functions.httpsCallable('submitMoMoOtp');
      final response = await callable.call({
        'otp': otp,
        'reference': reference,
      });

      return Map<String, dynamic>.from(response.data as Map);
    } catch (e) {
      if (e is FirebaseFunctionsException) {
        throw e.message ?? 'MoMo OTP Verification Error';
      }
      throw 'MoMo OTP Verification Error: $e';
    }
  }
}
