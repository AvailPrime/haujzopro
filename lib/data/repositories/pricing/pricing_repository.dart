import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:get/get.dart';
import '../../../features/shop/models/pricing_config_model.dart';

class PricingRepository extends GetxController {
  static PricingRepository get instance => Get.isRegistered<PricingRepository>()
      ? Get.find<PricingRepository>()
      : Get.put(PricingRepository(), permanent: true);

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Stream Pricing Configuration from Firestore (`app_settings/pricing_config`)
  Stream<PricingConfigModel> getPricingConfigStream() {
    return _db.collection('app_settings').doc('pricing_config').snapshots().map((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        return PricingConfigModel.fromJson(snapshot.data()!);
      }
      return PricingConfigModel.defaultDefaults();
    });
  }

  /// Get Pricing Configuration once with local cache / default fallback
  Future<PricingConfigModel> getPricingConfig() async {
    try {
      final snapshot = await _db.collection('app_settings').doc('pricing_config').get();
      if (snapshot.exists && snapshot.data() != null) {
        return PricingConfigModel.fromJson(snapshot.data()!);
      }
      return PricingConfigModel.defaultDefaults();
    } catch (_) {
      return PricingConfigModel.defaultDefaults();
    }
  }
}
