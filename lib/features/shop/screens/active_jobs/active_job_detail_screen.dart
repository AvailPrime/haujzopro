import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/branding/haujzo_brand_logo.dart';
import '../../../../commons/widgets/loader/loaders.dart';
import '../../../../data/repositories/bookings/booking_repository.dart';
import '../../../../data/repositories/support/support_config_repository.dart';
import '../../../../data/services/geofence_config_service.dart';
import '../../../../data/services/maps/google_maps_config_service.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/map_styles.dart';
import '../../../../utils/constants/sizes.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../../utils/helpers/helper_functions.dart';
import '../../controllers/active_jobs_controller.dart';
import '../../controllers/driver_earnings_controller.dart';
import '../../models/booking_model.dart';
import '../../utils/receipt_generator.dart';
import '../chat/trip_chat_screen.dart';
import '../fleet/fleet_job_assignment_sheet.dart';

class ActiveJobDetailScreen extends StatefulWidget {
  final BookingModel booking;

  const ActiveJobDetailScreen({super.key, required this.booking});

  @override
  State<ActiveJobDetailScreen> createState() => _ActiveJobDetailScreenState();
}

class _ActiveJobDetailScreenState extends State<ActiveJobDetailScreen> {
  bool _isUpdatingCashStatus = false;

  BookingModel get currentBooking {
    if (!Get.isRegistered<ActiveJobsController>()) return widget.booking;
    final controller = Get.find<ActiveJobsController>();

    // Synthetic cancelled history entries (cx_*) must never match an active trip by bookingId.
    if (widget.booking.isCancelledRecord) {
      for (final b in controller.cancelledBookings) {
        if (b.id == widget.booking.id) return b;
      }
      return widget.booking;
    }

    // 1. Exact document ID match across all categorized lists
    for (final b in controller.activeBookings) {
      if (b.id == widget.booking.id) return b;
    }
    for (final b in controller.completedBookings) {
      if (b.id == widget.booking.id) return b;
    }
    for (final b in controller.cancelledBookings) {
      if (b.id == widget.booking.id) return b;
    }

    // 2. Fallback to manifest bookingId match (excluding cx_* history docs)
    if (widget.booking.bookingId.isNotEmpty) {
      for (final b in controller.activeBookings) {
        if (!b.isCancelledRecord && b.bookingId == widget.booking.bookingId) {
          return b;
        }
      }
      for (final b in controller.completedBookings) {
        if (!b.isCancelledRecord && b.bookingId == widget.booking.bookingId) {
          return b;
        }
      }
      for (final b in controller.cancelledBookings) {
        if (!b.isCancelledRecord && b.bookingId == widget.booking.bookingId) {
          return b;
        }
      }
    }

    return widget.booking;
  }

