import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/sizes.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../personalization/controllers/localization_controller.dart';
import '../../controllers/active_jobs_controller.dart';
import '../../models/booking_model.dart';
import '../chat/trip_chat_screen.dart';
import 'active_job_detail_screen.dart';

class ActiveJobsScreen extends StatelessWidget {
  const ActiveJobsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(ActiveJobsController());
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    final isDesktop = SiteLayout.isDesktop(context);
    final canPop = Navigator.of(context).canPop();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.fetchActiveJobs();
    });

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
        drawer: isDesktop && canPop ? const WebDrawer() : null,
        appBar: isDesktop && !canPop
            ? null
            : AppBar(
                title: Text(
                  isCompanyDriver ? 'My Assigned Tasks' : 'Manage Jobs & Tasks',
                  style: TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.w900, fontSize: 18),
                ),
                backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black),
                elevation: 0.5,
                actions: [
                  const NotificationBellIcon(),
                  if (isCompanyDriver) ...[
                    IconButton(
                      icon: const Icon(Iconsax.logout, color: Colors.red, size: 20),
                      tooltip: 'Log Out',
                      onPressed: () => _showLogoutDialog(context),
                    ),
                    const SizedBox(width: 4),
                  ],
                ],
              ),
        body: ResponsiveContentContainer(
          maxWidth: 1100,
          child: RefreshIndicator(
          color: AvailColors.primary,
          onRefresh: () async {
            controller.fetchActiveJobs();
            await Future.delayed(const Duration(milliseconds: 600));
          },
          child: Obx(() {
            if (controller.isLoading.value &&
                controller.activeBookings.isEmpty &&
                controller.completedBookings.isEmpty &&
                controller.cancelledBookings.isEmpty) {
              return const Center(child: CircularProgressIndicator(color: AvailColors.primary));
            }

            final activeCount = controller.activeBookings.length;
            final completedCount = controller.completedBookings.length;
            final cancelledCount = controller.cancelledBookings.length;

            return Column(
              children: [
                // 1. Freight Overview Summary Header Bar
                _buildSummaryStatsHeader(context, controller, activeCount, completedCount),

                // 2. Structured 3-Tab Selector Bar
                Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF0F172A)
                        : Colors.white,
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFE2E8F0),
                        width: 1,
                      ),
                    ),
                  ),
                  child: TabBar(
                    labelColor: AvailColors.primary,
                    unselectedLabelColor: Theme.of(context).brightness == Brightness.dark
                        ? Colors.grey.shade400
                        : const Color(0xFF64748B),
                    indicatorColor: AvailColors.primary,
                    indicatorWeight: 3,
                    labelStyle: const TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w500,
                      fontSize: 12.5,
                    ),
                    tabs: [
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Active'),
                            if (activeCount > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16A34A),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$activeCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Completed'),
                            if (completedCount > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AvailColors.primary.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$completedCount',
                                  style: const TextStyle(
                                    color: AvailColors.primary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('Cancelled'),
                            if (cancelledCount > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.red.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '$cancelledCount',
                                  style: TextStyle(
                                    color: Colors.red.shade700,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Tab Views with Structured Job Cards
                Expanded(
                  child: TabBarView(
                    children: [
                      // Tab 1: Active Tasks
                      _buildBookingsListView(
                        context,
                        controller.activeBookings,
                        isCompanyDriver ? 'No assigned tasks yet.' : 'No active freight tasks in progress.',
                        isCompanyDriver
                            ? 'Your company fleet manager has not dispatched a delivery task to your truck yet.'
                            : 'Go online on the Driver Dashboard map to accept available jobs.',
                        Iconsax.truck_fast,
                      ),
                      // Tab 2: Completed Trips
                      _buildBookingsListView(
                        context,
                        controller.completedBookings,
                        'No completed trips recorded yet.',
                        'Finished freight shipments and waybill receipts will be archived here.',
                        Iconsax.verify,
                      ),
                      // Tab 3: Cancelled / Released Trips
                      _buildBookingsListView(
                        context,
                        controller.cancelledBookings,
                        'No cancelled or released freight tasks.',
                        'Released jobs return back to the available map pool.',
                        Iconsax.close_circle,
                      ),
                    ],
                  ),
                ),
              ],
            );
          }),
        ),
        ),
      ),
    );
  }

  /// Top Summary Header Card
  Widget _buildSummaryStatsHeader(BuildContext context, ActiveJobsController controller, int activeCount, int completedCount) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildHeaderMiniStat(
              context: context,
              icon: Iconsax.truck_fast,
              iconColor: activeCount > 0 ? const Color(0xFF16A34A) : Colors.grey,
              label: 'ACTIVE DISPATCH',
              value: '$activeCount Job${activeCount == 1 ? "" : "s"}',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildHeaderMiniStat(
              context: context,
              icon: Iconsax.verify,
              iconColor: const Color(0xFF0284C7),
              label: 'DELIVERED TRIPS',
              value: '$completedCount Completed',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderMiniStat({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 9.5,
                    fontFamily: 'Poppins',
                    color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    fontFamily: 'Poppins',
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingsListView(
    BuildContext context,
    List<BookingModel> bookings,
    String emptyTitle,
    String emptySubtitle,
    IconData emptyIcon,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (bookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03), blurRadius: 10, offset: const Offset(0, 4)),
                  ],
                ),
                child: Icon(emptyIcon, size: 40, color: isDark ? Colors.grey.shade400 : Colors.grey.shade400),
              ),
              const SizedBox(height: 16),
              Text(emptyTitle, style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(
                emptySubtitle,
                style: TextStyle(color: isDark ? Colors.grey.shade400 : Colors.grey.shade600, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        if (!isWide) {
          return ListView.builder(
            padding: const EdgeInsets.all(AvailSizes.defaultspace),
            itemCount: bookings.length,
            itemBuilder: (context, index) {
              return _buildStructuredTaskCard(context, bookings[index]);
            },
          );
        }

        final rowCount = (bookings.length / 2).ceil();
        return ListView.builder(
          padding: const EdgeInsets.all(AvailSizes.defaultspace),
          itemCount: rowCount,
          itemBuilder: (context, rowIndex) {
            final firstIndex = rowIndex * 2;
            final secondIndex = firstIndex + 1;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildStructuredTaskCard(context, bookings[firstIndex])),
                const SizedBox(width: 14),
                Expanded(
                  child: secondIndex < bookings.length
                      ? _buildStructuredTaskCard(context, bookings[secondIndex])
                      : const SizedBox.shrink(),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Enterprise Freight Job Card with Route Timeline Component
  Widget _buildStructuredTaskCard(BuildContext context, BookingModel booking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _getStatusColor(booking.status);
    final statusLabel = _getStatusLabel(booking.status);
    final displayId = booking.bookingId.isNotEmpty
        ? booking.bookingId
        : (booking.id.length > 8 ? booking.id.substring(0, 8).toUpperCase() : booking.id.toUpperCase());
    final isCash = (booking.paymentMethod ?? '').toLowerCase().contains('cash');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => Get.to(() => ActiveJobDetailScreen(booking: booking)),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. TOP BAR: Manifest ID + Vehicle Badge + Status Tag
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF334155) : Colors.grey.shade300,
                                ),
                              ),
                              child: Text(
                                '#$displayId',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10.5,
                                  fontFamily: 'Poppins',
                                  color: isDark ? Colors.white70 : Colors.black87,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AvailColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                booking.truckType.isNotEmpty ? booking.truckType.toUpperCase() : 'FREIGHT',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AvailColors.primary,
                                  fontSize: 10,
                                  fontFamily: 'Poppins',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 10.5,
                              fontFamily: 'Poppins',
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // 2. FINANCIAL FARE & PAYMENT METHOD STRIP
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Obx(() {
                      final loc = LocalizationController.instance;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${loc.selectedCurrencySymbol.value} ',
                            style: const TextStyle(
                              fontFamily: 'Poppins',
                              fontFamilyFallback: ['Roboto', 'sans-serif'],
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                          Text(
                            AvailFormatter.formatConvertedAmount(booking.price),
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontWeight: FontWeight.w800,
                              fontSize: 22,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      );
                    }),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isCash
                            ? (isDark ? Colors.orange.withValues(alpha: 0.16) : Colors.orange.shade50)
                            : (isDark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isCash ? '💵 CASH ON DELIVERY' : '💳 ONLINE PAID',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 9,
                          color: isCash
                              ? (isDark ? Colors.orange.shade200 : Colors.orange.shade900)
                              : (isDark ? Colors.blue.shade200 : Colors.blue.shade900),
                        ),
                      ),
                    ),
                  ],
                ),

                // Fleet Truck & Assigned Driver Strip (If corporate fleet booking)
                if (booking.vehiclePlate != null && booking.vehiclePlate!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFF0F172A).withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark ? const Color(0xFF334155) : const Color(0xFF0F172A).withValues(alpha: 0.1),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Iconsax.truck_fast, size: 14, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                        const SizedBox(width: 6),
                        Text(
                          'Truck: ${booking.vehiclePlate}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        if (booking.driverName != null && booking.driverName!.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text('•', style: TextStyle(color: isDark ? Colors.grey.shade600 : Colors.grey.shade400)),
                          const SizedBox(width: 8),
                          const Icon(Iconsax.user, size: 13, color: Colors.blue),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              booking.driverName!,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                                color: isDark ? Colors.blue.shade300 : Colors.blue,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // 3. ROUTE TIMELINE BOX (Separate Origin -> Distance -> Destination)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    children: [
                      // Pickup Origin Node (A)
                      Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF10B981), Color(0xFF047857)],
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Center(
                              child: Text('A', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900, fontFamily: 'Poppins')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'PICKUP ORIGIN',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    color: Color(0xFF10B981),
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Poppins',
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                Text(
                                  booking.pickupAddress.isNotEmpty ? booking.pickupAddress : 'Pickup Location',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    fontFamily: 'Poppins',
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      // Connector Line with Distance Pill
                      Padding(
                        padding: const EdgeInsets.only(left: 10, top: 4, bottom: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 2,
                              height: 20,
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
                            const SizedBox(width: 14),
                            if (booking.distance > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isDark ? const Color(0xFF334155) : Colors.grey.shade300,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Iconsax.routing, size: 10, color: AvailColors.primary),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${booking.distance.toStringAsFixed(1)} km route',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontFamily: 'Poppins',
                                        color: isDark ? Colors.grey.shade300 : Colors.grey.shade800,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),

                      // Dropoff Destination Node (B)
                      Row(
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Center(
                              child: Text('B', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900, fontFamily: 'Poppins')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'DROPOFF DESTINATION',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    color: Color(0xFFEF4444),
                                    fontWeight: FontWeight.w800,
                                    fontFamily: 'Poppins',
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                Text(
                                  booking.dropoffAddress.isNotEmpty ? booking.dropoffAddress : 'Dropoff Location',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                    fontFamily: 'Poppins',
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // 4. CARGO SPECIFICATIONS & ACTION FOOTER
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (booking.weight > 0) ...[
                          Icon(Iconsax.weight, size: 14, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                          const SizedBox(width: 4),
                          Text(
                            '${booking.weight.toStringAsFixed(1)} Tons',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                          ),
                          const SizedBox(width: 12),
                        ],
                        if (booking.cargoType.isNotEmpty) ...[
                          Icon(Iconsax.box, size: 14, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                          const SizedBox(width: 4),
                          Text(
                            booking.cargoType,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade300 : Colors.grey.shade800),
                          ),
                        ],
                      ],
                    ),
                    Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            InkWell(
                              onTap: () =>
                                  Get.to(() => TripChatScreen(booking: booking)),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AvailColors.primary
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: AvailColors.primary
                                          .withValues(alpha: 0.45)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Iconsax.messages_2,
                                        size: 13, color: AvailColors.primary),
                                    SizedBox(width: 5),
                                    Text(
                                      'Trip Chat',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: AvailColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              right: -5,
                              top: -5,
                              child:
                                  UnreadChatBadge(booking: booking, compact: true),
                            ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'View Details',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AvailColors.primary),
                        ),
                        const SizedBox(width: 4),
                        Icon(Iconsax.arrow_right_3, size: 14, color: AvailColors.primary),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase().trim()) {
      case 'confirmed':
        return const Color(0xFF8B5CF6);
      case 'onthewaytopickup':
        return const Color(0xFF3B82F6);
      case 'pickedup':
      case 'intransit':
        return const Color(0xFF10B981);
      case 'delivered':
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _getStatusLabel(String status) {
    switch (status.toLowerCase().trim()) {
      case 'confirmed':
        return 'ASSIGNED';
      case 'onthewaytopickup':
        return 'EN ROUTE PICKUP';
      case 'pickedup':
      case 'intransit':
        return 'IN TRANSIT';
      case 'delivered':
      case 'completed':
        return 'DELIVERED';
      case 'cancelled':
        return 'CANCELLED';
      default:
        return status.toUpperCase();
    }
  }

  void _showLogoutDialog(BuildContext context) {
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
