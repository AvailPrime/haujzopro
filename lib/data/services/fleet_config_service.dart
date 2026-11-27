import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

class FleetConfigService extends GetxService {
  static FleetConfigService get instance => Get.find();

  final RxList<String> activeTruckTypes = <String>[
    'Flatbed / Platform Truck',
    'Heavy Duty / 30-Ton',
  ].obs;

  final RxMap<String, List<String>> activeCargoPerTruck = <String, List<String>>{}.obs;

  @override
  void onInit() {
    super.onInit();
    _listenToFleetConfig();
  }

  void _listenToFleetConfig() {
    try {
      FirebaseFirestore.instance
          .collection('app_settings')
          .doc('pricing_config')
          .snapshots()
          .listen((doc) {
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          if (data['truckRates'] is Map) {
            final List<String> actives = [];
            final Map<String, List<String>> cargoMap = {};

            (data['truckRates'] as Map).forEach((k, v) {
              final truckName = k.toString();
              if (v is Map) {
                final bool isActive = v['isActive'] == null ? true : v['isActive'] == true;
                if (isActive) {
                  actives.add(truckName);
                  if (v['cargoRates'] is Map) {
                    final List<String> activeCargo = [];
                    (v['cargoRates'] as Map).forEach((ck, cv) {
                      if (cv is Map && (cv['isActive'] == null || cv['isActive'] == true)) {
                        activeCargo.add(ck.toString());
                      }
                    });
                    cargoMap[truckName] = activeCargo;
                  }
                }
              }
            });

            if (actives.isNotEmpty) {
              activeTruckTypes.assignAll(actives);
              activeCargoPerTruck.assignAll(cargoMap);
            }
          }
        }
      }, onError: (e) {
        debugPrint("FleetConfigService: pricing_config listener error: $e");
      });
    } catch (e) {
      debugPrint("FleetConfigService: Could not listen to pricing_config. $e");
    }
  }

  /// Maps short driver/fleet vehicle code (e.g. 'flatbed', 'truck', 'van') to whether it is active in admin
  bool isVehicleCategoryActive(String category) {
    final cat = category.toLowerCase();
    for (var activeTruck in activeTruckTypes) {
      final aLower = activeTruck.toLowerCase();
      if (cat == 'flatbed' && aLower.contains('flatbed')) return true;
      if (cat == 'container' && (aLower.contains('container') || aLower.contains('flatbed') || aLower.contains('heavy'))) return true;
      if (cat == 'truck' && (aLower.contains('platform') || aLower.contains('flatbed') || aLower.contains('heavy') || aLower.contains('truck'))) return true;
      if (cat == 'heavy_rigid' && aLower.contains('heavy')) return true;
      if (cat == 'tipper' && aLower.contains('tipper')) return true;
      if (cat == 'van' && (aLower.contains('mini') || aLower.contains('pickup') || aLower.contains('van'))) return true;
      if (cat == 'motor' && (aLower.contains('mini') || aLower.contains('pickup') || aLower.contains('motor'))) return true;
      if (cat == 'car' && (aLower.contains('mini') || aLower.contains('pickup') || aLower.contains('car'))) return true;
      if (cat == 'refrigerated' && aLower.contains('refrigerated')) return true;
    }
    return false;
  }
}
