import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../commons/widgets/loader/loaders.dart';
import '../../../data/repositories/authentication/authentication_repository.dart';
import '../../../data/repositories/bookings/booking_repository.dart';
import '../../../data/repositories/payment/paystack_repository.dart';
import '../../../data/repositories/pricing/pricing_repository.dart';
import '../../../utils/formatters/formatter.dart';
import '../../../utils/popups/full_screen_loader.dart';
import '../../personalization/controllers/localization_controller.dart';
import '../models/pricing_config_model.dart';
import '../models/booking_model.dart';
import '../screens/paystack/otp_verification_sheet.dart';
import '../screens/paystack/paystack_webview_screen.dart';

class DriverEarningsController extends GetxController with WidgetsBindingObserver {
  static DriverEarningsController get instance => Get.find();

  final GetStorage _storage = GetStorage();
  final PaystackRepository paystackRepository = Get.put(PaystackRepository());

  // Gross & Net Earnings
  final RxDouble todayEarnings = 0.0.obs;        // Today's Gross Fare
  final RxDouble todayNetEarnings = 0.0.obs;     // Today's Net Payout (95%)
  final RxDouble totalEarnings = 0.0.obs;        // Total Gross Earnings
  final RxDouble totalNetEarnings = 0.0.obs;     // Total Net Driver Payout (95%)
  final RxDouble totalPlatformFee = 0.0.obs;     // Total 5% Platform Fee across completed trips

  // Platform Fee Settlement & Balance
  final RxDouble commissionOwed = 0.0.obs;      // Pending 5% platform fee owed for cash trips
  final RxDouble totalCommissionPaid = 0.0.obs; // Total platform fee paid via MoMo / Paystack
  final RxBool isCommissionBlocked = false.obs;
  final RxInt completedTripsCount = 0.obs;

  // Driver Contact Info for Pre-filling MoMo & Paystack
  final RxString driverPhone = ''.obs;
  final RxString driverEmail = ''.obs;

  // Pending Paystack Verification State
  final RxString pendingReference = ''.obs;
  bool _isVerifying = false;
  bool _isLaunchingPayment = false;
  bool _isSyncingCashCommissions = false;
  Timer? _verificationTimer;

  final RxList<BookingModel> completedBookings = <BookingModel>[].obs;
  final RxList<Map<String, dynamic>> settlementTransactions = <Map<String, dynamic>>[].obs;
  final RxBool isLoading = true.obs;
  final RxString debugMessage = ''.obs;

  // Dynamic pricing & rates config loaded from app_settings/pricing_config
  final Rx<PricingConfigModel> pricingConfig = PricingConfigModel.defaultDefaults().obs;

  double _profileGross = 0.0;
  int _profileTrips = 0;

  StreamSubscription? _earningsSubscription;
  StreamSubscription? _driverProfileSubscription;
  StreamSubscription? _transactionsSubscription;
  StreamSubscription? _pricingSubscription;
  StreamSubscription<User?>? _authSubscription;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _restorePendingPaymentState();
    _listenToPricingConfig();
    fetchEarningsData();

