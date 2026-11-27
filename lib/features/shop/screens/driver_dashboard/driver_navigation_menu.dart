import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../commons/widgets/branding/haujzo_brand_logo.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/sizes.dart';
import '../../../../utils/helpers/helper_functions.dart';
import '../../../personalization/controllers/driver_profile_controller.dart';
import '../../../personalization/controllers/localization_controller.dart';
import '../../../personalization/screens/profile/driver_profile_screen.dart';
import '../../controllers/driver/driver_dashboard_controller.dart';
import '../active_jobs/active_jobs_screen.dart';
import '../earnings/driver_earnings_screen.dart';
import '../fleet/fleet_management_screen.dart';
import '../notifications/driver_notifications_screen.dart';
import 'driver_dashboard.dart';

class DriverNavigationMenuController extends GetxController {
  static DriverNavigationMenuController get instance => Get.find();

  final RxInt selectedIndex = 0.obs;
  final RxBool isSidebarCollapsed =
      (GetStorage().read('driver_sidebar_collapsed') == true).obs;

  void toggleSidebar() {
    isSidebarCollapsed.value = !isSidebarCollapsed.value;
    GetStorage().write('driver_sidebar_collapsed', isSidebarCollapsed.value);
  }

  bool get isCompanyDriver => GetStorage().read('is_company_driver') == true;

  late final List<Widget> _standardScreens = const [
    DriverDashboardScreen(key: PageStorageKey('driver_dashboard_screen')),
    ActiveJobsScreen(key: PageStorageKey('active_jobs_screen')),
    DriverEarningsScreen(key: PageStorageKey('driver_earnings_screen')),
    DriverProfileScreen(key: PageStorageKey('driver_profile_screen')),
  ];

  late final List<Widget> _companyScreens = const [
    DriverDashboardScreen(key: PageStorageKey('driver_dashboard_screen')),
    ActiveJobsScreen(key: PageStorageKey('active_jobs_screen')),
  ];

  List<Widget> get screens => isCompanyDriver ? _companyScreens : _standardScreens;
}

class DriverNavigationMenu extends StatelessWidget {
  const DriverNavigationMenu({super.key});

  @override
  Widget build(BuildContext context) {
    Get.put(DriverNavigationMenuController());

    return const SiteLayout(
      mobile: _DriverNavigationMenuMobile(),
      tablet: _DriverNavigationMenuTablet(),
      desktop: _DriverNavigationMenuWeb(),
    );
  }
}

class _DriverNavigationMenuMobile extends StatelessWidget {
  const _DriverNavigationMenuMobile();

  @override
  Widget build(BuildContext context) {
    final controller = DriverNavigationMenuController.instance;
    final dark = AvailHelperFunctions.isDarkMode(context);

    return Scaffold(
      bottomNavigationBar: Obx(
        () {
          final isCompanyDriver = controller.isCompanyDriver;
          final screensCount = controller.screens.length;
          final currentIndex =
              controller.selectedIndex.value >= screensCount ? 0 : controller.selectedIndex.value;

          return Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF0F172A) : Colors.white,
              border: Border(
                top: BorderSide(
                  color: dark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                  width: 1,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.3 : 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: NavigationBar(
              height: 68,
              elevation: 0,
              selectedIndex: currentIndex,
              onDestinationSelected: (index) => controller.selectedIndex.value = index,
              backgroundColor: Colors.transparent,
              indicatorColor: AvailColors.primary.withValues(alpha: 0.14),
              destinations: isCompanyDriver
                  ? const [
                      NavigationDestination(
                        icon: Icon(Iconsax.map_1),
                        selectedIcon: Icon(Iconsax.map, color: AvailColors.primary),
                        label: 'Live Map',
                      ),
                      NavigationDestination(
                        icon: Icon(Iconsax.task_square),
                        selectedIcon: Icon(Iconsax.task_square, color: AvailColors.primary),
                        label: 'My Tasks',
                      ),
                    ]
                  : const [
                      NavigationDestination(
                        icon: Icon(Iconsax.map_1),
                        selectedIcon: Icon(Iconsax.map, color: AvailColors.primary),
                        label: 'Map',
                      ),
                      NavigationDestination(
                        icon: Icon(Iconsax.task_square),
                        selectedIcon: Icon(Iconsax.task_square, color: AvailColors.primary),
                        label: 'Tasks',
                      ),
                      NavigationDestination(
                        icon: Icon(Iconsax.wallet_2),
                        selectedIcon: Icon(Iconsax.wallet_3, color: AvailColors.primary),
                        label: 'Earnings',
                      ),
                      NavigationDestination(
                        icon: Icon(Iconsax.user),
                        selectedIcon: Icon(Iconsax.user, color: AvailColors.primary),
                        label: 'Profile',
                      ),
                    ],
            ),
          );
        },
      ),
      body: Obx(
        () {
          final screens = controller.screens;
          final currentIndex =
              controller.selectedIndex.value >= screens.length ? 0 : controller.selectedIndex.value;
          return screens[currentIndex];
        },
      ),
    );
  }
}

