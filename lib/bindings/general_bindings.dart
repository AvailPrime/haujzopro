import 'package:get/get.dart';
import '../commons/widgets/network/network_manager.dart';
import '../data/repositories/authentication/authentication_repository.dart';
import '../data/repositories/bookings/booking_repository.dart';
import '../data/repositories/support/support_config_repository.dart';
import '../data/services/driver_preferences_service.dart';
import '../data/services/geofence_config_service.dart';
import '../data/services/notification_service.dart';
import '../data/services/web_update_service.dart';
import '../features/personalization/controllers/driver_profile_controller.dart';
import '../features/personalization/controllers/localization_controller.dart';
import '../features/shop/controllers/active_jobs_controller.dart';
import '../features/shop/controllers/driver/driver_dashboard_controller.dart';
import '../features/shop/controllers/driver_earnings_controller.dart';
import '../features/shop/controllers/driver_notifications_controller.dart';
import '../features/shop/controllers/fleet/fleet_controller.dart';

class GeneralBindings extends Bindings {
  @override
  void dependencies() {
    // Core Utilities, Preferences & Repositories
    Get.put(DriverPreferencesService(), permanent: true);
    Get.put(NotificationService(), permanent: true);
    Get.put(WebUpdateService(), permanent: true);
    Get.put(GeofenceConfigService(), permanent: true);
    Get.put(LocalizationController(), permanent: true);
    Get.put(NetworkManager(), permanent: true);
    Get.put(AuthenticationRepository(), permanent: true);
    Get.put(BookingRepository(), permanent: true);
    Get.put(SupportConfigRepository(), permanent: true);

    // Global Feature Controllers (Lazy-loaded with fenix for optimal performance)
    Get.lazyPut<DriverProfileController>(() => DriverProfileController(), fenix: true);
    Get.lazyPut<DriverDashboardController>(() => DriverDashboardController(), fenix: true);
    Get.lazyPut<ActiveJobsController>(() => ActiveJobsController(), fenix: true);
    Get.lazyPut<DriverEarningsController>(() => DriverEarningsController(), fenix: true);
    Get.lazyPut<DriverNotificationsController>(() => DriverNotificationsController(), fenix: true);
    Get.lazyPut<FleetController>(() => FleetController(), fenix: true);
  }
}
