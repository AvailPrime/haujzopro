import 'package:get/get.dart';
import '../commons/widgets/network/no_network_screen.dart';
import '../features/authentication/screens/login/login.dart';
import '../features/authentication/screens/signup/signup.dart';
import '../features/authentication/screens/splash/splash_screen.dart';
import '../features/personalization/screens/profile/driver_profile_screen.dart';
import '../features/personalization/screens/settings/account_deletion_screen.dart';
import '../features/personalization/screens/settings/data_offline_settings_screen.dart';
import '../features/personalization/screens/settings/dispatch_alerts_settings_screen.dart';
import '../features/personalization/screens/settings/driver_settings_screen.dart';
import '../features/personalization/screens/settings/navigation_telematics_settings_screen.dart';
import '../features/personalization/screens/payment_methods/payment_methods.dart';
import '../features/personalization/screens/payment_methods/add_new_payment.dart';
import '../features/personalization/screens/verification/didit_verification_screen.dart';
import '../features/personalization/screens/legal/terms_of_service_screen.dart';
import '../features/personalization/screens/legal/privacy_policy_screen.dart';
import '../features/personalization/screens/legal/about_us_screen.dart';
import '../features/personalization/screens/legal/help_support_screen.dart';
import '../features/shop/screens/active_jobs/active_jobs_screen.dart';
import '../features/shop/screens/driver_dashboard/driver_navigation_menu.dart';
import '../features/shop/screens/earnings/driver_earnings_screen.dart';
import 'routes.dart';

class AppRoutes {
  static List<GetPage> get pages => [
        GetPage(name: AvailRoutes.splash, page: () => const SplashScreen()),
        GetPage(name: AvailRoutes.driverDashboard, page: () => const DriverNavigationMenu()),
        GetPage(name: AvailRoutes.driverNavigationMenu, page: () => const DriverNavigationMenu()),
        GetPage(name: AvailRoutes.signIn, page: () => const LoginScreen()),
        GetPage(name: AvailRoutes.signup, page: () => const SignupScreen()),
        GetPage(name: AvailRoutes.activeJobs, page: () => const ActiveJobsScreen()),
        GetPage(name: AvailRoutes.earnings, page: () => const DriverEarningsScreen()),
        GetPage(name: AvailRoutes.profile, page: () => const DriverProfileScreen()),
        GetPage(name: AvailRoutes.settings, page: () => const DriverSettingsScreen()),
        GetPage(name: AvailRoutes.navigationSettings, page: () => const NavigationTelematicsSettingsScreen()),
        GetPage(name: AvailRoutes.dispatchAlertsSettings, page: () => const DispatchAlertsSettingsScreen()),
        GetPage(name: AvailRoutes.dataOfflineSettings, page: () => const DataOfflineSettingsScreen()),
        GetPage(name: AvailRoutes.accountDeletion, page: () => const AccountDeletionScreen()),
        GetPage(name: AvailRoutes.paymentMethods, page: () => const DriverPaymentMethodsScreen()),
        GetPage(name: AvailRoutes.addNewPayment, page: () => const AddNewPaymentScreen()),
        GetPage(name: AvailRoutes.verification, page: () => const DiditVerificationScreen()),
        GetPage(name: AvailRoutes.noNetwork, page: () => const NoNetworkScreen()),
        GetPage(name: AvailRoutes.termsOfService, page: () => const TermsOfServiceScreen()),
        GetPage(name: AvailRoutes.privacyPolicy, page: () => const PrivacyPolicyScreen()),
        GetPage(name: AvailRoutes.aboutUs, page: () => const AboutUsScreen()),
        GetPage(name: AvailRoutes.helpSupport, page: () => const HelpSupportScreen()),
      ];
}