class _DriverNavigationMenuTablet extends StatelessWidget {
  const _DriverNavigationMenuTablet();

  @override
  Widget build(BuildContext context) {
    final controller = DriverNavigationMenuController.instance;
    final dark = AvailHelperFunctions.isDarkMode(context);

    return Scaffold(
      body: Row(
        children: [
          Obx(() {
            final isCompanyDriver = controller.isCompanyDriver;
            final screensCount = controller.screens.length;
            final currentIndex =
                controller.selectedIndex.value >= screensCount ? 0 : controller.selectedIndex.value;

            return NavigationRail(
              selectedIndex: currentIndex,
              onDestinationSelected: (index) => controller.selectedIndex.value = index,
              backgroundColor: dark ? AvailColors.dark : AvailColors.white,
              indicatorColor: AvailColors.primary.withValues(alpha: 0.15),
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: HaujzoBrandLogo.badge(height: 42, width: 42),
              ),
              destinations: isCompanyDriver
                  ? const [
                      NavigationRailDestination(
                        icon: Icon(Iconsax.map),
                        selectedIcon: Icon(Iconsax.map, color: AvailColors.primary),
                        label: Text('Live Map'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Iconsax.task_square),
                        selectedIcon: Icon(Iconsax.task_square, color: AvailColors.primary),
                        label: Text('My Tasks'),
                      ),
                    ]
                  : const [
                      NavigationRailDestination(
                        icon: Icon(Iconsax.map),
                        selectedIcon: Icon(Iconsax.map, color: AvailColors.primary),
                        label: Text('Map'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Iconsax.task_square),
                        selectedIcon: Icon(Iconsax.task_square, color: AvailColors.primary),
                        label: Text('Tasks'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Iconsax.wallet_2),
                        selectedIcon: Icon(Iconsax.wallet_2, color: AvailColors.primary),
                        label: Text('Earnings'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Iconsax.user),
                        selectedIcon: Icon(Iconsax.user, color: AvailColors.primary),
                        label: Text('Profile'),
                      ),
                    ],
            );
          }),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(
            child: Obx(() {
              final screens = controller.screens;
              final currentIndex =
                  controller.selectedIndex.value >= screens.length ? 0 : controller.selectedIndex.value;
              return screens[currentIndex];
            }),
          ),
        ],
      ),
    );
  }
}

class _DriverNavigationMenuWeb extends StatelessWidget {
  const _DriverNavigationMenuWeb();

  @override
  Widget build(BuildContext context) {
    final controller = DriverNavigationMenuController.instance;

    return Obx(() {
      final screens = controller.screens;
      final currentIndex =
          controller.selectedIndex.value >= screens.length ? 0 : controller.selectedIndex.value;

      return WebTemplate(
        header: const WebHeader(),
        sidebar: const WebSidebar(),
        fullBleedBody: currentIndex == 0,
        body: screens[currentIndex],
      );
    });
  }
}

