import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import '../../../routes/routes.dart';
import '../../shop/controllers/driver/driver_dashboard_controller.dart';
import '../../shop/screens/fleet/fleet_management_screen.dart';
import '../../../utils/constants/colors.dart';

/// Shared reactive Duty/Availability card used in Profile and Settings.
///
/// Adapts automatically to all three account roles:
/// - **Company Driver**: Interactive On Duty / Off Duty toggle (locked while `on_trip`).
/// - **Independent Driver**: Interactive Online / Offline toggle.
/// - **Corporate Fleet Carrier (Company Account)**: No manual toggle — displays an
///   always-on Live Fleet Operations summary with quick links to Fleet Hub & Alert Settings.
class DriverAvailabilityCard extends StatelessWidget {
  const DriverAvailabilityCard({super.key});

  @override
  Widget build(BuildContext context) {
    final dashCtrl = Get.isRegistered<DriverDashboardController>()
        ? Get.find<DriverDashboardController>()
        : Get.put(DriverDashboardController());
    final dark = Theme.of(context).brightness == Brightness.dark;
    final storage = GetStorage();

    return Obx(() {
      final isCompanyDriver = storage.read('is_company_driver') == true;
      final isBusiness = dashCtrl.isBusinessAccount;
      final isOnline = dashCtrl.isOnline.value;
      final isOnTrip = isCompanyDriver && dashCtrl.activeTasks.isNotEmpty;
      final liveTruckCount = dashCtrl.onlineFleetTruckCount;
      final activeTripsCount = dashCtrl.activeTasks.length;
      final assignedPlate =
          (storage.read('company_driver_truck_plate') ?? '').toString().trim();

      // Corporate Fleet Carrier: Always-on Dispatch Console (no Online/Offline switch)
      if (isBusiness) {
        final canWork = dashCtrl.currentDriver.value?.canWork ?? false;
        final accent = canWork ? const Color(0xFF10B981) : Colors.orange;
        return Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF111827) : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: accent.withValues(alpha: dark ? 0.35 : 0.25),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.22 : 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Iconsax.buildings, color: accent, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Fleet Dispatch Console',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                  color: dark ? Colors.white : const Color(0xFF0F172A),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                canWork ? 'ALWAYS ON' : 'REVIEW',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          canWork
                              ? '$liveTruckCount live truck${liveTruckCount == 1 ? '' : 's'} on map • $activeTripsCount active trip${activeTripsCount == 1 ? '' : 's'}. Drivers control their own On Duty status.'
                              : 'Complete KYB & admin approval to dispatch loads to your fleet.',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.35,
                            color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Get.to(() => const FleetManagementScreen()),
                      icon: const Icon(Iconsax.truck_fast, size: 15, color: AvailColors.primary),
                      label: const Text(
                        'Manage Fleet',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: dark ? Colors.white : const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        side: BorderSide(color: AvailColors.primary.withValues(alpha: 0.45)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Get.toNamed(AvailRoutes.dispatchAlertsSettings),
                      icon: const Icon(Iconsax.notification_bing, size: 15, color: Colors.orange),
                      label: const Text(
                        'Alert Chimes',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: dark ? Colors.white : const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        side: BorderSide(color: Colors.orange.withValues(alpha: 0.45)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }

      // Solo Driver & Company Driver: Interactive Online / Duty Status Toggle
      final Color accentColor;
      final IconData statusIcon;
      final String title;
      final String statusBadge;
      final String subtitle;

      if (isCompanyDriver) {
        if (isOnTrip) {
          accentColor = const Color(0xFF0088FF);
          statusIcon = Iconsax.lock_1;
          title = 'Duty & Live Tracking';
          statusBadge = 'ON TRIP';
          subtitle =
              'Live GPS is locked while your assigned trip is active${assignedPlate.isNotEmpty ? " • $assignedPlate" : ""}.';
        } else if (isOnline) {
          accentColor = const Color(0xFF10B981);
          statusIcon = Iconsax.radar_2;
          title = 'Duty & Live Tracking';
          statusBadge = 'ON DUTY';
          subtitle =
              'Your truck${assignedPlate.isNotEmpty ? " ($assignedPlate)" : ""} is live on the fleet & shipper maps.';
        } else {
          accentColor = Colors.grey;
          statusIcon = Iconsax.moon;
          title = 'Duty & Live Tracking';
          statusBadge = 'OFF DUTY';
          subtitle =
              'GPS tracking is paused. Go On Duty when starting your shift.';
        }
      } else {
        accentColor = isOnline ? const Color(0xFF10B981) : Colors.grey;
        statusIcon = isOnline ? Iconsax.radar_2 : Iconsax.moon;
        title = 'Driver Availability';
        statusBadge = isOnline ? 'ONLINE' : 'OFFLINE';
        subtitle = isOnline
            ? 'Live GPS active • Visible to shippers and receiving load offers.'
            : 'You are offline. Go online to appear on the map and accept loads.';
      }

      final bool switchValue = isOnTrip ? true : isOnline;

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF111827) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: (switchValue ? accentColor : Colors.grey)
                .withValues(alpha: dark ? 0.35 : 0.25),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.22 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(statusIcon, color: accentColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            color: dark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: accentColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              statusBadge,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: isOnTrip
                  ? 'Locked during active trip'
                  : (switchValue
                      ? (isCompanyDriver ? 'Go Off Duty' : 'Go Offline')
                      : (isCompanyDriver ? 'Go On Duty' : 'Go Online')),
              child: Switch.adaptive(
                value: switchValue,
                activeTrackColor: isOnTrip
                    ? const Color(0xFF0088FF).withValues(alpha: 0.5)
                    : AvailColors.primary.withValues(alpha: 0.45),
                activeThumbColor:
                    isOnTrip ? const Color(0xFF0088FF) : const Color(0xFF10B981),
                onChanged: (_) => dashCtrl.toggleOnlineStatus(),
              ),
            ),
          ],
        ),
      );
    });
  }
}
