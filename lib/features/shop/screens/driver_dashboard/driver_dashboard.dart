import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/map_styles.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../personalization/controllers/localization_controller.dart';
import '../../controllers/driver/driver_dashboard_controller.dart';
import '../../controllers/active_jobs_controller.dart';
import '../../controllers/fleet/fleet_controller.dart';
import '../../models/booking_model.dart';
import '../active_jobs/active_job_detail_screen.dart';
import '../chat/trip_chat_screen.dart';
import '../fleet/fleet_job_assignment_sheet.dart';
import '../fleet/fleet_management_screen.dart';
import 'driver_navigation_menu.dart';
import '../../../authentication/models/driver_model.dart';
import '../../../personalization/screens/verification/didit_verification_screen.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../data/services/geofence_config_service.dart';
import '../../../../data/services/maps/google_maps_config_service.dart';

class DriverDashboardScreen extends StatefulWidget {
  const DriverDashboardScreen({super.key});

  @override
  State<DriverDashboardScreen> createState() => _DriverDashboardScreenState();
}

class _DriverDashboardScreenState extends State<DriverDashboardScreen> {
  late final DraggableScrollableController _sheetController;

  bool get isCompanyDriver => GetStorage().read('is_company_driver') == true;

  @override
  void initState() {
    super.initState();
    _sheetController = DraggableScrollableController();
  }

  @override
  void dispose() {
    _sheetController.dispose();
    super.dispose();
  }