class WebHeader extends StatelessWidget {
  const WebHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);
    final navController = DriverNavigationMenuController.instance;
    final isCompanyDriver = navController.isCompanyDriver;

    return Container(
      height: 74,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(
        color: dark ? AvailColors.dark : AvailColors.white,
        border: Border(
          bottom: BorderSide(
            color: dark ? AvailColors.darkergrey : AvailColors.grey.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: Row(
        children: [
          // Brand Logo
          InkWell(
            onTap: () {
              navController.selectedIndex.value = 0;
              if (Get.currentRoute != AvailRoutes.driverNavigationMenu &&
                  Get.currentRoute != AvailRoutes.driverDashboard) {
                Get.offAllNamed(AvailRoutes.driverNavigationMenu);
              }
            },
            borderRadius: BorderRadius.circular(10),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: HaujzoBrandLogo(height: 36),
            ),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AvailColors.secondary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AvailColors.secondary.withValues(alpha: 0.15)),
            ),
            child: Text(
              isCompanyDriver ? 'Company Driver Portal' : 'Driver & Fleet Dispatch',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: dark ? Colors.white70 : AvailColors.secondary,
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Collapsible Sidebar Toggle Header Button
          Obx(() {
            final isCollapsed = navController.isSidebarCollapsed.value;
            return Tooltip(
              message: isCollapsed ? 'Expand Sidebar' : 'Collapse Sidebar',
              child: InkWell(
                onTap: () => navController.toggleSidebar(),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: dark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: dark ? Colors.white12 : Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCollapsed ? Iconsax.sidebar_right : Iconsax.sidebar_left,
                        size: 16,
                        color: AvailColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isCollapsed ? 'Expand Sidebar' : 'Collapse Sidebar',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: dark ? Colors.white70 : Colors.grey[800],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

          const Spacer(),

          // Duty Status Pill (Solo / Owner Drivers)
          if (!isCompanyDriver && Get.isRegistered<DriverDashboardController>())
            Obx(() {
              final dashCtrl = Get.find<DriverDashboardController>();
              final online = dashCtrl.isOnline.value;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  onTap: () => dashCtrl.toggleOnlineStatus(),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: (online ? Colors.green : Colors.red).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (online ? Colors.green : Colors.red).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: online ? Colors.green : Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          online ? 'Online' : 'Offline',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: online ? Colors.green.shade700 : Colors.red.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),

          // Currency Selector
          if (!isCompanyDriver && Get.isRegistered<LocalizationController>())
            Obx(() {
              final loc = LocalizationController.instance;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  onTap: () => loc.showCurrencyPicker(context),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AvailColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AvailColors.primary.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${loc.selectedCurrencySymbol.value} ${loc.selectedCurrency.value}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                            color: dark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_drop_down, size: 18, color: dark ? Colors.white : Colors.black87),
                      ],
                    ),
                  ),
                ),
              );
            }),

          // Quick Nav Icons
          Obx(() => _WebHeaderAction(
                icon: Iconsax.task_square,
                label: 'Tasks',
                isSelected: navController.selectedIndex.value == 1,
                onTap: () => navController.selectedIndex.value = 1,
              )),
          if (!isCompanyDriver) ...[
            const SizedBox(width: 10),
            Obx(() => _WebHeaderAction(
                  icon: Iconsax.wallet_2,
                  label: 'Earnings',
                  isSelected: navController.selectedIndex.value == 2,
                  onTap: () => navController.selectedIndex.value = 2,
                )),
            const SizedBox(width: 10),
            Obx(() => _WebHeaderAction(
                  icon: Iconsax.user,
                  label: 'Profile',
                  isSelected: navController.selectedIndex.value == 3,
                  onTap: () => navController.selectedIndex.value = 3,
                )),
          ],
          const SizedBox(width: 8),
          const NotificationBellIcon(),
        ],
      ),
    );
  }
}