  @override
  void initState() {
    super.initState();
    final controller = Get.find<ActiveJobsController>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (currentBooking.isEnded) {
        controller.loadEndedTripStaticRoute(currentBooking);
      } else {
        controller.initActiveJobMap(currentBooking);
      }
    });
  }

  @override
  void dispose() {
    final controller = Get.find<ActiveJobsController>();
    controller.stopDetailLocationStream();
    super.dispose();
  }

  /// Cleanly normalize status strings across all Firestore schemas
  String _getNormalizedStatus(String rawStatus) {
    final clean = rawStatus.toLowerCase().trim().replaceAll(RegExp(r'[^a-z]'), '');
    if (clean.contains('deliver') || clean.contains('complete') || clean.contains('done') || clean.contains('finish')) {
      return 'delivered';
    }
    if (clean.contains('transit') || clean.contains('picked') || clean.contains('loaded') || clean.contains('started')) {
      return 'intransit';
    }
    if (clean.contains('way') || clean.contains('enroute') || clean.contains('arrived') || clean.contains('heading')) {
      return 'onthewaytopickup';
    }
    if (clean.contains('cancel') || clean.contains('release')) {
      return 'cancelled';
    }
    return 'confirmed';
  }

  Widget _buildActiveTaskMapView(ActiveJobsController controller, LatLng pickupLocation) {
    return StableActiveJobMap(
      key: const ValueKey('stable_active_job_map_key'),
      initialTarget: pickupLocation,
      controller: controller,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<ActiveJobsController>();

    return Obx(() {
      final booking = currentBooking;
      final isEnded = booking.isEnded;
      final isReceiptEligible = ReceiptGenerator.isReceiptEligible(booking);

      String shortId = booking.bookingId;
      if (shortId.isEmpty) {
        if (booking.id.startsWith('cx_')) {
          final parts = booking.id.split('_');
          shortId = parts.length > 1 ? parts[1] : booking.id;
        } else {
          shortId = booking.id;
        }
      }
      if (shortId.length > 8 && !shortId.contains('-')) {
        shortId = shortId.substring(0, 8).toUpperCase();
      }

      final pickupLocation = booking.pickupLocation != null && booking.pickupLocation!.latitude != 0
          ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
          : const LatLng(5.6037, -0.1870);

      final isDark = Theme.of(context).brightness == Brightness.dark;

      return Scaffold(
        backgroundColor: isDark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: Text(
            isEnded ? 'Trip Details (#$shortId)' : 'Trip #$shortId',
            style: TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.bold),
          ),
          backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
          elevation: 0.5,
          iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black),
          actions: [
            if (booking.isChatActive)
              Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Iconsax.messages_2, color: AvailColors.primary),
                    tooltip: 'In-App Trip Chat',
                    onPressed: () => Get.to(() => TripChatScreen(booking: booking)),
                  ),
                  Positioned(
                    right: 6,
                    top: 8,
                    child: UnreadChatBadge(booking: booking, compact: true),
                  ),
                ],
              ),
            IconButton(
              icon: const Icon(Iconsax.support, color: AvailColors.primary),
              tooltip: 'Support & Emergency SOS',
              onPressed: () => _showTripSupportSheet(context, booking, shortId),
            ),
            if (isReceiptEligible)
              IconButton(
                icon: const Icon(Iconsax.receipt_item, color: Colors.green),
                tooltip: 'Download Official Receipt',
                onPressed: () => ReceiptGenerator.downloadOrShareReceipt(context, booking),
              )
            else if (!isEnded && GetStorage().read('is_company_driver') == true)
              IconButton(
                icon: const Icon(Iconsax.buildings, color: Colors.blue),
                tooltip: 'Fleet Manager Support',
                onPressed: () => controller.showCompanyDriverManagerContactDialog(context, booking),
              )
            else if (!isEnded)
              IconButton(
                icon: const Icon(Iconsax.close_circle, color: Colors.red),
                tooltip: 'Cancel / Release Freight',
                onPressed: () => controller.showCancelTripConfirmationDialog(context, booking),
              ),
          ],
        ),
        body: isEnded
            ? _buildEndedTripDetailBody(context, booking, controller)
            : Stack(
                children: [
                  // 1. Real-time Navigation Map View
                  _buildActiveTaskMapView(controller, pickupLocation),

                // 2. IN-APP 3D VOICE NAVIGATION TOP MANEUVER BANNER
                Obx(() {
                  if (!controller.isNavigating.value) return const SizedBox.shrink();

                  return Positioned(
                    top: 10,
                    left: 15,
                    right: 15,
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
                              IconButton(
                                onPressed: () => controller.exitInAppNavigation(widget.booking),
                                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),

                // 3. Floating Map Controls
                Positioned(
                  right: 15,
                  bottom: controller.isNavigating.value ? 20 : 350,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Obx(
                        () => FloatingActionButton(
                          heroTag: 'active_traffic_toggle',
                          mini: true,
                          backgroundColor: controller.isTrafficEnabled.value
                              ? Colors.green
                              : (isDark ? const Color(0xFF1E293B) : Colors.white),
                          onPressed: () => controller.toggleTraffic(),
                          child: Icon(
                            Iconsax.layer,
                            color: controller.isTrafficEnabled.value
                                ? Colors.white
                                : (isDark ? Colors.white : Colors.black87),
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton(
                        heroTag: 'active_reframe_route',
                        mini: true,
                        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                        onPressed: () => controller.reframeRoute(widget.booking),
                        child: const Icon(Iconsax.scan, color: Colors.blue),
                      ),
                      const SizedBox(height: 8),
                      FloatingActionButton(
                        heroTag: 'active_recenter_driver',
                        mini: true,
                        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                        onPressed: () => controller.recenterCameraOnDriver(currentBooking),
                        child: const Icon(Iconsax.radar5, color: AvailColors.primary),
                      ),
                    ],
                  ),
                ),

                // 4. Bottom Action Panel for Active Trip
                Obx(() {
                  if (controller.isNavigating.value) return const SizedBox.shrink();

                  final booking = currentBooking;

                  return DraggableScrollableSheet(
                    initialChildSize: 0.62,
                    minChildSize: 0.38,
                    maxChildSize: 0.95,
                    builder: (context, scrollController) {
                      return Container(
                        padding: const EdgeInsets.all(AvailSizes.defaultspace),
                        decoration: BoxDecoration(
                          color: Theme.of(context).scaffoldBackgroundColor,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 15,
                              offset: const Offset(0, -4),
                            )
                          ],
                        ),
                        child: ListView(
                          controller: scrollController,
                          children: [
                            Center(
                              child: Container(
                                width: 40,
                                height: 5,
                                decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                            const SizedBox(height: 15),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  booking.truckType.toUpperCase(),
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AvailColors.primary, fontSize: 13),
                                ),
                                Text(
                                  AvailFormatter.formatCurrency(booking.price),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Colors.green),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Navigation Header Strip
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Iconsax.routing, size: 16, color: Colors.blue),
                                      const SizedBox(width: 6),
                                      Text(
                                        controller.detailDistance.value.isNotEmpty ? controller.detailDistance.value : '${booking.distance} km',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blue),
                                      ),
                                    ],
                                  ),
                                  ElevatedButton.icon(
                                    onPressed: () => controller.startInAppNavigation(booking),
                                    icon: const Icon(Iconsax.direct_right, size: 14, color: Colors.black),
                                    label: const Text('3D Nav', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.black)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AvailColors.primary,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Google Live Traffic & Alternative Route Chips
                            _buildTrafficRouteSuggestionsSection(context, booking, controller),

                            const SizedBox(height: 16),
                            // Delivery Lifecycle Progress Chain Card
                            _buildDeliveryLifecycleChainCard(context, booking, controller),
                            const SizedBox(height: 16),
                            _buildRouteAddressesCard(context, booking),
                            const SizedBox(height: 16),
                            _buildCargoSpecificationsCard(context, booking),
                            const SizedBox(height: 16),
                            _buildLoadDescriptionCard(context, booking),
                            const SizedBox(height: 16),
                            _buildAttachedDocumentsCard(context, booking, controller),
                            const SizedBox(height: 16),
                            _buildContactCards(context, booking, controller),
                            const SizedBox(height: 20),
                            // Action Stage Buttons
                            _buildActionButton(context, booking, controller),
                          ],
                        ),
                      );
                    },
                  );
                }),
              ],
            ),
      );
    });
  }

  /// Google Live Traffic Route Suggestion Selector Chips for Active Task Bottom Sheet
  Widget _buildTrafficRouteSuggestionsSection(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Obx(() {
      if (controller.realRouteResults.isEmpty) return const SizedBox.shrink();

      return Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(top: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
              blurRadius: 10,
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
                  'Route Options (${controller.realRouteResults.length})',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 10),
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
                      onSelected: (_) => controller.selectRouteOption(booking, i),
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
                              ? (isDark ? Colors.black : Colors.white)
                              : (isDark ? Colors.grey.shade200 : Colors.black87),
                        ),
                      ),
                      selectedColor: isDark ? AvailColors.primary : const Color(0xFF0F172A),
                      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.grey.shade100,
                      side: BorderSide(
                        color: isSelected ? route.trafficColor : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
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
    });
  }

  /// Visual Delivery Lifecycle Progress Chain Card
  Widget _buildDeliveryLifecycleChainCard(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normStatus = _getNormalizedStatus(booking.status);

    int activeStep = 1;
    if (normStatus == 'onthewaytopickup') activeStep = 2;
    if (normStatus == 'intransit') activeStep = 3;
    if (normStatus == 'delivered') activeStep = 4;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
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
              const Row(
                children: [
                  Icon(Iconsax.status_up, color: AvailColors.primary, size: 20),
                  SizedBox(width: 8),
                  Text('Delivery Lifecycle Chain', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: activeStep == 4
                      ? (isDark ? Colors.green.withValues(alpha: 0.16) : Colors.green.shade50)
                      : activeStep == 3
                          ? (isDark ? Colors.indigo.withValues(alpha: 0.16) : Colors.indigo.shade50)
                          : (isDark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  normStatus == 'confirmed'
                      ? 'ASSIGNED'
                      : normStatus == 'onthewaytopickup'
                          ? 'EN ROUTE PICKUP'
                          : normStatus == 'intransit'
                              ? 'IN TRANSIT'
                              : 'DELIVERED & COMPLETED',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: activeStep == 4
                        ? (isDark ? Colors.green.shade200 : Colors.green.shade900)
                        : activeStep == 3
                            ? (isDark ? Colors.indigo.shade200 : Colors.indigo.shade900)
                            : (isDark ? Colors.blue.shade200 : Colors.blue.shade900),
                    fontSize: 9,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Horizontal Stage Pipeline Chain (All 4 Steps)
          Row(
            children: [
              _buildChainStepNode(
                stepNum: '1',
                title: 'Assigned',
                isCompleted: activeStep > 1,
                isActive: activeStep == 1,
                isDark: isDark,
              ),
              _buildChainConnector(isCompleted: activeStep > 1, isDark: isDark),
              _buildChainStepNode(
                stepNum: '2',
                title: 'At Pickup',
                isCompleted: activeStep > 2,
                isActive: activeStep == 2,
                isDark: isDark,
              ),
              _buildChainConnector(isCompleted: activeStep > 2, isDark: isDark),
              _buildChainStepNode(
                stepNum: '3',
                title: 'In Transit',
                isCompleted: activeStep > 3,
                isActive: activeStep == 3,
                isDark: isDark,
              ),
              _buildChainConnector(isCompleted: activeStep > 3, isDark: isDark),
              _buildChainStepNode(
                stepNum: '4',
                title: 'Delivered',
                isCompleted: activeStep == 4,
                isActive: activeStep == 4,
                isDark: isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChainStepNode({
    required String stepNum,
    required String title,
    required bool isCompleted,
    required bool isActive,
    required bool isDark,
  }) {
    Color bg = isDark ? const Color(0xFF0F172A) : Colors.grey.shade100;
    Color fg = Colors.grey;
    if (isCompleted) {
      bg = Colors.green;
      fg = Colors.white;
    } else if (isActive) {
      bg = AvailColors.primary;
      fg = Colors.black;
    }

    return Expanded(
      child: Column(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Center(
              child: isCompleted
                  ? const Icon(Icons.check_rounded, color: Colors.white, size: 16)
                  : Text(
                      stepNum,
                      style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 12),
                    ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 10,
              fontWeight: isActive || isCompleted ? FontWeight.bold : FontWeight.normal,
              color: isActive || isCompleted ? (isDark ? Colors.white : Colors.black87) : Colors.grey,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildChainConnector({required bool isCompleted, required bool isDark}) {
    return Container(
      width: 20,
      height: 3,
      color: isCompleted ? Colors.green : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
    );
  }

  /// Route Addresses Card (Pickup & Dropoff with intermediate stops & transit conduit)
  Widget _buildRouteAddressesCard(BuildContext context, BookingModel booking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Origin: Pickup Point (A)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF10B981), Color(0xFF047857)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF10B981).withValues(alpha: 0.35),
                          blurRadius: 4,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        'A',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 2.5,
                    height: booking.stops.isNotEmpty ? 24 : 36,
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF10B981),
                          Colors.grey.shade400,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'ORIGIN • PICKUP LOCATION',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF059669),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      booking.pickupAddress.isNotEmpty ? booking.pickupAddress : 'Pickup Location',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Intermediate Stops
          ...booking.stops.asMap().entries.map((entry) {
            final idx = entry.key;
            final stop = entry.value;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFFB45309)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(7),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                            blurRadius: 4,
                            offset: const Offset(0, 1.5),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          '${idx + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 2.5,
                      height: 24,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'STOP ${idx + 1}',
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFB45309),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        stop['address'] ?? '',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),

          // Destination: Dropoff Point (B)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(7),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                      blurRadius: 4,
                      offset: const Offset(0, 1.5),
                    ),
                  ],
                ),
                child: const Center(
                  child: Text(
                    'B',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'DESTINATION • DROPOFF',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFDC2626),
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      booking.dropoffAddress.isNotEmpty ? booking.dropoffAddress : 'Dropoff Location',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Attached Documents Card (Waybills, Manifests, Customs Files)
  Widget _buildAttachedDocumentsCard(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final docs = booking.documents;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Iconsax.document_text, color: Colors.blue, size: 20),
              const SizedBox(width: 8),
              const Text('Attached Documents & Waybills', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${docs.length} ${docs.length == 1 ? 'FILE' : 'FILES'}',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (docs.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: isDark ? Border.all(color: const Color(0xFF334155)) : null,
              ),
              child: const Row(
                children: [
                  Icon(Iconsax.info_circle, size: 16, color: Colors.grey),
                  SizedBox(width: 8),
                  Text('No attached documents provided for this freight.', style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            )
          else
            Column(
              children: docs.map((docMap) {
                final name = docMap['name'] ?? docMap['title'] ?? docMap['filename'] ?? 'Attached Document';
                final urlOrPath = docMap['url'] ?? docMap['path'] ?? docMap['fileUrl'] ?? docMap['file_url'] ?? '';

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.blue.withValues(alpha: 0.15) : Colors.blue.shade50,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Iconsax.document, color: Colors.blue, size: 18),
                    ),
                    title: Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: const Text('Tap to view, inspect or download', style: TextStyle(fontSize: 10, color: Colors.grey)),
                    trailing: const Icon(Iconsax.arrow_right_3, size: 16, color: Colors.blue),
                    onTap: () => controller.showDocumentActionModal(context, name, urlOrPath, rawDocMap: docMap),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  /// Load Description & Handling Special Notes Card
  Widget _buildLoadDescriptionCard(BuildContext context, BookingModel booking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasDesc = booking.loadDescription.isNotEmpty;
    final hasSpecialFlags = booking.isFragile || booking.isInsured || booking.requiresLoadingAssistance;

    if (!hasDesc && !hasSpecialFlags) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Iconsax.note_text, color: Colors.orange, size: 20),
              SizedBox(width: 8),
              Text('Load Description & Handling', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
          if (hasDesc) ...[
            const SizedBox(height: 10),
            Text(
              booking.loadDescription,
              style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade300 : Colors.black87, height: 1.4),
            ),
          ],
          if (hasSpecialFlags) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (booking.isFragile)
                  _buildHandlingChip('FRAGILE CARGO', Colors.orange, Iconsax.warning_2),
                if (booking.isInsured)
                  _buildHandlingChip('INSURED SHIPMENT', Colors.blue, Iconsax.shield_tick),
                if (booking.requiresLoadingAssistance)
                  _buildHandlingChip('LOADING ASSISTANCE REQUIRED', Colors.purple, Iconsax.box),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHandlingChip(String label, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  /// STANDARD CLEAN DETAIL BODY FOR COMPLETED OR CANCELLED TRIPS (No dynamic routing)
  Widget _buildEndedTripDetailBody(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDelivered = ReceiptGenerator.isReceiptEligible(booking);

    final gross = booking.price;
    final commissionPercent = booking.platformCommissionPercent ?? 15.0;
    final commission = booking.platformFee ?? (gross * (commissionPercent / 100.0));
    final netPayout = booking.driverPayout ?? (gross - commission);
    final feeRate = commissionPercent / 100.0;
    final isPaidOnline = booking.isPaidOnline;

    final pickupLocation = booking.pickupLocation != null && booking.pickupLocation!.latitude != 0
        ? LatLng(booking.pickupLocation!.latitude, booking.pickupLocation!.longitude)
        : const LatLng(5.6037, -0.1870);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Standard Static Map View showing Origin & Destination Route ONLY
          SizedBox(
            height: 220,
            child: Stack(
              children: [
                GoogleMapsGate(
                  builder: (_) => Obx(
                    () => GoogleMap(
                      initialCameraPosition: CameraPosition(target: pickupLocation, zoom: 12),
                      style: isDark ? AvailMapStyles.darkMapStyle : null,
                      markers: Set<Marker>.from(controller.detailMarkers),
                      polylines: Set<Polyline>.from(controller.detailPolylines),
                      myLocationEnabled: false,
                      zoomControlsEnabled: false,
                      onMapCreated: (mapCtrl) {
                        controller.detailMapController = mapCtrl;
                        controller.loadEndedTripStaticRoute(booking);
                      },
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'ended_reframe_route',
                    backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    onPressed: () {
                      controller.loadEndedTripStaticRoute(booking);
                    },
                    child: const Icon(Iconsax.scan, color: AvailColors.primary, size: 18),
                  ),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 2. Status Badge Header Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDelivered
                        ? (isDark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50)
                        : (isDark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDelivered
                          ? (isDark ? Colors.green.withValues(alpha: 0.4) : Colors.green.shade300)
                          : (isDark ? Colors.red.withValues(alpha: 0.4) : Colors.red.shade300),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDelivered
                              ? (isDark ? Colors.green.withValues(alpha: 0.2) : Colors.green.shade100)
                              : (isDark ? Colors.red.withValues(alpha: 0.2) : Colors.red.shade100),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isDelivered ? Icons.check_circle_rounded : Iconsax.close_circle,
                          color: isDelivered
                              ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
                              : (isDark ? Colors.red.shade300 : Colors.red.shade800),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isDelivered ? 'TRIP COMPLETED & DELIVERED' : 'TRIP CANCELLED / RELEASED',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                color: isDelivered
                                    ? (isDark ? Colors.green.shade200 : Colors.green.shade900)
                                    : (isDark ? Colors.red.shade200 : Colors.red.shade900),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isDelivered
                                  ? 'Cargo delivered safely. Official receipt & payout generated.'
                                  : 'Trip was released back to map. No platform commission charged.',
                              style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade300 : Colors.grey[800]),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 3. Financial Fare Breakdown Card
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03), blurRadius: 8, offset: const Offset(0, 2))],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Financial Fare Breakdown', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          Builder(
                            builder: (_) {
                              final Color badgeBg;
                              final Color badgeFg;
                              final String badgeLabel;
                              if (isPaidOnline) {
                                badgeBg = isDark ? Colors.green.withValues(alpha: 0.16) : Colors.green.shade50;
                                badgeFg = isDark ? Colors.green.shade200 : Colors.green.shade900;
                                badgeLabel = 'PAID ONLINE ✓';
                              } else if (booking.isPaidCash) {
                                badgeBg = isDark ? Colors.teal.withValues(alpha: 0.18) : Colors.teal.shade50;
                                badgeFg = isDark ? Colors.teal.shade200 : Colors.teal.shade900;
                                badgeLabel = 'PAID IN CASH ✓';
                              } else if (booking.isCashPendingConfirmation) {
                                badgeBg = isDark ? Colors.amber.withValues(alpha: 0.18) : Colors.amber.shade50;
                                badgeFg = isDark ? Colors.amber.shade200 : Colors.amber.shade900;
                                badgeLabel = 'CASH REPORTED';
                              } else if (booking.isCashDisputed) {
                                badgeBg = isDark ? Colors.red.withValues(alpha: 0.18) : Colors.red.shade50;
                                badgeFg = isDark ? Colors.red.shade200 : Colors.red.shade900;
                                badgeLabel = 'CASH DISPUTED';
                              } else {
                                badgeBg = isDark ? Colors.orange.withValues(alpha: 0.16) : Colors.orange.shade50;
                                badgeFg = isDark ? Colors.orange.shade200 : Colors.orange.shade900;
                                badgeLabel = 'CASH ON DELIVERY';
                              }
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  badgeLabel,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 9,
                                    color: badgeFg,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      if (isPaidOnline) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: isDark ? Colors.green.withValues(alpha: 0.35) : Colors.green.shade200),
                          ),
                          child: Text(
                            'Paid online via Paystack — DO NOT collect cash from receiver/shipper.',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.green.shade200 : Colors.green.shade900,
                            ),
                          ),
                        ),
                      ] else if (isDelivered) ...[
                        const SizedBox(height: 10),
                        _buildDriverCashSettlementBanner(context, booking, isDark),
                      ],
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Gross Trip Fare', style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.black54)),
                          Text(
                            AvailFormatter.formatCurrency(gross),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                          ),
                        ],
                      ),
                      if (isDelivered) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Platform Fee (${(feeRate * 100).toStringAsFixed(0)}%)',
                              style: TextStyle(fontSize: 12, color: isDark ? Colors.grey.shade400 : Colors.black54),
                            ),
                            Text(
                              '- ${AvailFormatter.formatCurrency(commission)}',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.red.shade300 : Colors.red.shade700),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Net Driver Payout',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                            ),
                            Text(AvailFormatter.formatCurrency(netPayout), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.green)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),
                _buildRouteAddressesCard(context, booking),
                const SizedBox(height: 16),
                _buildCargoSpecificationsCard(context, booking),
                const SizedBox(height: 16),
                _buildLoadDescriptionCard(context, booking),
                const SizedBox(height: 16),
                _buildAttachedDocumentsCard(context, booking, controller),
                const SizedBox(height: 20),

                // View & Download Official PDF Receipt Buttons (Completed/Delivered Trips ONLY)
                if (isDelivered)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _showOfficialReceiptDialog(context, booking),
                          icon: Icon(Iconsax.eye, size: 16, color: isDark ? Colors.white : Colors.black87),
                          label: Text(
                            'Preview Receipt',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            side: BorderSide(color: isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: () => ReceiptGenerator.downloadOrShareReceipt(context, booking),
                          icon: const Icon(Iconsax.document_download, size: 18, color: Colors.black),
                          label: const Text('Download PDF Receipt', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AvailColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? const Color(0xFF334155) : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Iconsax.info_circle,
                          size: 18,
                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Official freight receipts are not generated or downloadable for cancelled trips.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// CASH PAYMENT HANDSHAKE BANNER FOR DELIVERED NON-ONLINE TRIPS
  Widget _buildDriverCashSettlementBanner(
    BuildContext context,
    BookingModel booking,
    bool isDark,
  ) {
    if (booking.isPaidCash) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? Colors.teal.withValues(alpha: 0.16) : Colors.teal.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.teal.withValues(alpha: 0.4) : Colors.teal.shade200,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.verified_rounded,
              size: 18,
              color: isDark ? Colors.teal.shade300 : Colors.teal.shade800,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Cash payment confirmed ✓ — Trip settled.',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.teal.shade200 : Colors.teal.shade900,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (booking.isCashPendingConfirmation) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? Colors.amber.withValues(alpha: 0.16) : Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.amber.withValues(alpha: 0.45) : Colors.amber.shade300,
            width: 1.2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Iconsax.money_recive,
                  size: 18,
                  color: isDark ? Colors.amber.shade300 : Colors.amber.shade900,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Shipper Reported Cash Payment',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'The shipper indicated they paid ${AvailFormatter.formatCurrency(booking.price)} in cash. Please confirm if you received it.',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.grey.shade200 : Colors.grey.shade800,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isUpdatingCashStatus
                        ? null
                        : () => _handleDriverCashAction(booking, received: true),
                    icon: _isUpdatingCashStatus
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline, size: 16, color: Colors.white),
                    label: const Text(
                      'Confirm Cash Received',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _isUpdatingCashStatus
                      ? null
                      : () => _showCashDisputeDialog(context, booking),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    side: BorderSide(color: Colors.red.shade400),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text(
                    'Not Received',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (booking.isCashDisputed) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.red.withValues(alpha: 0.4) : Colors.red.shade200,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Iconsax.warning_2,
                  size: 18,
                  color: isDark ? Colors.red.shade300 : Colors.red.shade800,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cash Payment Marked Not Received',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.red.shade200 : Colors.red.shade900,
                    ),
                  ),
                ),
              ],
            ),
            if ((booking.cashDisputeReason ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Note: ${booking.cashDisputeReason}',
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                ),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isUpdatingCashStatus
                    ? null
                    : () => _handleDriverCashAction(booking, received: true),
                icon: _isUpdatingCashStatus
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline, size: 16, color: Colors.white),
                label: const Text(
                  'Mark Cash Received',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Delivered, unpaid Cash on Delivery — allow driver to proactively confirm collection
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.orange.shade50.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : Colors.orange.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cash on Delivery — Collected cash from shipper/receiver?',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.orange.shade200 : Colors.orange.shade900,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isUpdatingCashStatus
                  ? null
                  : () => _handleDriverCashAction(booking, received: true),
              icon: _isUpdatingCashStatus
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      Iconsax.money_tick,
                      size: 16,
                      color: isDark ? Colors.teal.shade300 : Colors.teal.shade800,
                    ),
              label: Text(
                'Confirm Cash Collected',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.teal.shade200 : Colors.teal.shade900,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: isDark ? Colors.teal.shade400 : Colors.teal.shade600,
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDriverCashAction(
    BookingModel booking, {
    required bool received,
    String reason = '',
  }) async {
    if (_isUpdatingCashStatus) return;
    setState(() => _isUpdatingCashStatus = true);
    try {
      final result = await BookingRepository.instance.confirmCashPayment(
        bookingId: booking.id,
        received: received,
        reason: reason,
      );
      if (GetStorage().read('is_company_driver') != true &&
          Get.isRegistered<DriverEarningsController>()) {
        Get.find<DriverEarningsController>().fetchEarningsData();
      }
      if (!mounted) return;
      if (received) {
        final double updatedOwed = (result['commissionOwed'] as num?)?.toDouble() ?? 0.0;
        AvailLoaders.successSnackBar(
          title: 'Cash Confirmed',
          message: updatedOwed > 0.005
              ? 'Marked Paid in Cash. Pending platform fee balance: ${AvailFormatter.formatCurrency(updatedOwed)}.'
              : 'Trip payment has been marked as Paid in Cash.',
        );
      } else {
        AvailLoaders.warningSnackBar(
          title: 'Cash Disputed',
          message: 'Shipper and Admin have been notified that cash was not received.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      AvailLoaders.errorSnackBar(
        title: 'Update Failed',
        message: e.toString(),
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingCashStatus = false);
      }
    }
  }

  void _showCashDisputeDialog(BuildContext context, BookingModel booking) {
    String reasonText = '';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Iconsax.warning_2, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Cash Not Received?',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This will flag the cash claim as disputed and notify the shipper to pay online or hand over cash.',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (value) => reasonText = value,
              maxLines: 2,
              maxLength: 200,
              decoration: InputDecoration(
                hintText: 'Optional note (e.g., Receiver did not pay cash)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.all(10),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final note = reasonText.trim();
              Navigator.pop(ctx);
              _handleDriverCashAction(booking, received: false, reason: note);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text(
              'Flag Not Received',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  /// OFFICIAL RECEIPT MODAL DIALOG
  void _showOfficialReceiptDialog(BuildContext context, BookingModel booking) {
    if (!ReceiptGenerator.isReceiptEligible(booking)) {
      AvailLoaders.warningSnackBar(
        title: 'Receipt Unavailable',
        message: 'Official freight receipts are only available for completed and delivered trips.',
      );
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gross = booking.price;
    final commissionPercent = booking.platformCommissionPercent ?? 15.0;
    final commission = booking.platformFee ?? (gross * (commissionPercent / 100.0));
    final netPayout = booking.driverPayout ?? (gross - commission);
    final feeRate = commissionPercent / 100.0;
    final isPaidOnline = booking.isPaidOnline;
    final dateStr = AvailHelperFunctions.getFormattedDate(booking.timestamp);

    String shortId = booking.bookingId;
    if (shortId.isEmpty) {
      if (booking.id.startsWith('cx_')) {
        final parts = booking.id.split('_');
        shortId = parts.length > 1 ? parts[1] : booking.id;
      } else {
        shortId = booking.id;
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Container(
          padding: const EdgeInsets.all(20),
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Company Branding
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const HaujzoBrandLogo.badge(height: 34, width: 34),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'HAUJZO PRO',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: isDark ? Colors.white : Colors.black87, letterSpacing: 1),
                          ),
                          Text('OFFICIAL FREIGHT RECEIPT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade400 : Colors.grey[600])),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Trip Ref: #$shortId', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Text(dateStr, style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey[600])),
                ],
              ),
              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: isDark ? Border.all(color: const Color(0xFF334155)) : null,
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Shipper:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        Text(booking.senderName.isNotEmpty ? booking.senderName : 'Shipper Contact', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Truck Type:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        Text(booking.truckType.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Payment Status:', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        Text(
                          isPaidOnline
                              ? 'PAID ONLINE'
                              : booking.isPaidCash
                                  ? 'PAID IN CASH'
                                  : booking.isCashPendingConfirmation
                                      ? 'CASH PENDING'
                                      : booking.isCashDisputed
                                          ? 'CASH DISPUTED'
                                          : 'CASH ON DELIVERY',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isPaidOnline
                                ? (isDark ? Colors.blue.shade200 : Colors.blue.shade900)
                                : booking.isPaidCash
                                    ? (isDark ? Colors.green.shade200 : Colors.green.shade900)
                                    : booking.isCashDisputed
                                        ? (isDark ? Colors.red.shade200 : Colors.red.shade900)
                                        : (isDark ? Colors.orange.shade200 : Colors.orange.shade900),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Fare Matrix
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Gross Fare:', style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.black87)),
                  Text(AvailFormatter.formatCurrency(gross), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Platform Fee (${(feeRate * 100).toStringAsFixed(0)}%):',
                    style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.black87),
                  ),
                  Text(
                    '- ${AvailFormatter.formatCurrency(commission)}',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: isDark ? Colors.red.shade300 : Colors.red.shade700),
                  ),
                ],
              ),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Net Driver Payout:', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  Text(AvailFormatter.formatCurrency(netPayout), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.green)),
                ],
              ),

              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    ReceiptGenerator.downloadOrShareReceipt(context, booking);
                  },
                  icon: const Icon(Iconsax.document_download, size: 18, color: Colors.black),
                  label: const Text('Download PDF Receipt', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AvailColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Cargo & Freight Specs Card
  Widget _buildCargoSpecificationsCard(BuildContext context, BookingModel booking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Iconsax.box_search, color: AvailColors.primary, size: 20),
              const SizedBox(width: 8),
              const Text('Cargo Specifications', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AvailColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  booking.cargoType.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AvailColors.primary, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: _buildSpecTile('Weight', '${booking.weight} kg', Iconsax.weight, isDark: isDark),
              ),
              if (booking.containerSize.isNotEmpty && booking.containerSize != 'None')
                Expanded(
                  child: _buildSpecTile('Container', '${booking.containerSize} (${booking.containerStatus})', Iconsax.box, isDark: isDark),
                ),
              if (booking.cargoValue != null && booking.cargoValue! > 0)
                Expanded(
                  child: _buildSpecTile(
                    'Declared Value',
                    booking.cargoValue != null && booking.cargoValue! > 0
                        ? AvailFormatter.formatCurrency(booking.cargoValue!)
                        : 'Not Declared',
                    Iconsax.dollar_circle,
                    isDark: isDark,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSpecTile(String title, String val, IconData icon, {bool isDark = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Row(
          children: [
            Icon(icon, size: 12, color: isDark ? Colors.grey.shade400 : Colors.grey[700]),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                val,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Shipper & Receiver Contact Cards
  Widget _buildContactCards(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('SHIPPER / SENDER', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.green)),
                const SizedBox(height: 2),
                Text(
                  booking.senderName.isNotEmpty ? booking.senderName : 'Shipper Contact',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: booking.isChatActive
                          ? Stack(
                              clipBehavior: Clip.none,
                              children: [
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () => Get.to(
                                        () => TripChatScreen(booking: booking)),
                                    icon: const Icon(Iconsax.messages_2,
                                        size: 14, color: Colors.black),
                                    label: const Text('In-App Chat',
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.black)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AvailColors.primary,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      elevation: 0,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: -4,
                                  top: -4,
                                  child: UnreadChatBadge(
                                      booking: booking, compact: true),
                                ),
                              ],
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 8, horizontal: 8),
                              decoration: BoxDecoration(
                                color: Colors.grey.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: Colors.grey.withValues(alpha: 0.25)),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Iconsax.lock,
                                      size: 13, color: Colors.grey),
                                  SizedBox(width: 5),
                                  Text(
                                    'Chat Closed',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => controller.showCommunicationOptionsModal(
                          context, booking,
                          isShipper: true),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Iconsax.call,
                            size: 15, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('RECEIVER / CONSIGNEE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.blue)),
                const SizedBox(height: 2),
                Text(
                  booking.receiverName.isNotEmpty ? booking.receiverName : 'Consignee Contact',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => controller.showCommunicationOptionsModal(context, booking, isShipper: false),
                    icon: const Icon(Iconsax.call, size: 14, color: Colors.white),
                    label: const Text('Contact Receiver', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    final normStatus = _getNormalizedStatus(booking.status);

    final distPickup = controller.getDistanceToPickupMeters(booking);
    final distDropoff = controller.getDistanceToDropoffMeters(booking);

    final geofenceCfg = GeofenceConfigService.instance;
    final pickupLimitLabel = geofenceCfg.formatRadiusLabel(geofenceCfg.pickupRadiusMeters.value);
    final dropoffLimitLabel = geofenceCfg.formatRadiusLabel(geofenceCfg.dropoffRadiusMeters.value);

    final isPickupInRange = controller.isWithinPickupGeofence(booking);
    final isDropoffInRange = controller.isWithinDropoffGeofence(booking);

    Widget primaryStageButton;

    final isDarkBtn = Theme.of(context).brightness == Brightness.dark;
    final disabledBtnBg = isDarkBtn ? const Color(0xFF1E293B) : Colors.grey.shade300;
    final disabledBtnFg = isDarkBtn ? Colors.grey.shade500 : Colors.grey.shade600;

    // Fleet Manager (Company Account): drivers normally execute stage progression on site;
    // managers get Reassign, Cancel/Release, and an audited Manager Status Override panel here.
    if (controller.isBusinessManagerForBooking(booking) && normStatus != 'delivered') {
      return _buildFleetManagerDispatchControls(
        context,
        booking,
        normStatus,
        controller,
        isPickupInRange: isPickupInRange,
        isDropoffInRange: isDropoffInRange,
      );
    }

    if (normStatus == 'confirmed') {
      primaryStageButton = Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isPickupInRange ? () => controller.updateJobStage(booking, 'onTheWayToPickup') : null,
              icon: Icon(
                isPickupInRange ? Iconsax.location_tick : Iconsax.location_slash,
                color: isPickupInRange ? Colors.black : disabledBtnFg,
                size: 20,
              ),
              label: Text(
                '1. Arrived at Pickup Location',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: isPickupInRange ? Colors.black : disabledBtnFg,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isPickupInRange ? AvailColors.primary : disabledBtnBg,
                disabledBackgroundColor: disabledBtnBg,
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
              ),
            ),
          ),
          if (!isPickupInRange) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Iconsax.info_circle, size: 12, color: Colors.orange),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    distPickup == double.infinity
                        ? '🔒 Locked: Location services are disabled. Turn ON GPS to enable.'
                        : '🔒 Locked: You are ${(distPickup / 1000).toStringAsFixed(2)} km away. Move within $pickupLimitLabel of Pickup to enable.',
                    style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ],
        ],
      );
    } else if (normStatus == 'onthewaytopickup') {
      primaryStageButton = Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isPickupInRange ? () => controller.updateJobStage(booking, 'inTransit') : null,
              icon: Icon(
                isPickupInRange ? Iconsax.truck_fast : Iconsax.location_slash,
                color: isPickupInRange ? Colors.white : disabledBtnFg,
                size: 20,
              ),
              label: Text(
                '2. Cargo Loaded - Start Trip',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: isPickupInRange ? Colors.white : disabledBtnFg,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isPickupInRange ? Colors.blue : disabledBtnBg,
                disabledBackgroundColor: disabledBtnBg,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (!isPickupInRange) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Iconsax.info_circle, size: 12, color: Colors.orange),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    distPickup == double.infinity
                        ? '🔒 Locked: Location services are disabled. Turn ON GPS to enable.'
                        : '🔒 Locked: You are ${(distPickup / 1000).toStringAsFixed(2)} km away. Must be within $pickupLimitLabel of Pickup to start trip.',
                    style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ],
        ],
      );
    } else if (normStatus == 'intransit') {
      primaryStageButton = Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isDropoffInRange ? () => showDeliveryConfirmationSheet(context, booking, controller) : null,
              icon: Icon(
                isDropoffInRange ? Iconsax.verify : Iconsax.location_slash,
                color: isDropoffInRange ? Colors.white : disabledBtnFg,
                size: 20,
              ),
              label: Text(
                '3. Complete Delivery & Sign Waybill',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: isDropoffInRange ? Colors.white : disabledBtnFg,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDropoffInRange ? Colors.green : disabledBtnBg,
                disabledBackgroundColor: disabledBtnBg,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (!isDropoffInRange) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Iconsax.info_circle, size: 12, color: Colors.orange),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    distDropoff == double.infinity
                        ? '🔒 Locked: Location services are disabled. Turn ON GPS to enable.'
                        : '🔒 Locked: You are ${(distDropoff / 1000).toStringAsFixed(2)} km away. Move within $dropoffLimitLabel of Dropoff to enable.',
                    style: const TextStyle(fontSize: 10, color: Colors.orange, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ],
        ],
      );
    } else if (normStatus == 'delivered') {
      primaryStageButton = SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: () => _showOfficialReceiptDialog(context, booking),
          icon: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
          label: const Text(
            '4. Delivery Completed & Payout Credited 🎉',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.green.shade800,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      );
    } else {
      primaryStageButton = const SizedBox.shrink();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        primaryStageButton,
        if (normStatus != 'delivered') ...[
          const SizedBox(height: 10),
          if (GetStorage().read('is_company_driver') == true)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => controller.showCompanyDriverManagerContactDialog(context, booking),
                icon: const Icon(Iconsax.buildings, color: Colors.blue, size: 18),
                label: Text(
                  'Contact Fleet Manager (Help & Issues)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDarkBtn ? Colors.white : Colors.black87),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  side: BorderSide(color: Colors.blue.shade300),
                ),
              ),
            )
          else
            // Prominent Cancel / Release Freight Button (Only for independent/solo drivers)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => controller.showCancelTripConfirmationDialog(context, booking),
                icon: const Icon(Iconsax.close_circle, color: Colors.red, size: 18),
                label: const Text('Cancel / Release Freight', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.red)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  side: BorderSide(color: Colors.red.shade300),
                ),
              ),
            ),
        ],
      ],
    );
  }

  /// Dedicated Fleet Manager dispatch controls inside Trip Details (never shown on Home).
  Widget _buildFleetManagerDispatchControls(
    BuildContext context,
    BookingModel booking,
    String normStatus,
    ActiveJobsController controller, {
    required bool isPickupInRange,
    required bool isDropoffInRange,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final assignedDriver = (booking.driverName ?? '').trim().isNotEmpty
        ? booking.driverName!.trim()
        : 'Assigned Driver';
    final plate = (booking.vehiclePlate ?? '').trim();

    String nextStageKey = 'onTheWayToPickup';
    String nextStageLabel = '1. Arrived at Pickup Location';
    bool truckInGeofence = isPickupInRange;
    if (normStatus == 'onthewaytopickup') {
      nextStageKey = 'inTransit';
      nextStageLabel = '2. Cargo Loaded - Start Trip';
      truckInGeofence = isPickupInRange;
    } else if (normStatus == 'intransit') {
      nextStageKey = 'delivered';
      nextStageLabel = '3. Complete Delivery';
      truckInGeofence = isDropoffInRange;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Driver-owned status guidance banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                truckInGeofence ? Iconsax.location_tick : Iconsax.buildings,
                size: 18,
                color: truckInGeofence ? const Color(0xFF10B981) : AvailColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Driver-Managed Trip Status',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$assignedDriver${plate.isNotEmpty ? " ($plate)" : ""} normally updates milestones on site. Use Dispatch Controls below to reassign, cancel, or override if their phone is offline.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.35,
                        color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Primary Fleet Manager Actions: Reassign + Cancel/Release
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => FleetJobAssignmentSheet.show(
                  context,
                  booking,
                  isReassignment: true,
                ),
                icon: const Icon(Iconsax.refresh_2, size: 17, color: Colors.black),
                label: const Text(
                  'Reassign Crew',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: Colors.black,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AvailColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => controller.showCancelTripConfirmationDialog(context, booking),
                icon: const Icon(Iconsax.close_circle, color: Colors.red, size: 17),
                label: const Text(
                  'Cancel / Release',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: Colors.red,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: BorderSide(color: Colors.red.shade300),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Secondary Audited Manager Status Override Button
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _showManagerStatusOverrideSheet(
              context,
              booking,
              nextStageKey: nextStageKey,
              nextStageLabel: nextStageLabel,
              truckInGeofence: truckInGeofence,
              controller: controller,
            ),
            icon: Icon(
              Iconsax.shield_tick,
              size: 16,
              color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
            ),
            label: Text(
              'Manager Override: $nextStageLabel',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              side: BorderSide(
                color: Colors.amber.withValues(alpha: isDark ? 0.55 : 0.7),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Audited Manager Status Override Sheet (mandatory reason code / note logged to Firestore).
  void _showManagerStatusOverrideSheet(
    BuildContext context,
    BookingModel booking, {
    required String nextStageKey,
    required String nextStageLabel,
    required bool truckInGeofence,
    required ActiveJobsController controller,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final presetReasons = <String>[
      'Driver phone offline / GPS dead zone',
      'Driver phone battery died',
      'Confirmed arrival / handover at gate',
      'Driver forgot to update app',
    ];
    String selectedReason = presetReasons.first;
    final customCtrl = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Iconsax.shield_tick,
                              color: Colors.amber.shade700,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Manager Status Override',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                Text(
                                  'Advance trip to: $nextStageLabel',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (truckInGeofence ? const Color(0xFF10B981) : Colors.orange)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              truckInGeofence ? Iconsax.location_tick : Iconsax.warning_2,
                              size: 16,
                              color: truckInGeofence ? const Color(0xFF10B981) : Colors.orange,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                truckInGeofence
                                    ? 'Assigned truck GPS is verified inside the site geofence.'
                                    : 'Assigned truck GPS is currently outside geofence or offline. This override and reason will be logged for audit.',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: truckInGeofence
                                      ? const Color(0xFF10B981)
                                      : (isDark ? Colors.orange.shade200 : Colors.orange.shade900),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Select Audit Reason',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: presetReasons.map((reason) {
                          final selected = selectedReason == reason;
                          return ChoiceChip(
                            label: Text(reason, style: const TextStyle(fontSize: 11.5)),
                            selected: selected,
                            selectedColor: AvailColors.primary.withValues(alpha: 0.25),
                            onSelected: (_) => setModalState(() => selectedReason = reason),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: customCtrl,
                        maxLength: 200,
                        decoration: InputDecoration(
                          hintText: 'Optional extra note (e.g. gate pass #, call time)...',
                          hintStyle: const TextStyle(fontSize: 12),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: isSubmitting ? null : () => Navigator.of(sheetCtx).pop(),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              onPressed: isSubmitting
                                  ? null
                                  : () async {
                                      final extra = customCtrl.text.trim();
                                      final combinedReason = extra.isNotEmpty
                                          ? '$selectedReason — $extra'
                                          : selectedReason;
                                      setModalState(() => isSubmitting = true);
                                      final ok = await controller.updateJobStageAsManagerOverride(
                                        booking,
                                        nextStageKey,
                                        reason: combinedReason,
                                      );
                                      if (sheetCtx.mounted) {
                                        if (ok) {
                                          Navigator.of(sheetCtx).pop();
                                        } else {
                                          setModalState(() => isSubmitting = false);
                                        }
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: nextStageKey == 'delivered'
                                    ? const Color(0xFF10B981)
                                    : AvailColors.primary,
                                foregroundColor:
                                    nextStageKey == 'delivered' ? Colors.white : Colors.black,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 0,
                              ),
                              child: isSubmitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Text(
                                      nextStageKey == 'delivered'
                                          ? 'Confirm Delivery Override'
                                          : 'Confirm Override',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Proof of Delivery (POD) Cargo Handover & Waybill Sheet
  void showDeliveryConfirmationSheet(BuildContext context, BookingModel booking, ActiveJobsController controller) {
    final darkMode = AvailHelperFunctions.isDarkMode(context);
    final gross = booking.price;
    final commissionPercent = booking.platformCommissionPercent ?? 15.0;
    final commission = booking.platformFee ?? (gross * (commissionPercent / 100.0));
    final netPayout = booking.driverPayout ?? (gross - commission);
    final feeRate = commissionPercent / 100.0;

    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: darkMode ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(color: darkMode ? const Color(0xFF334155) : Colors.grey.shade400, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: darkMode ? Colors.green.withValues(alpha: 0.2) : Colors.green.shade100,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Proof of Delivery & Handover', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        Text('Confirm receiver handover at dropoff destination', style: TextStyle(fontSize: 12, color: darkMode ? Colors.grey.shade400 : Colors.grey.shade600)),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Receiver Details
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: darkMode ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: darkMode ? const Color(0xFF334155) : Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Iconsax.user, size: 16, color: AvailColors.primary),
                        const SizedBox(width: 8),
                        Text('Receiver: ${booking.receiverName.isNotEmpty ? booking.receiverName : "Recipient"}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                      ],
                    ),
                    if (booking.receiverPhone.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Iconsax.call, size: 16, color: Colors.green),
                          const SizedBox(width: 8),
                          Text('Phone: ${booking.receiverPhone}', style: TextStyle(fontSize: 12, color: darkMode ? Colors.white : Colors.black87)),
                        ],
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Iconsax.location, size: 16, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            booking.dropoffAddress,
                            style: TextStyle(fontSize: 12, color: darkMode ? Colors.grey.shade300 : Colors.grey.shade700),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Financial Payout Summary
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: darkMode ? Colors.green.withValues(alpha: 0.12) : Colors.green.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: darkMode ? Colors.green.withValues(alpha: 0.35) : Colors.green.shade200),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Gross Freight Fare', style: TextStyle(fontSize: 12, color: darkMode ? Colors.grey.shade200 : Colors.black87)),
                        Text(AvailFormatter.formatCurrency(gross), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Platform Fee (${(feeRate * 100).toStringAsFixed(0)}%)',
                          style: TextStyle(fontSize: 12, color: darkMode ? Colors.grey.shade400 : Colors.black54),
                        ),
                        Text(
                          '- ${AvailFormatter.formatCurrency(commission)}',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: darkMode ? Colors.red.shade300 : Colors.red.shade700),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Net Driver Payout',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: darkMode ? Colors.white : Colors.black87),
                        ),
                        Text(AvailFormatter.formatCurrency(netPayout), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.green)),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    // Capture root navigator before closing the bottom sheet so dialog dismissal
                    // is immune to GetX snackbar / overlay stack ordering bugs.
                    final rootNavigator = Navigator.of(context, rootNavigator: true);

                    // Dismiss the bottom sheet cleanly
                    if (Get.isBottomSheetOpen == true) {
                      Get.back();
                    } else if (rootNavigator.canPop()) {
                      rootNavigator.pop();
                    }

                    BuildContext? loaderDialogContext;
                    var isLoaderClosed = false;

                    void closeLoaderDialog() {
                      if (isLoaderClosed) return;
                      isLoaderClosed = true;
                      try {
                        if (loaderDialogContext != null && loaderDialogContext!.mounted) {
                          Navigator.of(loaderDialogContext!, rootNavigator: true).pop();
                        } else if (rootNavigator.canPop()) {
                          rootNavigator.pop();
                        }
                      } catch (_) {
                        if (Get.isDialogOpen == true) {
                          Get.back();
                        }
                      }
                    }

                    // Show non-dismissible settlement loader using standard Flutter showDialog
                    showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      useRootNavigator: true,
                      builder: (dialogCtx) {
                        loaderDialogContext = dialogCtx;
                        return PopScope(
                          canPop: false,
                          child: Center(
                            child: Card(
                              color: darkMode ? const Color(0xFF1E293B) : Colors.white,
                              child: Padding(
                                padding: const EdgeInsets.all(24.0),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CircularProgressIndicator(color: Colors.green),
                                    const SizedBox(height: 16),
                                    Text(
                                      'Settling trip & completing delivery...',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: darkMode ? Colors.white : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );

                    bool deliveryCompleted = false;
                    try {
                      // Do NOT mutate booking.status before updateJobStage so sequential
                      // transition & geofence checks run against the true current status.
                      deliveryCompleted = await controller.updateJobStage(
                        booking,
                        'delivered',
                        showSnackbar: false,
                      );
                    } catch (e) {
                      debugPrint('[DELIVERY SHEET] Unexpected error during delivery completion: $e');
                      deliveryCompleted = false;
                    } finally {
                      // ALWAYS dismiss the loader BEFORE showing any snackbar or receipt dialog
                      closeLoaderDialog();
                    }

                    if (deliveryCompleted) {
                      widget.booking.status = 'delivered';
                      booking.status = 'delivered';

                      Get.snackbar(
                        'Status Updated',
                        'Trip completed & delivered successfully! 🎉',
                        snackPosition: SnackPosition.BOTTOM,
                        backgroundColor: Colors.green,
                        colorText: Colors.white,
                        duration: const Duration(seconds: 3),
                      );

                      if (context.mounted) {
                        _showOfficialReceiptDialog(context, booking);
                      }
                    } else {
                      Get.snackbar(
                        'Delivery Not Completed',
                        'Could not complete delivery. Please verify you are at the dropoff location with an active connection and try again.',
                        snackPosition: SnackPosition.BOTTOM,
                        backgroundColor: Colors.red.shade900,
                        colorText: Colors.white,
                        duration: const Duration(seconds: 4),
                      );
                    }
                  },
                  icon: const Icon(Icons.check_circle, color: Colors.white, size: 20),
                  label: const Text('Confirm Cargo Handover & Complete Delivery 🎉', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      isScrollControlled: true,
    );
  }

  void _showTripSupportSheet(BuildContext context, BookingModel booking, String shortId) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final supportRepo = SupportConfigRepository.instance;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Obx(() {
        final cfg = supportRepo.supportConfig.value;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF334155) : Colors.grey[300],
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Iconsax.support, color: AvailColors.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Trip Support & SOS (#$shortId)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
              if (cfg.disputeNotice.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AvailColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AvailColors.primary.withValues(alpha: 0.25)),
                  ),
                  child: Text(
                    cfg.disputeNotice,
                    style: TextStyle(fontSize: 12, height: 1.4, color: isDark ? Colors.grey.shade300 : Colors.grey[800]),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    supportRepo.callEmergency();
                  },
                  icon: const Icon(Iconsax.warning_2, color: Colors.white, size: 18),
                  label: Text(
                    'Call Emergency Line (${cfg.emergencyNumber})',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    supportRepo.callSupport();
                  },
                  icon: const Icon(Iconsax.call, color: Colors.white, size: 18),
                  label: Text(
                    'Call Dispatch Support (${cfg.supportPhone})',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    supportRepo.emailSupport(
                      subject: 'Trip Support / Dispute - #$shortId',
                      body:
                          'Trip Ref: #$shortId\nStatus: ${booking.status}\nRoute: ${booking.pickupAddress} -> ${booking.dropoffAddress}\n\nIssue Details:\n',
                    );
                  },
                  icon: const Icon(Iconsax.sms, size: 18),
                  label: Text('Email Operations (${cfg.supportEmail})'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Get.toNamed(AvailRoutes.helpSupport);
                  },
                  icon: const Icon(Iconsax.ticket, size: 16),
                  label: const Text('Open Full Driver Support Center'),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class StableActiveJobMap extends StatefulWidget {
  final LatLng initialTarget;
  final ActiveJobsController controller;

  const StableActiveJobMap({
    super.key,
    required this.initialTarget,
    required this.controller,
  });

  @override
  State<StableActiveJobMap> createState() => _StableActiveJobMapState();
}

class _StableActiveJobMapState extends State<StableActiveJobMap> {
  late final CameraPosition _initialCameraPosition;

  @override
  void initState() {
    super.initState();
    _initialCameraPosition = CameraPosition(target: widget.initialTarget, zoom: 13);
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Obx(() {
      final currentMarkers = widget.controller.detailMarkers.toSet();
      final currentPolylines = widget.controller.detailPolylines.toSet();
      final trafficOn = widget.controller.isTrafficEnabled.value;

      return GoogleMapsGate(
        builder: (_) => GoogleMap(
          initialCameraPosition: _initialCameraPosition,
          style: isDark ? AvailMapStyles.darkMapStyle : null,
          markers: currentMarkers,
          polylines: currentPolylines,
          trafficEnabled: trafficOn,
          onMapCreated: (mapCtrl) {
            widget.controller.detailMapController = mapCtrl;
          },
          onCameraMove: (CameraPosition pos) {
            widget.controller.currentZoomLevel.value = pos.zoom;
          },
          onCameraMoveStarted: () {
            widget.controller.isCameraLockedToDriver.value = false;
          },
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