    // Re-fetch instantly whenever auth state emits a valid logged-in user
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        driverEmail.value = user.email ?? '';
        fetchEarningsData();
      }
    });
  }

  void _listenToPricingConfig() {
    _pricingSubscription?.cancel();
    final pricingRepo = Get.isRegistered<PricingRepository>()
        ? Get.find<PricingRepository>()
        : Get.put(PricingRepository(), permanent: true);

    _pricingSubscription = pricingRepo.getPricingConfigStream().listen((config) {
      pricingConfig.value = config;
      _recalculateTotals();
    });
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _verificationTimer?.cancel();
    _earningsSubscription?.cancel();
    _driverProfileSubscription?.cancel();
    _transactionsSubscription?.cancel();
    _pricingSubscription?.cancel();
    _authSubscription?.cancel();
    super.onClose();
  }

  void _restorePendingPaymentState() {
    final savedRef = _storage.read<String>('pendingCommissionReference') ?? '';
    pendingReference.value = savedRef;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final savedRef = _storage.read<String>('pendingCommissionReference');
      if (savedRef != null && savedRef.isNotEmpty && !_isVerifying) {
        if (kDebugMode) {
          print('🔄 [PAYSTACK] App resumed, checking pending commission reference: $savedRef');
        }
        verifyCommissionPayment(savedRef);
      }
    }
  }

  Future<void> _syncPendingCashCommissionsFromServer() async {
    if (_isSyncingCashCommissions) return;
    final isCompanyDriver = _storage.read('is_company_driver') == true;
    if (isCompanyDriver) return;
    final authUser = AuthenticationRepository.instance.authUser ?? FirebaseAuth.instance.currentUser;
    if (authUser == null || authUser.uid.startsWith('fleet_')) return;

    _isSyncingCashCommissions = true;
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('syncDriverPendingCashCommissions')
          .call()
          .timeout(const Duration(seconds: 10));
      if (kDebugMode) {
        print('[EARNINGS DEBUG] Server cash commission sync result: ${result.data}');
      }
    } catch (e) {
      if (kDebugMode) {
        print('[EARNINGS DEBUG] Server cash commission sync skipped/failed: $e');
      }
    } finally {
      _isSyncingCashCommissions = false;
    }
  }

  void fetchEarningsData() {
    final authUser = AuthenticationRepository.instance.authUser ?? FirebaseAuth.instance.currentUser;
    final driverId = authUser?.uid;

    if (authUser?.email != null && authUser!.email!.isNotEmpty) {
      driverEmail.value = authUser.email!;
    }

    if (kDebugMode) {
      print('[EARNINGS DEBUG] fetchEarningsData triggered. driverId: "$driverId"');
    }

    if (driverId == null || driverId.isEmpty) {
      isLoading.value = false;
      debugMessage.value = 'Waiting for authenticated driver ID...';
      return;
    }

    if (completedBookings.isEmpty) {
      isLoading.value = true;
    }

    // Reconcile any delivered/confirmed cash trips into drivers/{uid}.commissionOwed on the server
    _syncPendingCashCommissionsFromServer();

    Future.delayed(const Duration(seconds: 3), () {
      if (isLoading.value) {
        isLoading.value = false;
      }
    });

    // 1. Stream Driver Financial Profile Document (Filtered to ignore location-only updates)
    _driverProfileSubscription?.cancel();
    _driverProfileSubscription = FirebaseFirestore.instance
        .collection('drivers')
        .doc(driverId)
        .snapshots()
        .listen((doc) {
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final newCommOwed = (data['commissionOwed'] as num?)?.toDouble() ?? 0.0;
        final newCommPaid = (data['totalCommissionPaid'] as num?)?.toDouble() ?? 0.0;
        final newGross = (data['totalGrossEarnings'] as num?)?.toDouble() ?? 0.0;
        final newTrips = (data['completedTripsCount'] as num?)?.toInt() ?? 0;

        final phoneFromDoc = (data['phoneNumber'] ?? data['phone'] ?? '').toString().trim();
        if (phoneFromDoc.isNotEmpty && driverPhone.value.isEmpty) {
          driverPhone.value = phoneFromDoc;
        }
        final emailFromDoc = (data['email'] ?? '').toString().trim();
        if (emailFromDoc.isNotEmpty && driverEmail.value.isEmpty) {
          driverEmail.value = emailFromDoc;
        }

        // ONLY trigger updates if financial metrics actually changed
        if (newCommOwed != commissionOwed.value ||
            newCommPaid != totalCommissionPaid.value ||
            newGross != _profileGross ||
            newTrips != _profileTrips) {
          commissionOwed.value = newCommOwed;
          totalCommissionPaid.value = newCommPaid;
          isCommissionBlocked.value = commissionOwed.value > 0.005;

          // If commissionOwed dropped to 0 (e.g. settled via webhook), clear pending reference
          if (newCommOwed <= 0.005 && pendingReference.value.isNotEmpty) {
            _clearPersistentPaymentData();
          }

          _profileGross = newGross;
          _profileTrips = newTrips;

          if (kDebugMode) {
            print('[EARNINGS DEBUG] Driver Profile Doc loaded: profileGross=$_profileGross, profileTrips=$_profileTrips, commissionOwed=${commissionOwed.value}');
          }

          _recalculateTotals();
        }
      }
    }, onError: (err) {
      if (kDebugMode) print('[EARNINGS DEBUG] Error streaming driver profile: $err');
    });

    // 2. Stream Completed Trips (Filtered to ignore redundant snapshot updates)
    _earningsSubscription?.cancel();
    _earningsSubscription = FirebaseFirestore.instance
        .collection('bookings')
        .where('driverId', isEqualTo: driverId)
        .snapshots()
        .listen(
      (snapshot) {
        final bookings = <BookingModel>[];

        for (var doc in snapshot.docs) {
          final data = doc.data();
          final rawStatus = (data['status']?.toString() ?? '').toLowerCase().trim();

          final rawDriverId = (data['driverId']?.toString() ??
                  data['driver_id']?.toString() ??
                  data['assignedDriverId']?.toString() ??
                  (data['driver'] is Map ? data['driver']['id']?.toString() : null) ??
                  '')
              .trim();

          final rawUserId = (data['userId']?.toString() ?? '').trim();

          if (doc.id.startsWith('cx_') ||
              rawStatus == 'cancelled' ||
              rawStatus == 'canceled' ||
              rawStatus == 'released' ||
              rawStatus == 'rejected' ||
              rawStatus == 'expired') {
            continue;
          }

          final isCompletedStatus = rawStatus == 'delivered' ||
              rawStatus == 'completed' ||
              rawStatus == 'finished' ||
              rawStatus == 'done';

          final isMatchingDriver = (rawDriverId.isNotEmpty && rawDriverId == driverId) ||
              (rawUserId.isNotEmpty && rawUserId == driverId);

          if (isCompletedStatus && isMatchingDriver) {
            try {
              final booking = BookingModel.fromSnapshot(doc);
              if (booking.isCompletedStatus && !booking.isCancelledStatus && !booking.isCancelledRecord) {
                bookings.add(booking);
              }
            } catch (e) {
              if (kDebugMode) print('[EARNINGS DEBUG] -> Error parsing booking doc [${doc.id}]: $e');
            }
          }
        }

        bookings.sort((a, b) => b.timestamp.compareTo(a.timestamp));

        final currentIds = completedBookings.map((b) => b.id).join(',');
        final newIds = bookings.map((b) => b.id).join(',');

        if (currentIds != newIds) {
          if (kDebugMode) {
            print('[EARNINGS DEBUG] TOTAL MATCHED COMPLETED BOOKINGS FOR DRIVER "$driverId": ${bookings.length}');
          }
          completedBookings.value = bookings;
          debugMessage.value = 'Total raw bookings: ${snapshot.docs.length}, matched: ${bookings.length}';
          _recalculateTotals();
        }

        isLoading.value = false;
      },
      onError: (err) {
        if (kDebugMode) print('[EARNINGS DEBUG] Error streaming completed bookings: $err');
        debugMessage.value = 'Stream error: $err';
        isLoading.value = false;
      },
    );

    // 3. Stream Settlement Transactions History
    _transactionsSubscription?.cancel();
    _transactionsSubscription = FirebaseFirestore.instance
        .collection('drivers')
        .doc(driverId)
        .collection('transactions')
        .snapshots()
        .listen((snapshot) {
      final txs = snapshot.docs
          .map((doc) => doc.data())
          .where((data) {
            final type = data['type']?.toString().toLowerCase() ?? '';
            return type == 'commission_settlement' || type == 'settlement' || type == 'momo_payment';
          })
          .toList();

      txs.sort((a, b) {
        final msA = a['createdAtMs'] as int? ?? 0;
        final msB = b['createdAtMs'] as int? ?? 0;
        return msB.compareTo(msA);
      });
      settlementTransactions.value = txs;
    });
  }

  /// Recalculates total cumulative gross earnings, net driver payout,
  /// dynamic platform fees per journey type, completed trips count, and today's earnings.
  void _recalculateTotals() {
    double calculatedGross = 0.0;
    double calculatedNet = 0.0;
    double calculatedPlatformFee = 0.0;

    double todayGross = 0.0;
    double todayNet = 0.0;
    final now = DateTime.now();
    final config = pricingConfig.value;

    for (var booking in completedBookings) {
      final gross = booking.price;
      calculatedGross += gross;

      // Determine dynamic platform fee for this trip
      final double fee;
      final double net;

      if (booking.platformFee != null && booking.platformFee! > 0) {
        fee = booking.platformFee!;
        net = booking.driverPayout ?? (gross - fee);
      } else {
        final categoryConfig = config.getCategoryForDistance(booking.distance);
        final rate = categoryConfig.platformCommissionPercent / 100.0;
        fee = double.parse((gross * rate).toStringAsFixed(2));
        net = double.parse((gross - fee).toStringAsFixed(2));
      }

      calculatedPlatformFee += fee;
      calculatedNet += net;

      final dt = booking.timestamp;
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        todayGross += gross;
        todayNet += net;
      }
    }

    todayEarnings.value = todayGross;
    todayNetEarnings.value = todayNet;

    final finalGross = _profileGross > calculatedGross ? _profileGross : calculatedGross;
    final finalTrips = _profileTrips > completedBookings.length ? _profileTrips : completedBookings.length;

    totalEarnings.value = finalGross;

    if (calculatedGross > 0) {
      totalNetEarnings.value = calculatedNet;
      totalPlatformFee.value = calculatedPlatformFee;
    } else {
      // Fallback if no bookings are parsed yet but profile numbers exist
      final defaultRate = (config.platformCommissionPercent / 100.0).clamp(0.05, 0.25);
      final defaultFee = finalGross * defaultRate;
      totalPlatformFee.value = defaultFee;
      totalNetEarnings.value = finalGross - defaultFee;
    }

    completedTripsCount.value = finalTrips;
  }

  /// Calculates dynamic platform fee and net payout for a single booking
  Map<String, dynamic> calculateTripFeeBreakdown(BookingModel booking) {
    final gross = booking.price;
    final config = pricingConfig.value;
    final category = config.getCategoryForDistance(booking.distance);

    final double fee;
    final double net;
    final double percent;
    final String categoryName;

    if (booking.platformFee != null && booking.platformFee! > 0) {
      fee = booking.platformFee!;
      percent = booking.platformCommissionPercent ??
          (gross > 0 ? (fee / gross) * 100.0 : category.platformCommissionPercent);
      net = booking.driverPayout ?? (gross - fee);
      categoryName = booking.journeyCategory.isNotEmpty ? booking.journeyCategory : category.categoryName;
    } else {
      categoryName = booking.journeyCategory.isNotEmpty ? booking.journeyCategory : category.categoryName;
      percent = category.platformCommissionPercent;
      fee = double.parse((gross * (percent / 100.0)).toStringAsFixed(2));
      net = double.parse((gross - fee).toStringAsFixed(2));
    }

    return {
      'categoryName': categoryName,
      'commissionPercent': percent,
      'platformFee': fee,
      'driverNetPayout': net,
    };
  }

  /// Maps UI network name to Paystack provider code (`mtn`, `vod`, `atl`)
  String mapNetworkToPaystack(String network) {
    final lower = network.toLowerCase().trim();
    if (lower.contains('mtn')) return 'mtn';
    if (lower.contains('telecel') || lower.contains('vodafone') || lower == 'vod') return 'telecel';
    if (lower.contains('airtel') || lower.contains('tigo') || lower == 'atl') return 'airteltigo';
    return 'mtn';
  }

  /// Normalize USD amount to GHS for Paystack processing
  double getNormalizedGHSAmount(double usdAmount) {
    final ghs = LocalizationController.instance.convertUSDToGHS(usdAmount);
    return ghs < 0.10 ? 0.10 : double.parse(ghs.toStringAsFixed(2));
  }

  /// Cancel active Paystack loading / polling
  void cancelPaymentLoading({bool showMessage = true}) {
    _verificationTimer?.cancel();
    _isLaunchingPayment = false;
    _isVerifying = false;
    AvailFullScreenLoader.stopLoading();
    if (showMessage) {
      AvailLoaders.customToast(message: 'Payment processing cancelled.');
    }
  }

  void _clearPersistentPaymentData() {
    AvailFullScreenLoader.stopLoading();
    _verificationTimer?.cancel();
    _storage.remove('pendingCommissionReference');
    _storage.remove('pendingCommissionUsdAmount');
    _storage.remove('pendingCommissionGhsAmount');
    _storage.remove('pendingCommissionPhone');
    _storage.remove('pendingCommissionNetwork');
    pendingReference.value = '';
  }

  /// Process Driver Mobile Money Payment via Paystack Cloud Functions to settle pending commission fee
  Future<bool> payCommissionFee(
    double usdAmount,
    String phone,
    String network, {
    bool useWebViewCheckout = false,
  }) async {
    if (_isLaunchingPayment) return false;

    final authUser = AuthenticationRepository.instance.authUser ?? FirebaseAuth.instance.currentUser;
    final driverId = authUser?.uid;
    if (driverId == null || driverId.isEmpty) {
      AvailLoaders.errorSnackBar(title: 'Authentication Required', message: 'Please log in to settle your commission fee.');
      return false;
    }

    final email = (authUser?.email != null && authUser!.email!.isNotEmpty)
        ? authUser.email!
        : (driverEmail.value.isNotEmpty ? driverEmail.value : 'driver_$driverId@haujzo.com');

    if (useWebViewCheckout) {
      await payCommissionWithPaystackCheckout(usdAmount, phone: phone, network: network);
      return true;
    }

    _isLaunchingPayment = true;

    try {
      // Ensure Paystack gateway config (livePublicKey) is loaded from app_settings/payment_gateway
      await paystackRepository.fetchPaystackConfig();

      final normalizedGhsAmount = getNormalizedGHSAmount(usdAmount);
      final paystackNetwork = mapNetworkToPaystack(network);

      AvailFullScreenLoader.openCheckoutLoading(
        usdAmount,
        subTitle: 'Initializing secure Paystack Mobile Money charge...',
        onManualVerify: manualVerifyPayment,
        onCancel: () => cancelPaymentLoading(showMessage: true),
      );

      final result = await paystackRepository.chargeMobileMoney(
        email: email,
        amount: normalizedGhsAmount,
        phone: phone,
        network: paystackNetwork,
        metadata: {
          'type': 'commission_settlement',
          'driverId': driverId,
          'userId': driverId,
          'usdAmount': usdAmount,
          'phone': phone,
          'network': network,
        },
      );

      if (kDebugMode) {
        print('🔥 [PAYSTACK MOMO INIT RESPONSE]: $result');
      }

      final apiStatus = result['status'];
      final txData = result['data'] is Map ? Map<String, dynamic>.from(result['data']) : <String, dynamic>{};
      final txStatus = (txData['status'] ?? '').toString();
      final reference = (txData['reference'] ?? '').toString();
      final gatewayMsg = (txData['display_text'] ?? txData['message'] ?? txData['gateway_response'] ?? '').toString();

      if (apiStatus != true || reference.isEmpty) {
        throw txData['message'] ?? 'Paystack Mobile Money initialization failed';
      }

      // Persist pending transaction for verification / resume recovery
      await _savePendingPaymentContext(
        reference: reference,
        usdAmount: usdAmount,
        ghsAmount: normalizedGhsAmount,
        phone: phone,
        network: network,
      );

      // 1. Instant Success
      if (txStatus == 'success') {
        await verifyCommissionPayment(reference);
        return true;
      }

      // 2. OTP / PIN Action Required (Zero-Trace Sheet)
      if (txStatus == 'send_otp' || txStatus == 'send_pin' || txStatus == 'otp' || txStatus == 'pin') {
        await _handlePaystackOtpRequired(
          usdAmount: usdAmount,
          reference: reference,
          status: txStatus,
          message: gatewayMsg,
        );
        return true;
      }

      // 3. Pending USSD / Offline Approval on Driver's Phone
      if (txStatus == 'pending' || txStatus == 'pay_offline' || txStatus == 'ongoing' || txStatus == 'processing') {
        AvailFullScreenLoader.openCheckoutLoading(
          usdAmount,
          subTitle: gatewayMsg.isNotEmpty
              ? gatewayMsg
              : 'Waiting for your approval on your mobile device. Please complete the Mobile Money PIN prompt.',
          onManualVerify: manualVerifyPayment,
          onCancel: () => cancelPaymentLoading(showMessage: true),
        );

        AvailLoaders.securityToast(
          message: gatewayMsg.isNotEmpty
              ? gatewayMsg
              : 'Please complete the authorisation prompt by entering your Mobile Money PIN on your phone.',
        );

        _startVerificationPolling(reference, usdAmount);
        return true;
      }

      throw txData['message'] ?? 'Unexpected payment status: $txStatus';
    } catch (e) {
      if (kDebugMode) {
        print('❌ [PAYSTACK DIRECT MOMO ERROR]: $e');
      }
      AvailFullScreenLoader.stopLoading();
      _isLaunchingPayment = false;

      // Automatic fallback to Paystack Checkout WebView (just like avail_Ecommerce_App)
      AvailLoaders.warningSnackBar(
        title: 'Direct MoMo Prompt Unavailable',
        message: 'Redirecting to secure Paystack Checkout page...',
      );

      await payCommissionWithPaystackCheckout(usdAmount, phone: phone, network: network);
      return false;
    }
  }

  /// Pay Commission Fee via Paystack Hosted Checkout (WebView / Card / MoMo)
  Future<void> payCommissionWithPaystackCheckout(
    double usdAmount, {
    String? phone,
    String? network,
  }) async {
    if (_isLaunchingPayment) return;
    _isLaunchingPayment = true;

    try {
      final authUser = AuthenticationRepository.instance.authUser ?? FirebaseAuth.instance.currentUser;
      final driverId = authUser?.uid;
      if (driverId == null || driverId.isEmpty) {
        throw 'Driver not authenticated';
      }

      final email = (authUser?.email != null && authUser!.email!.isNotEmpty)
          ? authUser.email!
          : (driverEmail.value.isNotEmpty ? driverEmail.value : 'driver_$driverId@haujzo.com');

      final normalizedGhsAmount = getNormalizedGHSAmount(usdAmount);

      AvailFullScreenLoader.openCheckoutLoading(
        usdAmount,
        subTitle: 'Opening secure Paystack Checkout...',
        onCancel: () => cancelPaymentLoading(showMessage: true),
      );

      final response = await paystackRepository.initializeTransaction(
        email: email,
        amount: normalizedGhsAmount,
        callbackUrl: 'https://availprime.com/paystack-redirect',
        metadata: {
          'type': 'commission_settlement',
          'driverId': driverId,
          'userId': driverId,
          'usdAmount': usdAmount,
          if (phone != null) 'phone': phone,
          if (network != null) 'network': network,
        },
      );

      final authorizationUrl = (response['authorization_url'] ?? '').toString();
      final reference = (response['reference'] ?? '').toString();

      if (authorizationUrl.isEmpty || reference.isEmpty) {
        throw 'Failed to get Paystack authorization URL';
      }

      await _savePendingPaymentContext(
        reference: reference,
        usdAmount: usdAmount,
        ghsAmount: normalizedGhsAmount,
        phone: phone ?? driverPhone.value,
        network: network ?? 'Paystack Checkout',
      );

      AvailFullScreenLoader.stopLoading();

      if (GetPlatform.isWeb) {
        final Uri url = Uri.parse(authorizationUrl);
        if (await canLaunchUrl(url)) {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } else {
          throw 'Could not launch Paystack payment page';
        }
      } else {
        Get.to(() => PaystackWebViewScreen(
              url: authorizationUrl,
              reference: reference,
            ));
      }
    } catch (e) {
      AvailFullScreenLoader.stopLoading();
      AvailLoaders.errorSnackBar(
        title: 'Payment Initialization Failed',
        message: e.toString(),
      );
    } finally {
      _isLaunchingPayment = false;
    }
  }

  /// Handle OTP requirement during Paystack Mobile Money charge
  Future<void> _handlePaystackOtpRequired({
    required double usdAmount,
    required String reference,
    required String status,
    required String message,
  }) async {
    AvailFullScreenLoader.stopLoading();

    if (message.isNotEmpty) {
      AvailLoaders.securityToast(message: message);
    }

    final String? otp = await Get.bottomSheet<String>(
      const AvailOtpVerificationSheet(),
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
    );

    if (otp != null && otp.trim().isNotEmpty) {
      AvailFullScreenLoader.openCheckoutLoading(
        usdAmount,
        subTitle: 'Submitting OTP and waiting for Mobile Money authorization...',
        onManualVerify: manualVerifyPayment,
        onCancel: () => cancelPaymentLoading(showMessage: true),
      );

      final otpResult = await paystackRepository.verifyMoMoWithOtp(
        otp: otp.trim(),
        reference: reference,
      );

      final otpApiStatus = otpResult['status'];
      final otpTxData = otpResult['data'] is Map ? Map<String, dynamic>.from(otpResult['data']) : <String, dynamic>{};
      final afterOtpStatus = (otpTxData['status'] ?? '').toString();

      if (otpApiStatus == true) {
        if (afterOtpStatus == 'success') {
          await verifyCommissionPayment(reference);
        } else {
          // After OTP submission on MoMo, USSD PIN prompt is sent to phone -> poll verification
          AvailFullScreenLoader.openCheckoutLoading(
            usdAmount,
            subTitle: 'OTP accepted! Please approve the PIN prompt on your phone to complete payment.',
            onManualVerify: manualVerifyPayment,
            onCancel: () => cancelPaymentLoading(showMessage: true),
          );
          _startVerificationPolling(reference, usdAmount);
        }
      } else {
        throw otpTxData['message'] ?? 'OTP verification failed';
      }
    } else {
      _isLaunchingPayment = false;
      AvailLoaders.customToast(message: 'OTP verification cancelled.');
    }
  }

  Future<void> _savePendingPaymentContext({
    required String reference,
    required double usdAmount,
    required double ghsAmount,
    required String phone,
    required String network,
  }) async {
    pendingReference.value = reference;
    await _storage.write('pendingCommissionReference', reference);
    await _storage.write('pendingCommissionUsdAmount', usdAmount);
    await _storage.write('pendingCommissionGhsAmount', ghsAmount);
    await _storage.write('pendingCommissionPhone', phone);
    await _storage.write('pendingCommissionNetwork', network);
  }

  void _startVerificationPolling(String reference, double usdAmount) {
    _verificationTimer?.cancel();
    int ticks = 0;
    _verificationTimer = Timer.periodic(const Duration(seconds: 3), (timer) async {
      ticks++;
      if (kDebugMode) {
        print('⏱️ [PAYSTACK] Polling commission payment status ($ticks/20) for $reference...');
      }

      _isVerifying = false;
      await verifyCommissionPayment(reference);

      final currentStoredRef = _storage.read<String>('pendingCommissionReference');
      if (currentStoredRef == null || currentStoredRef.isEmpty || ticks >= 20) {
        timer.cancel();
        if (_isLaunchingPayment && ticks >= 20) {
          _isVerifying = false;
          _isLaunchingPayment = false;
          AvailFullScreenLoader.stopLoading();
          AvailLoaders.warningSnackBar(
            title: 'Waiting for Payment Confirmation',
            message: 'Once you complete the PIN prompt on your phone, tap "Verify Pending Payment" to unlock your account.',
          );
        }
      }
    });
  }

  /// Called when driver closes or returns from Paystack WebView
  Future<void> handleWebViewReturn(String reference) async {
    final double usdAmount = (_storage.read('pendingCommissionUsdAmount') as num?)?.toDouble() ?? commissionOwed.value;
    AvailFullScreenLoader.openCheckoutLoading(
      usdAmount,
      subTitle: 'Welcome back! Verifying your commission payment status...',
      onManualVerify: manualVerifyPayment,
      onCancel: () => cancelPaymentLoading(showMessage: true),
    );
    await verifyCommissionPayment(reference);
  }

  /// Manual "I Have Paid / Verify Payment" trigger
  Future<void> manualVerifyPayment() async {
    final storedRef = _storage.read<String>('pendingCommissionReference') ?? pendingReference.value;
    if (storedRef.isEmpty) {
      AvailLoaders.warningSnackBar(
        title: 'No Active Payment',
        message: 'No pending commission payment reference found to verify.',
      );
      return;
    }

    AvailLoaders.customToast(message: 'Checking payment status with Paystack...');
    _isVerifying = false;
    await verifyCommissionPayment(storedRef);
  }

  /// Verify Paystack transaction via Cloud Function and settle driver commission fee on success
  Future<void> verifyCommissionPayment(String reference) async {
    if (reference.trim().isEmpty) return;

    final alreadyProcessed = _storage.read('processed_comm_$reference') == true;
    if (alreadyProcessed) {
      _clearPersistentPaymentData();
      _isVerifying = false;
      _isLaunchingPayment = false;
      return;
    }

    if (_isVerifying) return;
    _isVerifying = true;

    try {
      final authUser = AuthenticationRepository.instance.authUser ?? FirebaseAuth.instance.currentUser;
      final driverId = authUser?.uid;
      if (driverId == null || driverId.isEmpty) {
        _isVerifying = false;
        return;
      }

      final double usdAmount = (_storage.read('pendingCommissionUsdAmount') as num?)?.toDouble() ?? commissionOwed.value;
      final double ghsAmount = (_storage.read('pendingCommissionGhsAmount') as num?)?.toDouble() ?? getNormalizedGHSAmount(usdAmount);
      final String phone = _storage.read<String>('pendingCommissionPhone') ?? driverPhone.value;
      final String network = _storage.read<String>('pendingCommissionNetwork') ?? 'Paystack';

      final data = await paystackRepository.verifyTransaction(
        reference: reference,
        userId: driverId,
        usdAmount: usdAmount,
        phone: phone,
        network: network,
        type: 'commission_settlement',
      );

      if (kDebugMode) {
        print('🔥 [PAYSTACK VERIFY COMMISSION RESPONSE]: $data');
      }

      if (data.isEmpty) {
        _isVerifying = false;
        return;
      }

      if (data['success'] != true) {
        final status = (data['status'] ?? '').toString().toLowerCase();
        final isStillPending = data['isPending'] == true ||
            status == 'pending' ||
            status == 'pay_offline' ||
            status == 'ongoing' ||
            status == 'send_otp' ||
            status == 'processing' ||
            (_verificationTimer?.isActive == true);

        if (isStillPending) {
          _isVerifying = false;
          return;
        }

        // Genuinely failed or abandoned
        _clearPersistentPaymentData();
        _isVerifying = false;
        _isLaunchingPayment = false;
        AvailLoaders.errorSnackBar(
          title: 'Payment Not Completed',
          message: (data['message'] ?? 'Transaction could not be verified as paid.').toString(),
        );
        return;
      }

      // Mark as processed early to prevent duplicate settlement
      await _storage.write('processed_comm_$reference', true);

      final bookingRepo = Get.isRegistered<BookingRepository>()
          ? Get.find<BookingRepository>()
          : Get.put(BookingRepository());

      await bookingRepo.settleDriverCommissionFee(
        driverId,
        usdAmount,
        phone,
        network,
        reference: reference,
        amountGhs: ghsAmount,
      );

      _clearPersistentPaymentData();
      _isVerifying = false;
      _isLaunchingPayment = false;

      AvailLoaders.successSnackBar(
        title: 'Payment Successful! 🎉',
        message: '${AvailFormatter.formatCurrency(usdAmount)} platform fee settled via Paystack ($network). Account unlocked!',
        duration: 4,
      );
    } catch (e) {
      if (kDebugMode) {
        print('❌ [PAYSTACK VERIFY ERROR]: $e');
      }
      _isVerifying = false;
      if (_verificationTimer?.isActive != true) {
        AvailFullScreenLoader.stopLoading();
        _isLaunchingPayment = false;
        AvailLoaders.warningSnackBar(
          title: 'Verification Notice',
          message: 'Could not confirm payment yet: $e',
        );
      }
    }
  }
}