class _WebHeaderAction extends StatelessWidget {
  const _WebHeaderAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.isSelected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AvailColors.primary : AvailColors.primary.withValues(alpha: 0.4),
            width: isSelected ? 1.5 : 1,
          ),
          color: isSelected
              ? AvailColors.primary.withValues(alpha: 0.14)
              : (dark ? Colors.white.withValues(alpha: 0.04) : Colors.white),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: isSelected ? AvailColors.primary : null),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isSelected ? AvailColors.primary : null,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WebSidebar extends StatelessWidget {
  const WebSidebar({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);
    final controller = Get.isRegistered<DriverNavigationMenuController>()
        ? DriverNavigationMenuController.instance
        : Get.put(DriverNavigationMenuController());
    final isCompanyDriver = controller.isCompanyDriver;

    return Obx(() {
      final isCollapsed = controller.isSidebarCollapsed.value;
      final sidebarWidth = isCollapsed ? 68.0 : 224.0;

      return AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeInOut,
        width: sidebarWidth,
        margin: const EdgeInsets.only(left: 14, top: 16, bottom: 16),
        decoration: BoxDecoration(
          color: dark ? AvailColors.dark : AvailColors.white,
          borderRadius: BorderRadius.circular(AvailSizes.cardradiusmd),
          border: Border.all(
            color: dark ? AvailColors.darkergrey : AvailColors.borderprimary,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            vertical: 10,
            horizontal: isCollapsed ? 6 : 8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header / Collapse Toggle Row
              Container(
                height: 40,
                alignment: Alignment.center,
                child: isCollapsed
                    ? Tooltip(
                        message: 'Expand Sidebar',
                        child: InkWell(
                          onTap: () => controller.toggleSidebar(),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AvailColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Iconsax.sidebar_right, color: AvailColors.primary, size: 18),
                          ),
                        ),
                      )
                    : Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'DISPATCH',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                                color: Colors.grey.shade500,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Tooltip(
                            message: 'Collapse Sidebar',
                            child: InkWell(
                              onTap: () => controller.toggleSidebar(),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: Colors.grey.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Iconsax.sidebar_left, size: 16, color: Colors.grey),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),

              const SizedBox(height: 4),

              WebSidebarItem(
                icon: Iconsax.map,
                label: isCompanyDriver ? 'Live Map' : 'Dispatch Map',
                index: 0,
                controller: controller,
                isCollapsed: isCollapsed,
              ),
              WebSidebarItem(
                icon: Iconsax.task_square,
                label: isCompanyDriver ? 'My Tasks' : 'Jobs & Tasks',
                index: 1,
                controller: controller,
                isCollapsed: isCollapsed,
              ),
              if (!isCompanyDriver) ...[
                WebSidebarItem(
                  icon: Iconsax.wallet_2,
                  label: 'Earnings & Wallet',
                  index: 2,
                  controller: controller,
                  isCollapsed: isCollapsed,
                ),
                WebSidebarItem(
                  icon: Iconsax.user,
                  label: 'Driver Profile',
                  index: 3,
                  controller: controller,
                  isCollapsed: isCollapsed,
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(height: 1),
              ),
              if (!isCollapsed)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Text(
                    'WORKSPACE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ),
              if (!isCompanyDriver && Get.isRegistered<DriverProfileController>())
                Obx(() {
                  final isBusiness =
                      Get.find<DriverProfileController>().driver.value?.isBusiness ?? false;
                  if (!isBusiness) return const SizedBox.shrink();
                  return _SidebarActionItem(
                    icon: Iconsax.buildings,
                    label: 'Fleet Hub',
                    isCollapsed: isCollapsed,
                    onTap: () {
                      if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                        Navigator.of(context).pop();
                      }
                      Get.to(() => const FleetManagementScreen());
                    },
                  );
                }),
              _SidebarActionItem(
                icon: Iconsax.notification,
                label: 'Notifications',
                isCollapsed: isCollapsed,
                onTap: () {
                  if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                    Navigator.of(context).pop();
                  }
                  Get.to(() => const DriverNotificationsScreen());
                },
              ),
              if (!isCompanyDriver) ...[
                _SidebarActionItem(
                  icon: Iconsax.wallet_3,
                  label: 'Payment Methods',
                  isCollapsed: isCollapsed,
                  onTap: () {
                    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                      Navigator.of(context).pop();
                    }
                    Get.toNamed(AvailRoutes.paymentMethods);
                  },
                ),
                _SidebarActionItem(
                  icon: Iconsax.setting_2,
                  label: 'Settings',
                  isCollapsed: isCollapsed,
                  onTap: () {
                    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                      Navigator.of(context).pop();
                    }
                    Get.toNamed(AvailRoutes.settings);
                  },
                ),
              ],
              _SidebarActionItem(
                icon: Iconsax.support,
                label: 'Help & Support',
                isCollapsed: isCollapsed,
                onTap: () {
                  if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                    Navigator.of(context).pop();
                  }
                  Get.toNamed(AvailRoutes.helpSupport);
                },
              ),
              if (isCompanyDriver)
                _SidebarActionItem(
                  icon: Iconsax.logout,
                  label: 'Log Out',
                  color: Colors.red,
                  isCollapsed: isCollapsed,
                  onTap: () {
                    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
                      Navigator.of(context).pop();
                    }
                    Get.find<AuthenticationRepository>().logout();
                  },
                ),
            ],
          ),
        ),
      );
    });
  }
}