  Widget _buildDashboardMapView(DriverDashboardController controller) {
    return StableDashboardMap(
      controller: controller,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<DriverDashboardController>()
        ? Get.find<DriverDashboardController>()
        : Get.put(DriverDashboardController(), permanent: true);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWideDashboard = constraints.maxWidth >= 780;
        final double availableHeight = (constraints.maxHeight.isFinite && constraints.maxHeight > 200)
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height;
        final double availableWidth = (constraints.maxWidth.isFinite && constraints.maxWidth > 200)
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width;

        return SizedBox(
          width: availableWidth,
          height: availableHeight,
          child: Obx(() {
            final isNav = controller.isNavigating.value;
            final isPanelCollapsed = controller.isDispatchPanelCollapsed.value;
            final double basePanelWidth = constraints.maxWidth >= 1080 ? 410 : 360;
            final double sidePanelWidth = isPanelCollapsed ? 0 : basePanelWidth;
            final useSplitPanel = isWideDashboard && !isNav;

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Google Map View with Live Traffic & Custom HD Badges
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: useSplitPanel ? sidePanelWidth : 0,
                  right: 0,
                  child: _buildDashboardMapView(controller),
                ),

                // 1b. Wide-screen Docked Dispatch Side Panel (Tablet Landscape / Desktop)
                if (useSplitPanel && !isPanelCollapsed)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: 0,
                    width: sidePanelWidth,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        border: Border(
                          right: BorderSide(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF1E293B)
                                : Colors.grey.shade200,
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 16,
                            offset: const Offset(4, 0),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                            child: Row(
                              children: [
                                Expanded(child: _buildTopHeaderCard(context, controller)),
                                const SizedBox(width: 8),
                                Tooltip(
                                  message: 'Hide Dispatch Panel to view more map',
                                  child: InkWell(
                                    onTap: () => controller.toggleDispatchPanel(),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.all(7),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(Iconsax.arrow_left_2, size: 16, color: Colors.grey),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: _buildDispatchSheetList(
                              context,
                              controller,
                              scrollController: null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 1c. Floating "Show Dispatch Panel" Tab when wide panel is collapsed
                if (useSplitPanel && isPanelCollapsed)
                  Positioned(
                    top: 16,
                    left: 16,
                    child: Tooltip(
                      message: 'Show Dispatch Panel',
                      child: InkWell(
                        onTap: () => controller.toggleDispatchPanel(),
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: AvailColors.primary.withValues(alpha: 0.4)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Iconsax.arrow_right_3, size: 16, color: AvailColors.primary),
                              SizedBox(width: 6),
                              Text(
                                'Show Dispatch Panel',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AvailColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

            // 2. Dynamic Sleek Top Header Bar (Mobile / Narrow / Portrait)
            if (!useSplitPanel && !isNav)
              Positioned(
                top: MediaQuery.of(context).padding.top + 10,
                left: 15,
                right: 15,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: _buildTopHeaderCard(context, controller),
                  ),
                ),
              ),

          // 3. IN-APP 3D VOICE NAVIGATION TOP MANEUVER BANNER WITH TRAFFIC & ROUTE OPTIONS
          Obx(() {
            if (!controller.isNavigating.value) return const SizedBox.shrink();

            return Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 15,
              right: 15,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF141414),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AvailColors.primary.withValues(alpha: 0.4), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        // Maneuver Icon Ring Badge
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                            border: Border.all(color: AvailColors.primary, width: 2),
                          ),
                          child: Obx(() => Icon(
                                controller.nextManeuverIcon.value,
                                color: AvailColors.primary,
                                size: 26,
                              )),
                        ),
                        const SizedBox(width: 14),

                        // Instructions & Distance
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Obx(() => Text(
                                    controller.nextManeuverDistance.value,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  )),
                              const SizedBox(height: 2),
                              Obx(() => Text(
                                    controller.currentInstruction.value,
                                    style: TextStyle(
                                      color: Colors.grey[300],
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )),
                            ],
                          ),
                        ),

                        // Voice Mute Button
                        Obx(
                          () => IconButton(
                            onPressed: () => controller.toggleMute(),
                            icon: Icon(
                              controller.isMuted.value ? Iconsax.volume_cross : Iconsax.volume_high,
                              color: controller.isMuted.value ? Colors.redAccent : Colors.greenAccent,
                              size: 22,
                            ),
                          ),
                        ),

                        // Exit 3D Navigation Button
                        IconButton(
                          onPressed: () => controller.exitInAppNavigation(),
                          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                        ),
                      ],
                    ),

                    // Upcoming Next Maneuver Preview Sub-Banner
                    Obx(() {
                      if (controller.nextUpcomingInstruction.value.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Iconsax.direct_up, color: Colors.amberAccent, size: 14),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  controller.nextUpcomingInstruction.value,
                                  style: const TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    if (controller.realRouteResults.isNotEmpty) ...[
                      const Divider(color: Colors.white24, height: 16),

                      // Traffic Flow Status & Google Real Route Suggestions Selector
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Live Traffic Condition Tag
                          Obx(
                            () => Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: controller.selectedRouteOption.value < controller.realRouteResults.length
                                        ? controller.realRouteResults[controller.selectedRouteOption.value].trafficColor
                                        : Colors.greenAccent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  controller.trafficCondition.value,
                                  style: TextStyle(
                                    color: controller.selectedRouteOption.value < controller.realRouteResults.length
                                        ? controller.realRouteResults[controller.selectedRouteOption.value].trafficColor
                                        : Colors.greenAccent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Real Google Alternative Route Suggestion Selector Chips in 3D Nav
                          Obx(() {
                            return Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                reverse: true,
                                child: Row(
                                  children: List.generate(controller.realRouteResults.length, (i) {
                                    final route = controller.realRouteResults[i];
                                    final isSelected = (i == controller.selectedRouteOption.value);

                                    return Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: GestureDetector(
                                        onTap: () => controller.selectRouteOption(i),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: isSelected ? AvailColors.primary : Colors.white.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: isSelected ? AvailColors.primary : Colors.white.withValues(alpha: 0.2),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  color: route.trafficColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                '${route.routeSummary} (${route.durationInTrafficText})',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: isSelected ? Colors.black : Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ],
                  ],
                  ),
                ),
              ),
              ),
            );
          }),

          // 4. Floating Recenter 3D Cockpit Button (During 3D Nav Mode)
          Obx(() {
            if (!controller.isNavigating.value || controller.isCameraLockedToDriver.value) {
              return const SizedBox.shrink();
            }

            return Positioned(
              bottom: 220,
              right: 15,
              child: GestureDetector(
                onTap: () => controller.recenterCameraOnDriver(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Iconsax.gps, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Text(
                        'Recenter 3D Cockpit',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),



          // 5. Floating Map Control Buttons (Refresh, Traffic Toggle, Fit Route, Recenter)
          Positioned(
            right: 15,
            bottom: isNav ? 110 : (useSplitPanel ? 24 : 250),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Manual Refresh / Sync Jobs & Tasks Button
                Obx(
                  () {
                    final isDarkFab = Theme.of(context).brightness == Brightness.dark;
                    return FloatingActionButton(
                      heroTag: 'refresh_jobs_tasks',
                      mini: true,
                      backgroundColor: isDarkFab ? const Color(0xFF1E293B) : Colors.white,
                      onPressed: () => controller.refreshJobsAndTasks(),
                      child: controller.isRefreshing.value
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: AvailColors.primary),
                            )
                          : Icon(Iconsax.refresh, color: isDarkFab ? Colors.white : Colors.black87, size: 20),
                    );
                  },
                ),
                const SizedBox(height: 8),

                // Live Traffic Conditions Overlay Toggle Button
                Obx(
                  () {
                    final isDarkFab = Theme.of(context).brightness == Brightness.dark;
                    return FloatingActionButton(
                      heroTag: 'traffic_toggle',
                      mini: true,
                      backgroundColor: controller.isTrafficEnabled.value
                          ? Colors.green
                          : (isDarkFab ? const Color(0xFF1E293B) : Colors.white),
                      onPressed: () => controller.toggleTraffic(),
                      child: Icon(
                        Iconsax.layer,
                        color: controller.isTrafficEnabled.value
                            ? Colors.white
                            : (isDarkFab ? Colors.white : Colors.black87),
                        size: 20,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),

                // Re-Frame Selected Route Button (When job is selected)
                Obx(() {
                  if (controller.selectedBooking.value == null || controller.isNavigating.value) {
                    return const SizedBox.shrink();
                  }
                  final isDarkFab = Theme.of(context).brightness == Brightness.dark;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: FloatingActionButton(
                      heroTag: 'reframe_route',
                      mini: true,
                      backgroundColor: isDarkFab ? const Color(0xFF1E293B) : Colors.white,
                      onPressed: () => controller.reframeSelectedRoute(),
                      child: const Icon(Iconsax.scan, color: Colors.blue),
                    ),
                  );
                }),

                // Location Center Button
                FloatingActionButton(
                  heroTag: 'recenter_driver',
                  mini: true,
                  backgroundColor: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF1E293B)
                      : Colors.white,
                  onPressed: () => controller.recenterCameraOnDriver(),
                  child: const Icon(Iconsax.radar5, color: AvailColors.primary),
                ),
              ],
            ),
          ),

          // 6. IN-APP 3D NAVIGATION BOTTOM ACTION BAR (When Navigating)
          Obx(() {
            if (!controller.isNavigating.value || controller.selectedBooking.value == null) {
              return const SizedBox.shrink();
            }

            final booking = controller.selectedBooking.value!;
            final hasActiveTask = controller.activeTasks.isNotEmpty;
            final isCurrentActiveTask = hasActiveTask && controller.activeTasks.any((t) => t.id == booking.id);
            final isBusiness = controller.currentDriver.value?.isBusiness ?? false;

            final pickup = booking.pickupLocation != null && booking.pickupLocation!.latitude != 0
                ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
                : (controller.currentPosition.value ?? const LatLng(5.6037, -0.1870));

            return Positioned(
              bottom: 20,
              left: 15,
              right: 15,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 18,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            booking.truckType.toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: AvailColors.primary, fontSize: 11),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${booking.weight} kg • ${booking.distance} km',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: Colors.grey[300], fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AvailFormatter.formatCurrency(booking.price),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.greenAccent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => controller.openExternalTurnByTurnNavigation(pickup),
                            icon: const Icon(Iconsax.map, size: 16, color: Colors.lightBlueAccent),
                            label: const Text('Open Waze/Google', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              side: const BorderSide(color: Colors.white30),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: isCurrentActiveTask
                              ? ElevatedButton(
                                  onPressed: () => controller.advanceActiveTaskStatus(booking),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF10B981),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    elevation: 0,
                                  ),
                                  child: const Text('Update Status', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black)),
                                )
                              : ElevatedButton(
                                  onPressed: (hasActiveTask && !isBusiness)
                                      ? () {
                                          HapticFeedback.vibrate();
                                          Get.snackbar('Active Job In Progress',
                                              'You cannot accept new jobs while currently handling an active shipment.',
                                              snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.orange.shade900, colorText: Colors.white);
                                        }
                                      : () {
                                          if (isBusiness) {
                                            FleetJobAssignmentSheet.show(context, booking);
                                          } else {
                                            controller.acceptBooking(booking);
                                          }
                                        },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: (hasActiveTask && !isBusiness) ? Colors.grey[800] : AvailColors.primary,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    elevation: 0,
                                  ),
                                  child: Text(
                                    (hasActiveTask && !isBusiness)
                                        ? 'Locked (Active Trip)'
                                        : (isBusiness ? 'Assign to Fleet 🚚' : 'Accept Job'),
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: (hasActiveTask && !isBusiness) ? Colors.grey[400] : Colors.black),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                  ),
                ),
                ),
              ),
            );
          }),

          // 7. Draggable Bottom Sheet for Active Task OR Available Freight Bookings (Mobile / Portrait)
          if (!useSplitPanel && !isNav)
            DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: (controller.activeTasks.isNotEmpty &&
                      !(!isCompanyDriver && (controller.currentDriver.value?.isBusiness ?? false)))
                  ? 0.38
                  : 0.32,
              minChildSize: 0.08,
              maxChildSize: 0.88,
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 18,
                        offset: const Offset(0, -6),
                      )
                    ],
                  ),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () {
                          final hasActiveTask = controller.activeTasks.isNotEmpty;
                          final isBusiness =
                              !isCompanyDriver && (controller.currentDriver.value?.isBusiness ?? false);
                          if (_sheetController.isAttached) {
                            if (_sheetController.size > 0.15) {
                              _sheetController.animateTo(0.08,
                                  duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                            } else {
                              _sheetController.animateTo(
                                (hasActiveTask && !isBusiness) ? 0.38 : 0.32,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              );
                            }
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 20),
                          color: Colors.transparent,
                          child: Container(
                            width: 42,
                            height: 5,
                            decoration: BoxDecoration(
                                color: Colors.grey[400], borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: _buildDispatchSheetList(
                          context,
                          controller,
                          scrollController: scrollController,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        );
      }),
        );
      },
    );
  }

  Widget _buildTopHeaderCard(BuildContext context, DriverDashboardController controller) {
    return Obx(() {
      final isBiz = controller.isBusinessAccount;
      // Only drivers (solo or company drivers) show the single-trip status bar at the top of Home.
      // Fleet Managers monitor multiple trucks & manage/override trip status inside Active Jobs -> Trip Details.
      final activeTask = (!isBiz && controller.activeTasks.isNotEmpty)
          ? controller.activeTasks.first
          : null;
      if (activeTask != null) {
        final normStatus = controller.getNormalizedTaskStatus(activeTask);
        if (normStatus == 'delivered') {
          return const SizedBox.shrink();
        }
        final isEnRoutePickup = normStatus == 'en_route_pickup';
        final isAtPickup = normStatus == 'arrived_pickup';
        final isInTransit = normStatus == 'in_transit';

        final isPickupAllowed = controller.isWithinPickupProximity(activeTask);
        final isDropoffAllowed = controller.isWithinDropoffProximity(activeTask);
        final geofenceCfg = GeofenceConfigService.instance;
        final pickupLimitLabel = geofenceCfg.formatRadiusLabel(geofenceCfg.pickupRadiusMeters.value);
        final dropoffLimitLabel = geofenceCfg.formatRadiusLabel(geofenceCfg.dropoffRadiusMeters.value);

        bool isActionAllowed = false;
        if (isEnRoutePickup) isActionAllowed = isPickupAllowed;
        if (isAtPickup) isActionAllowed = isPickupAllowed;
        if (isInTransit) isActionAllowed = isDropoffAllowed;

        Color headerColor = const Color(0xFF10B981);
        IconData headerIcon = Iconsax.truck;
        String titleText = 'En Route to Pickup';
        String subtitleText =
            activeTask.pickupAddress.isNotEmpty ? activeTask.pickupAddress : 'Navigating to Pickup';
        String actionBtnText =
            isPickupAllowed ? 'Arrived at Pickup' : 'Too Far (<$pickupLimitLabel)';

        if (isAtPickup) {
          headerColor = const Color(0xFFF5AB02);
          headerIcon = Iconsax.box;
          titleText = 'At Pickup Location';
          subtitleText = 'Load Cargo: ${activeTask.cargoType} (${activeTask.weight} kg)';
          actionBtnText =
              isPickupAllowed ? 'Start Delivery Trip' : 'Too Far (<$pickupLimitLabel)';
        } else if (isInTransit) {
          headerColor = const Color(0xFF0088FF);
          headerIcon = Iconsax.truck_fast;
          titleText = 'In Transit to Destination';
          subtitleText = activeTask.dropoffAddress.isNotEmpty
              ? activeTask.dropoffAddress
              : 'Navigating to Destination';
          actionBtnText =
              isDropoffAllowed ? 'Complete Delivery' : 'Too Far (<$dropoffLimitLabel)';
        }

        final contactPhone =
            isEnRoutePickup || isAtPickup ? activeTask.senderPhone : activeTask.receiverPhone;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: headerColor.withValues(alpha: 0.5), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: headerColor.withValues(alpha: 0.18),
                blurRadius: 16,
                spreadRadius: 1,
                offset: const Offset(0, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: headerColor.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(color: headerColor, width: 1.5),
                ),
                child: Icon(headerIcon, color: headerColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titleText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        fontFamily: 'Poppins',
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitleText,
                      style: TextStyle(
                        color: Colors.grey.shade400,
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        fontFamily: 'Poppins',
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // 1-Tap Trip Chat Button with Live Unread Badge
              Stack(
                clipBehavior: Clip.none,
                children: [
                  InkWell(
                    onTap: () => Get.to(() => TripChatScreen(booking: activeTask)),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AvailColors.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: AvailColors.primary.withValues(alpha: 0.6)),
                      ),
                      child: const Icon(Iconsax.messages_2,
                          color: AvailColors.primary, size: 16),
                    ),
                  ),
                  Positioned(
                    right: -5,
                    top: -5,
                    child: UnreadChatBadge(booking: activeTask, compact: true),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              if (contactPhone.isNotEmpty) ...[
                InkWell(
                  onTap: () => controller.makePhoneCall(contactPhone),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(Iconsax.call, color: Color(0xFF34D399), size: 16),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              ElevatedButton(
                onPressed: isActionAllowed
                    ? () => controller.advanceActiveTaskStatus(activeTask)
                    : () => controller.showProximityWarning(activeTask),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isActionAllowed ? headerColor : const Color(0xFF334155),
                  foregroundColor: isActionAllowed ? Colors.black : Colors.grey.shade400,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                child: Text(
                  actionBtnText,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    fontFamily: 'Poppins',
                    color: isActionAllowed ? Colors.black : Colors.grey.shade400,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      final isDark = Theme.of(context).brightness == Brightness.dark;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCompanyDriver)
            _buildCompanyDriverHeaderCard(context)
          else if (isBiz)
            _buildBusinessDispatchHeaderCard(context, controller, isDark)
          else
            Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.95) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: controller.isOnline.value
                            ? const Color(0xFF16A34A).withValues(alpha: 0.12)
                            : Colors.grey.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: controller.isOnline.value
                              ? const Color(0xFF16A34A).withValues(alpha: 0.3)
                              : Colors.grey.withValues(alpha: 0.25),
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        controller.isOnline.value ? Iconsax.truck_fast : Iconsax.truck,
                        color: controller.isOnline.value
                            ? const Color(0xFF16A34A)
                            : Colors.grey.shade600,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: controller.isOnline.value
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFF94A3B8),
                                  shape: BoxShape.circle,
                                  boxShadow: controller.isOnline.value
                                      ? [
                                          BoxShadow(
                                            color: const Color(0xFF16A34A).withValues(alpha: 0.4),
                                            blurRadius: 6,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  controller.isOnline.value ? 'Online' : 'Offline',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Builder(
                            builder: (_) {
                              final driver = controller.currentDriver.value;
                              String subtitle;
                              final isBiz = driver?.isBusiness ?? false;
                              final liveCount = controller.liveFleetTrucks.length;
                              if (controller.isOnline.value) {
                                subtitle = isBiz
                                    ? 'Dispatch online • $liveCount live truck${liveCount == 1 ? '' : 's'}'
                                    : 'Receiving nearby freight dispatches';
                              } else if (driver != null && !driver.isVerified) {
                                subtitle = 'Verification required';
                              } else if (driver != null && driver.isUnderAdminReview) {
                                subtitle = 'Awaiting Admin review';
                              } else if (driver != null && driver.isAdminRejected) {
                                subtitle = 'Application declined';
                              } else if (driver != null && driver.isLicenseExpired) {
                                subtitle = 'License expired';
                              } else {
                                subtitle = isBiz
                                    ? 'Dispatch offline • $liveCount live truck${liveCount == 1 ? '' : 's'}'
                                    : 'Toggle switch to receive trips';
                              }
                              return Text(
                                subtitle,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 11,
                                  fontWeight: FontWeight.w400,
                                  color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Transform.scale(
                      scale: 0.85,
                      child: Switch(
                        value: controller.isOnline.value,
                        onChanged: (_) => controller.toggleOnlineStatus(),
                        activeThumbColor: const Color(0xFF16A34A),
                        activeTrackColor: const Color(0xFF16A34A).withValues(alpha: 0.25),
                        inactiveThumbColor: const Color(0xFF94A3B8),
                        inactiveTrackColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Obx(() {
                      final loc = LocalizationController.instance;
                      return InkWell(
                        onTap: () => loc.showCurrencyPicker(context),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AvailColors.primary.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                loc.selectedCurrencySymbol.value,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11.5,
                                  fontFamily: 'Poppins',
                                  fontFamilyFallback: const ['Roboto', 'sans-serif'],
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(width: 2.5),
                              Text(
                                loc.selectedCurrency.value,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 10,
                                  fontFamily: 'Poppins',
                                  fontFamilyFallback: const ['Roboto', 'sans-serif'],
                                  color: isDark ? Colors.white70 : const Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(width: 4),
                    const NotificationBellIcon(),
                  ],
                ),
              ),
          Obx(() {
            final isBiz = controller.currentDriver.value?.isBusiness ?? false;
            if (!isBiz) return const SizedBox.shrink();
            final fleetCtrl = FleetController.instance;

            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => Get.to(() => const FleetManagementScreen()),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Iconsax.buildings, color: AvailColors.primary, size: 16),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Fleet Hub: ${fleetCtrl.trucks.length} Trucks (${controller.liveFleetTrucks.length} Live • ${fleetCtrl.availableTrucks.length} Avail)',
                            style: const TextStyle(
                                color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (controller.liveFleetTrucks.isNotEmpty) ...[
                          InkWell(
                            onTap: () => controller.fitCameraToFleetTrucks(),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.5),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Iconsax.gps, color: Color(0xFF10B981), size: 11),
                                  SizedBox(width: 3),
                                  Text(
                                    'Map',
                                    style: TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AvailColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Manage',
                            style: TextStyle(
                                color: Colors.black, fontSize: 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      );
    });
  }

  Widget _buildDispatchSheetList(
    BuildContext context,
    DriverDashboardController controller, {
    ScrollController? scrollController,
  }) {
    final hasActiveTask = controller.activeTasks.isNotEmpty;
    final activeTask = hasActiveTask ? controller.activeTasks.first : null;
    final isBusiness = !isCompanyDriver && (controller.currentDriver.value?.isBusiness ?? false);

    return ListView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      children: [
        Obx(() {
          final isJobSelected = controller.selectedBooking.value != null && !hasActiveTask;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                (hasActiveTask && !isBusiness)
                    ? 'Active Task In Progress'
                    : (isJobSelected
                        ? 'Selected Job Route'
                        : (isCompanyDriver ? 'Assigned Trips' : 'Available Freight Jobs')),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (isJobSelected)
                InkWell(
                  onTap: () => controller.clearSelection(),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.close, size: 14, color: Colors.grey),
                        SizedBox(width: 4),
                        Text('Clear Route',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                      ],
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (hasActiveTask && !isBusiness)
                        ? Colors.green.withValues(alpha: 0.15)
                        : AvailColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    (hasActiveTask && !isBusiness)
                        ? '${controller.activeTasks.length} Active'
                        : (isCompanyDriver
                            ? 'Standby'
                            : '${controller.availableBookings.length} Nearby'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: (hasActiveTask && !isBusiness) ? Colors.green : AvailColors.primary,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          );
        }),
        const SizedBox(height: 12),
        if (hasActiveTask && activeTask != null && !isBusiness) ...[
          ...controller.activeTasks.map(
            (task) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildActiveTaskMapCard(context, task, controller),
            ),
          ),
        ] else if (isCompanyDriver)
          _buildEmptyState(context, controller)
        else ...[
          if (isBusiness && hasActiveTask)
            _buildFleetActiveDispatchesBanner(context, controller),
          Obx(() {
            final driver = controller.currentDriver.value;
            if (driver != null && !driver.canWork) {
              return _buildVerificationRequiredState(context, driver);
            }
            if (!isBusiness && !controller.isOnline.value) {
              return _buildOfflineState(context);
            }
            if (controller.availableBookings.isEmpty) {
              return _buildEmptyState(context, controller);
            }
            final sortedBookings = List<BookingModel>.from(controller.availableBookings);
            if (controller.selectedBooking.value != null) {
              final selId = controller.selectedBooking.value!.id;
              sortedBookings.sort((a, b) {
                if (a.id == selId) return -1;
                if (b.id == selId) return 1;
                return 0;
              });
            }
            return Column(
              children: sortedBookings
                  .map((booking) => _buildBookingCard(context, booking, controller, _sheetController))
                  .toList(),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildActiveTaskMapCard(
    BuildContext context,
    BookingModel booking,
    DriverDashboardController controller,
  ) {
    final activeJobsController = Get.isRegistered<ActiveJobsController>() ? Get.find<ActiveJobsController>() : Get.put(ActiveJobsController());
    final normStatus = activeJobsController.getNormalizedStatus(booking.status);
    final isTransit = normStatus == 'intransit' || normStatus == 'delivered';

    final distMeters = isTransit
        ? activeJobsController.getDistanceToDropoffMeters(booking)
        : activeJobsController.getDistanceToPickupMeters(booking);

    final geofenceCfg = GeofenceConfigService.instance;
    final activeLimitMeters = isTransit
        ? geofenceCfg.dropoffRadiusMeters.value
        : geofenceCfg.pickupRadiusMeters.value;
    final activeLimitLabel = geofenceCfg.formatRadiusLabel(activeLimitMeters);

    final hasLocation = distMeters != double.infinity;
    final isInRange = hasLocation && distMeters <= activeLimitMeters;
    final distStr = hasLocation
        ? (distMeters >= 1000 ? '${(distMeters / 1000).toStringAsFixed(2)} km' : '${distMeters.toInt()} meters')
        : '';
    final targetLabel = isTransit ? 'Destination' : 'Pickup Point';

    final isDarkCard = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDarkCard ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AvailColors.primary, width: 2),
        boxShadow: [
          BoxShadow(
            color: AvailColors.primary.withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Specs & Status Tag Row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AvailColors.primary,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  booking.truckType.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black, fontSize: 10),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${booking.weight} kg • ${booking.distance} km',
                  style: TextStyle(fontSize: 11, color: isDarkCard ? Colors.grey.shade300 : Colors.grey[800], fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                AvailFormatter.formatCurrency(booking.price),
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Colors.green),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Geofence Proximity Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isInRange
                  ? (isDarkCard ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50)
                  : (isDarkCard ? Colors.orange.withValues(alpha: 0.14) : Colors.orange.shade50),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isInRange
                    ? (isDarkCard ? Colors.green.withValues(alpha: 0.4) : Colors.green.shade300)
                    : (isDarkCard ? Colors.orange.withValues(alpha: 0.4) : Colors.orange.shade300),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isInRange ? Iconsax.location_tick : Iconsax.location_slash,
                  size: 14,
                  color: isInRange
                      ? (isDarkCard ? Colors.green.shade300 : Colors.green.shade800)
                      : (isDarkCard ? Colors.orange.shade300 : Colors.orange.shade900),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isInRange
                        ? 'In $targetLabel Range ($distStr away)'
                        : (hasLocation
                            ? 'Too far from $targetLabel ($distStr away - Must be within $activeLimitLabel)'
                            : '🔒 Location Disabled / Signal Missing'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isInRange
                          ? (isDarkCard ? Colors.green.shade200 : Colors.green.shade900)
                          : (isDarkCard ? Colors.orange.shade200 : Colors.orange.shade900),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Live Google Traffic & Alternative Route Chips
          Obx(() {
            if (controller.realRouteResults.isEmpty) return const SizedBox.shrink();

            return Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDarkCard ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isDarkCard ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: controller.selectedRouteOption.value < controller.realRouteResults.length
                                  ? controller.realRouteResults[controller.selectedRouteOption.value].trafficColor
                                  : Colors.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            controller.trafficCondition.value,
                            style: TextStyle(
                              color: controller.selectedRouteOption.value < controller.realRouteResults.length
                                  ? controller.realRouteResults[controller.selectedRouteOption.value].trafficColor
                                  : Colors.green,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Route Alternatives (${controller.realRouteResults.length})',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isDarkCard ? Colors.grey.shade400 : Colors.grey.shade600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(controller.realRouteResults.length, (i) {
                        final route = controller.realRouteResults[i];
                        final isSelected = (i == controller.selectedRouteOption.value);
                        final subText = isSelected ? (i == 0 ? 'Fastest' : 'Active') : '+${(route.trafficDelaySeconds / 60).round()}m';

                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            selected: isSelected,
                            onSelected: (_) => controller.selectRouteOption(i),
                            avatar: CircleAvatar(
                              radius: 4,
                              backgroundColor: isSelected ? Colors.white : route.trafficColor,
                            ),
                            label: Text(
                              '${route.durationInTrafficText} • $subText',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSelected
                                    ? (isDarkCard ? Colors.black : Colors.white)
                                    : (isDarkCard ? Colors.grey.shade200 : Colors.black87),
                              ),
                            ),
                            selectedColor: isDarkCard ? AvailColors.primary : const Color(0xFF0F172A),
                            backgroundColor: isDarkCard ? const Color(0xFF1E293B) : Colors.white,
                            side: BorderSide(
                              color: isSelected ? route.trafficColor : (isDarkCard ? const Color(0xFF334155) : Colors.grey.shade300),
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 12),

          // Origin & Destination Modern Route Node Row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDarkCard ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isDarkCard ? const Color(0xFF334155) : Colors.grey.shade200),
            ),
            child: Row(
              children: [
                // Pickup Squircle
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF047857)],
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Center(
                    child: Text('A', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    booking.pickupAddress.isNotEmpty ? booking.pickupAddress : 'Pickup Location',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDarkCard ? Colors.white : Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Iconsax.arrow_right_3, size: 14, color: Color(0xFF10B981)),
                ),
                // Dropoff Squircle
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Center(
                    child: Text('B', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    booking.dropoffAddress.isNotEmpty ? booking.dropoffAddress : 'Dropoff Location',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDarkCard ? Colors.white : Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 24),

          // Proximity Guarded Action Buttons Row
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (isInRange && normStatus != 'delivered')
                      ? () => controller.advanceActiveTaskStatus(booking)
                      : (normStatus == 'delivered' ? null : () => controller.showProximityWarning(booking)),
                  icon: Icon(
                    isInRange ? Iconsax.location_tick : Iconsax.location_slash,
                    size: 16,
                    color: isInRange ? Colors.black : Colors.grey.shade400,
                  ),
                  label: Text(
                    isInRange
                        ? (normStatus == 'intransit'
                            ? 'Complete Delivery'
                            : (normStatus == 'onthewaytopickup'
                                ? 'Start Trip'
                                : (normStatus == 'delivered' ? 'Delivered' : 'Arrived at Pickup')))
                        : 'Too Far (<500m)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: isInRange ? Colors.black : Colors.grey.shade400,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isInRange ? AvailColors.primary : Colors.grey.shade800,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => Get.to(() => TripChatScreen(booking: booking)),
                    icon: const Icon(Iconsax.messages_2,
                        size: 14, color: AvailColors.primary),
                    label: Text('Chat',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: isDarkCard ? Colors.white : Colors.black)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 12),
                      side: BorderSide(color: isDarkCard ? const Color(0xFF334155) : Colors.grey.shade300),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  Positioned(
                    right: -4,
                    top: -4,
                    child: UnreadChatBadge(booking: booking, compact: true),
                  ),
                ],
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () => Get.to(() => ActiveJobDetailScreen(booking: booking)),
                icon: Icon(Iconsax.direct_right, size: 14, color: isDarkCard ? Colors.white : Colors.black),
                label: Text('Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDarkCard ? Colors.white : Colors.black)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  side: BorderSide(color: isDarkCard ? const Color(0xFF334155) : Colors.grey.shade300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () => controller.startInAppNavigation(booking),
                icon: const Icon(Iconsax.routing, size: 14, color: Colors.blue),
                label: const Text('3D Nav', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  side: BorderSide(color: isDarkCard ? const Color(0xFF334155) : Colors.grey.shade300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationRequiredState(BuildContext context, DriverModel driver) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color cardColor;
    Color accentColor;
    IconData icon;
    String title;
    String message;
    String buttonText;

    if (!driver.isVerified) {
      accentColor = isDark ? Colors.blue.shade300 : Colors.blue.shade700;
      cardColor = isDark ? Colors.blue.withValues(alpha: 0.12) : Colors.blue.shade50;
      icon = Iconsax.shield_security;
      title = 'Identity Verification Required';
      message = 'Please complete your Didit identity and commercial license verification to start receiving live freight jobs.';
      buttonText = 'Complete Verification';
    } else if (driver.isUnderAdminReview) {
      accentColor = isDark ? Colors.orange.shade300 : Colors.orange.shade800;
      cardColor = isDark ? Colors.orange.withValues(alpha: 0.12) : Colors.orange.shade50;
      icon = Iconsax.clock;
      title = 'Under Admin Compliance Review';
      message = 'Your identity is verified! Our Fleet Operations team is reviewing your vehicle details and commercial license credentials. You will be activated once review is finalized (typically within 12–24 hours).';
      buttonText = 'View Review Status';
    } else if (driver.isAdminRejected) {
      accentColor = isDark ? Colors.red.shade300 : Colors.red.shade800;
      cardColor = isDark ? Colors.red.withValues(alpha: 0.12) : Colors.red.shade50;
      icon = Iconsax.close_circle;
      title = 'Application Action Required';
      message = driver.adminRejectionReason.isNotEmpty
          ? 'Application not approved: ${driver.adminRejectionReason}'
          : 'Your driver credentials were not approved by operations. Please review your details or contact fleet support.';
      buttonText = 'Review Details';
    } else if (driver.isLicenseExpired) {
      accentColor = isDark ? Colors.red.shade300 : Colors.red.shade800;
      cardColor = isDark ? Colors.red.withValues(alpha: 0.12) : Colors.red.shade50;
      icon = Iconsax.warning_2;
      title = 'Commercial Driving License Expired';
      message = 'Your driving license has expired (${driver.licenseExpiry}). Please update your license credentials to reactivate your freight access.';
      buttonText = 'Update License';
    } else {
      accentColor = isDark ? Colors.grey.shade300 : Colors.grey.shade800;
      cardColor = isDark ? const Color(0xFF1E293B) : Colors.grey.shade100;
      icon = Iconsax.info_circle;
      title = 'Account Not Ready';
      message = 'Your account is being prepared for freight assignments.';
      buttonText = 'View Status';
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: accentColor, size: 30),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: accentColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.grey.shade800, height: 1.4),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Get.to(() => const DiditVerificationScreen()),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
              child: Text(
                buttonText,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfflineState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const Icon(Iconsax.radar, size: 48, color: Colors.grey),
          const SizedBox(height: 12),
          Text(
            'Turn Online to view live freight requests',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, DriverDashboardController controller) {
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;

    if (isCompanyDriver) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Iconsax.truck_time, size: 36, color: Colors.blue),
            ),
            const SizedBox(height: 14),
            Text(
              'No Assigned Trips',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Your company fleet manager has not assigned a delivery trip to your truck yet. Your route, freight details, and customer destination will appear here as soon as dispatched.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return Obx(() {
      final errorMsg = controller.availableBookingsError.value;
      final isLoading = controller.isLoadingAvailableBookings.value;

      if (errorMsg.isNotEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Iconsax.warning_2, size: 32, color: Colors.red),
              ),
              const SizedBox(height: 12),
              Text(
                'Could Not Load Freight Jobs',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                errorMsg,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[700]),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => controller.fetchAvailableBookings(),
                icon: const Icon(Iconsax.refresh, size: 16),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AvailColors.primary,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        );
      }

      if (isLoading) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              const CircularProgressIndicator(color: AvailColors.primary, strokeWidth: 2.5),
              const SizedBox(height: 15),
              Text(
                'Searching for nearby freight orders...',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
              ),
            ],
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AvailColors.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Iconsax.box_search, size: 34, color: AvailColors.primary),
            ),
            const SizedBox(height: 14),
            Text(
              'No Available Freight Jobs',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'All current freight orders have been claimed or none are open right now. New orders will appear here automatically.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => controller.refreshJobsAndTasks(),
              icon: const Icon(Iconsax.refresh, size: 16),
              label: const Text('Refresh Jobs'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildBookingCard(
    BuildContext context,
    BookingModel booking,
    DriverDashboardController controller,
    DraggableScrollableController sheetController,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = controller.selectedBooking.value?.id == booking.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected ? AvailColors.primary : (isDark ? const Color(0xFF334155) : Colors.grey.shade200),
          width: isSelected ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isSelected
                ? AvailColors.primary.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: isSelected ? 10 : 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => controller.selectBookingAndDrawRoadRoute(booking, sheetController),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Line: Truck Badge + Weight/Dist Specs + Fare Tag
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AvailColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      booking.truckType.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: AvailColors.primary, fontSize: 10),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${booking.weight} kg • ${booking.distance} km',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey[700], fontWeight: FontWeight.w500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AvailFormatter.formatCurrency(booking.price),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.green),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // Origin & Destination Route Timeline Box
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    // Pickup Node (A)
                    Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF10B981), Color(0xFF047857)],
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: const Center(
                            child: Text('A', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            booking.pickupAddress.isNotEmpty ? booking.pickupAddress : 'Pickup Location',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 8, top: 3, bottom: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 2,
                            height: 14,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  const Color(0xFF10B981),
                                  isDark ? const Color(0xFF475569) : Colors.grey.shade400,
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Text('${booking.distance.toStringAsFixed(1)} km route', style: TextStyle(fontSize: 9, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                    // Dropoff Node (B)
                    Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: const Center(
                            child: Text('B', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            booking.dropoffAddress.isNotEmpty ? booking.dropoffAddress : 'Dropoff Location',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Selected Route Calculation Strip
              if (isSelected) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Iconsax.routing, size: 14, color: Colors.blue),
                          const SizedBox(width: 4),
                          Obx(() => Text(
                                controller.routeDistance.value.isNotEmpty ? controller.routeDistance.value : '${booking.distance} km',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.blue),
                              )),
                          const SizedBox(width: 10),
                          const Icon(Iconsax.clock, size: 14, color: Colors.orange),
                          const SizedBox(width: 4),
                          Obx(() => Text(
                                controller.routeDuration.value.isNotEmpty ? controller.routeDuration.value : 'Est. 20 mins',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.orange),
                              )),
                        ],
                      ),
                      Obx(() => controller.isFetchingRoute.value
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AvailColors.primary),
                            )
                          : const Text(
                              'Live Optimal Route',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green),
                            )),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 10),

              // Bottom Line: Cargo tag + Route / Start 3D Nav / Accept Buttons
              Row(
                children: [
                  if (booking.containerSize.isNotEmpty && booking.containerSize != 'None')
                    Text('Container: ${booking.containerSize}', style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500)),
                  const Spacer(),
                  SizedBox(
                    height: 32,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        if (isSelected) {
                          controller.startInAppNavigation(booking);
                        } else {
                          controller.selectBookingAndDrawRoadRoute(booking, sheetController);
                        }
                      },
                      icon: Icon(isSelected ? Iconsax.direct_right : Iconsax.routing_2, size: 14, color: isDark ? Colors.white : Colors.black),
                      label: Text(
                        isSelected ? 'Start 3D Nav' : 'Route',
                        style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black, fontSize: 11),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        side: BorderSide(
                          color: isSelected ? AvailColors.primary : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Builder(builder: (context) {
                    final isBusiness = controller.currentDriver.value?.isBusiness ?? false;
                    final isLocked = controller.activeTasks.isNotEmpty && !isBusiness;

                    return SizedBox(
                      height: 32,
                      child: ElevatedButton(
                        onPressed: isLocked
                            ? () {
                                HapticFeedback.vibrate();
                                Get.snackbar(
                                  'Active Job In Progress',
                                  'You cannot accept new jobs while currently handling an active shipment. Complete your current task first.',
                                  snackPosition: SnackPosition.BOTTOM,
                                  backgroundColor: Colors.orange.shade900,
                                  colorText: Colors.white,
                                );
                              }
                            : () {
                                if (isBusiness) {
                                  FleetJobAssignmentSheet.show(context, booking);
                                } else {
                                  controller.acceptBooking(booking);
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isLocked ? Colors.grey[800] : AvailColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                        child: Text(
                          isLocked
                              ? 'Locked'
                              : (isBusiness ? 'Assign' : 'Accept'),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isLocked ? Colors.grey[400] : Colors.black,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFleetActiveDispatchesBanner(BuildContext context, DriverDashboardController controller) {
    final activeCount = controller.activeTasks.length;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AvailColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Fleet Active Dispatches ($activeCount)',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () {
                  if (Get.isRegistered<DriverNavigationMenuController>()) {
                    Get.find<DriverNavigationMenuController>().selectedIndex.value = 1;
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    children: [
                      Text('View All', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                      SizedBox(width: 2),
                      Icon(Icons.arrow_forward_ios, color: Colors.white, size: 10),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...controller.activeTasks.take(2).map((t) {
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.circle, color: Color(0xFF10B981), size: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${t.vehiclePlate ?? "Truck"} • ${t.driverName ?? "Driver"}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                        Text(
                          '${t.pickupAddress} ➔ ${t.dropoffAddress}',
                          style: TextStyle(color: Colors.grey.shade400, fontSize: 10),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      t.status.toUpperCase(),
                      style: const TextStyle(color: Color(0xFF10B981), fontSize: 9, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Clean, distraction-free Fleet Dispatch Console Header for Company Accounts (no Online/Offline toggle).
  Widget _buildBusinessDispatchHeaderCard(
    BuildContext context,
    DriverDashboardController controller,
    bool isDark,
  ) {
    final driver = controller.currentDriver.value;
    final companyName = (driver?.companyName.trim().isNotEmpty ?? false)
        ? driver!.companyName.trim()
        : (driver?.fullName.trim().isNotEmpty == true ? driver!.fullName.trim() : 'Fleet Dispatch');
    final canWork = driver?.canWork ?? false;
    final liveCount = controller.liveFleetTrucks.length;
    final activeTripsCount = controller.activeTasks.length;

    String subtitle;
    if (!canWork) {
      if (driver != null && !driver.isVerified) {
        subtitle = 'KYB Verification required';
      } else if (driver != null && driver.isUnderAdminReview) {
        subtitle = 'Awaiting Admin review';
      } else if (driver != null && driver.isAdminRejected) {
        subtitle = 'Application declined';
      } else {
        subtitle = 'Action required to dispatch';
      }
    } else {
      final liveStr = '$liveCount live truck${liveCount == 1 ? '' : 's'}';
      final tripStr = '$activeTripsCount on trip';
      subtitle = '$liveStr • $tripStr';
    }

    final statusColor = canWork
        ? (liveCount > 0 ? const Color(0xFF16A34A) : AvailColors.primary)
        : Colors.orange;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.95) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AvailColors.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(
                color: AvailColors.primary.withValues(alpha: 0.4),
                width: 1.4,
              ),
            ),
            child: const Icon(Iconsax.buildings, color: AvailColors.primary, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        companyName,
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            canWork ? 'DISPATCH' : 'REVIEW',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Obx(() {
            final loc = LocalizationController.instance;
            return InkWell(
              onTap: () => loc.showCurrencyPicker(context),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  color: AvailColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AvailColors.primary.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      loc.selectedCurrencySymbol.value,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11.5,
                        fontFamily: 'Poppins',
                        fontFamilyFallback: const ['Roboto', 'sans-serif'],
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(width: 2.5),
                    Text(
                      loc.selectedCurrency.value,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                        fontFamily: 'Poppins',
                        fontFamilyFallback: const ['Roboto', 'sans-serif'],
                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(width: 4),
          const NotificationBellIcon(),
        ],
      ),
    );
  }

  Widget _buildCompanyDriverHeaderCard(BuildContext context) {
    final controller = DriverDashboardController.instance;
    final driverName = (GetStorage().read('company_driver_name') ?? 'Fleet Driver').toString();
    final companyName = (GetStorage().read('company_name') ?? 'Fleet Company').toString();
    final truckPlate = (GetStorage().read('company_driver_truck_plate') ?? '').toString();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Obx(() {
      final isOnTrip = controller.activeTasks.isNotEmpty;
      final isOnDuty = controller.isOnline.value || isOnTrip;
      final Color statusColor = isOnTrip
          ? const Color(0xFF0088FF)
          : (isOnDuty ? const Color(0xFF16A34A) : const Color(0xFF94A3B8));
      final String statusLabel = isOnTrip ? 'On Trip' : (isOnDuty ? 'On Duty' : 'Off Duty');

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.95) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              child: Icon(
                isOnDuty ? Iconsax.truck_fast : Iconsax.truck,
                color: statusColor,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          driverName,
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              statusLabel,
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Text(
                    truckPlate.isNotEmpty ? '$companyName • $truckPlate' : companyName,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                      color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Tooltip(
              message: isOnTrip
                  ? 'Locked while on an active trip'
                  : (isOnDuty ? 'Tap to go Off Duty' : 'Tap to go On Duty'),
              child: Transform.scale(
                scale: 0.82,
                child: Switch(
                  value: isOnDuty,
                  onChanged: (_) => controller.toggleOnlineStatus(),
                  activeThumbColor: statusColor,
                  activeTrackColor: statusColor.withValues(alpha: 0.25),
                  inactiveThumbColor: const Color(0xFF94A3B8),
                  inactiveTrackColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
            const NotificationBellIcon(),
            IconButton(
              icon: const Icon(Iconsax.logout, color: Colors.red, size: 19),
              tooltip: 'End Shift / Log Out',
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              padding: EdgeInsets.zero,
              onPressed: () => _showDriverLogoutDialog(context),
            ),
          ],
        ),
      );
    });
  }

  void _showDriverLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('End Shift / Log Out'),
        content: const Text(
          'Are you sure you want to end your shift and log out? You will need your phone number and PIN to log back in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              AuthenticationRepository.instance.logout();
            },
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
  }
}

class StableDashboardMap extends StatefulWidget {
  final DriverDashboardController controller;

  const StableDashboardMap({
    super.key,
    required this.controller,
  });

  @override
  State<StableDashboardMap> createState() => _StableDashboardMapState();
}

class _StableDashboardMapState extends State<StableDashboardMap> {
  late final CameraPosition _initialCameraPosition;
  GoogleMapController? _localMapController;

  @override
  void initState() {
    super.initState();
    final initialTarget = widget.controller.currentPosition.value ?? const LatLng(5.6037, -0.1870);
    _initialCameraPosition = CameraPosition(target: initialTarget, zoom: 14);
  }

  @override
  void dispose() {
    widget.controller.onMapDisposed(_localMapController);
    _localMapController = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Obx(() {
      Set<Marker> currentMarkers;
      try {
        currentMarkers = widget.controller.markers.toSet();
      } catch (_) {
        currentMarkers = <Marker>{};
      }

      Set<Polyline> currentPolylines;
      try {
        currentPolylines = widget.controller.polylines.toSet();
      } catch (_) {
        currentPolylines = <Polyline>{};
      }

      final trafficOn = widget.controller.isTrafficEnabled.value;

      return GoogleMapsGate(
        builder: (_) => GoogleMap(
          initialCameraPosition: _initialCameraPosition,
          style: isDark ? AvailMapStyles.darkMapStyle : null,
          markers: currentMarkers,
          polylines: currentPolylines,
          trafficEnabled: trafficOn,
          onMapCreated: (controller) {
            _localMapController = controller;
            widget.controller.onMapCreated(controller);
          },
          onCameraMove: (CameraPosition pos) {
            widget.controller.currentZoomLevel.value = pos.zoom;
          },
          onCameraMoveStarted: () {
            widget.controller.onUserMovedCamera();
          },
          onTap: (_) => widget.controller.clearSelection(),
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          zoomGesturesEnabled: true,
          scrollGesturesEnabled: true,
          tiltGesturesEnabled: true,
          rotateGesturesEnabled: true,
          compassEnabled: true,
          webGestureHandling: WebGestureHandling.greedy,
          gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
            Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
          },
        ),
      );
    });
  }
}
