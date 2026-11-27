import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';


class NetworkManager extends GetxController {
  static NetworkManager get instance => Get.find();

  final Connectivity _connectivity = Connectivity();
  late StreamSubscription<List<ConnectivityResult>> _connectivitySubscription;
  final RxList<ConnectivityResult> _connectionStatus = <ConnectivityResult>[].obs;

  @override
  void onInit() {
    super.onInit();
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen(_updateConnectionStatus);
  }

  @override
  void onReady() {
    super.onReady();
    isConnected().then((connected) {
      if (!connected) {
        _updateConnectionStatus([ConnectivityResult.none]);
      }
    });
  }

  Future<void> _updateConnectionStatus(List<ConnectivityResult> results) async {
    final oldStatusWasNone = _connectionStatus.contains(ConnectivityResult.none);
    _connectionStatus.assignAll(results);
    final newStatusIsNone = _connectionStatus.contains(ConnectivityResult.none);

    if (newStatusIsNone && !oldStatusWasNone) {
      Get.snackbar(
        'Offline Mode Active',
        '⚡ Low cellular signal. Offline 3D map navigation is active.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: const Color(0xFF0F172A).withValues(alpha: 0.92),
        colorText: Colors.amberAccent,
        icon: const Icon(Icons.wifi_off_rounded, color: Colors.amberAccent),
        duration: const Duration(seconds: 4),
        margin: const EdgeInsets.all(12),
        borderRadius: 12,
      );
    } else if (!newStatusIsNone && oldStatusWasNone) {
      Get.snackbar(
        'Network Restored',
        'Signal restored. Live traffic & map data updated.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green.shade800,
        colorText: Colors.white,
        icon: const Icon(Icons.wifi_rounded, color: Colors.white),
        duration: const Duration(seconds: 3),
        margin: const EdgeInsets.all(12),
        borderRadius: 12,
      );
    }
  }

  Future<bool> isConnected() async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty || results.contains(ConnectivityResult.none)) {
        return false;
      }
      return true;
    } on PlatformException catch (_) {
      return false;
    }
  }

  @override
  void onClose() {
    _connectivitySubscription.cancel();
    super.onClose();
  }
}