class _SidebarActionItem extends StatelessWidget {
  const _SidebarActionItem({
    required this.icon,
    required this.label,
    required this.isCollapsed,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final bool isCollapsed;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (isCollapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Tooltip(
          message: label,
          preferBelow: false,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 40,
              alignment: Alignment.center,
              child: Icon(icon, size: 20, color: color),
            ),
          ),
        ),
      );
    }

    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      leading: Icon(icon, size: 20, color: color),
      title: Text(label, style: TextStyle(fontSize: 13.5, color: color)),
      onTap: onTap,
    );
  }
}

class WebSidebarItem extends StatelessWidget {
  const WebSidebarItem({
    super.key,
    required this.icon,
    required this.label,
    required this.index,
    required this.controller,
    required this.isCollapsed,
  });

  final IconData icon;
  final String label;
  final int index;
  final DriverNavigationMenuController controller;
  final bool isCollapsed;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isSelected = controller.selectedIndex.value == index;

      if (isCollapsed) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Tooltip(
            message: label,
            preferBelow: false,
            child: InkWell(
              onTap: () => _handleNavigation(context),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 42,
                decoration: BoxDecoration(
                  color: isSelected ? AvailColors.primary.withValues(alpha: 0.15) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  color: isSelected ? AvailColors.primary : null,
                  size: 21,
                ),
              ),
            ),
          ),
        );
      }

      return Container(
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: isSelected ? AvailColors.primary.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          leading: Icon(icon, color: isSelected ? AvailColors.primary : null),
          title: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              color: isSelected ? AvailColors.primary : null,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            ),
          ),
          onTap: () => _handleNavigation(context),
        ),
      );
    });
  }

  void _handleNavigation(BuildContext context) {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }

    final bool isOnSubPage = Get.currentRoute != AvailRoutes.driverNavigationMenu &&
        Get.currentRoute != AvailRoutes.driverDashboard &&
        Get.currentRoute != '/';

    if (isOnSubPage) {
      Get.offAllNamed(AvailRoutes.driverNavigationMenu);
      Future.delayed(const Duration(milliseconds: 50), () {
        if (Get.isRegistered<DriverNavigationMenuController>()) {
          DriverNavigationMenuController.instance.selectedIndex.value = index;
        }
      });
    } else {
      controller.selectedIndex.value = index;
    }
  }
}
