import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:cached_network_image/cached_network_image.dart';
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

class ActiveJobsScreen extends StatefulWidget {
  const ActiveJobsScreen({super.key});

  @override
  State<ActiveJobsScreen> createState() => _ActiveJobsScreenState();
}

class _ActiveJobsScreenState extends State<ActiveJobsScreen>
    with SingleTickerProviderStateMixin {
  late final ActiveJobsController _controller;
  late final TabController _tabController;
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller = Get.isRegistered<ActiveJobsController>()
        ? Get.find<ActiveJobsController>()
        : Get.put(ActiveJobsController());
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_handleTabChange);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.ensureSubscribed();
    });
  }

  void _handleTabChange() {
    if (!mounted) return;
    if (_selectedTabIndex != _tabController.index) {
      setState(() {
        _selectedTabIndex = _tabController.index;
      });
    }
  }

  void _jumpToTab(int index) {
    if (index < 0 || index >= _tabController.length) return;
    if (_tabController.index != index) {
      _tabController.animateTo(index);
    }
  }

  Future<void> _handleRefresh() async {
    _controller.fetchActiveJobs(forceRefresh: true);
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCompanyDriver = GetStorage().read('is_company_driver') == true;
    final isDesktop = SiteLayout.isDesktop(context);
    final canPop = Navigator.of(context).canPop();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      drawer: isDesktop && canPop ? const WebDrawer() : null,
      appBar: isDesktop && !canPop
          ? null
          : AppBar(
              title: Text(
                isCompanyDriver ? 'My Assigned Tasks' : 'Manage Jobs & Tasks',
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                ),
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
        child: Obx(() {
          // Strict defensive per-tab invariants (guarantees zero cross-tab bleed)
          final activeJobs = _controller.activeBookings
              .where((b) => b.isActiveStatus)
              .toList(growable: false);
          final completedJobs = _controller.completedBookings
              .where((b) => b.isCompletedStatus)
              .toList(growable: false);
          final cancelledJobs = _controller.cancelledBookings
              .where((b) => b.isCancelledStatus)
              .toList(growable: false);

          if (_controller.isLoading.value &&
              activeJobs.isEmpty &&
              completedJobs.isEmpty &&
              cancelledJobs.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: AvailColors.primary),
            );
          }

          final activeCount = activeJobs.length;
          final completedCount = completedJobs.length;
          final cancelledCount = cancelledJobs.length;

          return Column(
            children: [
              // 1. Tappable Freight Overview Summary Header Bar
              _buildSummaryStatsHeader(
                context,
                activeCount: activeCount,
                completedCount: completedCount,
                cancelledCount: cancelledCount,
              ),

              // 2. Structured 3-Tab Status Selector Bar
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE2E8F0),
                      width: 1,
                    ),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: _getTabAccentColor(_selectedTabIndex),
                  unselectedLabelColor: isDark
                      ? Colors.grey.shade400
                      : const Color(0xFF64748B),
                  indicatorColor: _getTabAccentColor(_selectedTabIndex),
                  indicatorWeight: 3,
                  dividerColor: Colors.transparent,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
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
                    _buildStatusTab(
                      label: 'Active',
                      count: activeCount,
                      isSelected: _selectedTabIndex == 0,
                      activeBg: const Color(0xFF16A34A),
                      activeFg: Colors.white,
                      idleBg: const Color(0xFF16A34A).withValues(alpha: 0.14),
                      idleFg: isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
                    ),
                    _buildStatusTab(
                      label: 'Completed',
                      count: completedCount,
                      isSelected: _selectedTabIndex == 1,
                      activeBg: const Color(0xFF0284C7),
                      activeFg: Colors.white,
                      idleBg: const Color(0xFF0284C7).withValues(alpha: 0.14),
                      idleFg: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                    ),
                    _buildStatusTab(
                      label: 'Cancelled',
                      count: cancelledCount,
                      isSelected: _selectedTabIndex == 2,
                      activeBg: const Color(0xFFDC2626),
                      activeFg: Colors.white,
                      idleBg: Colors.red.withValues(alpha: 0.12),
                      idleFg: isDark ? const Color(0xFFF87171) : Colors.red.shade700,
                    ),
                  ],
                ),
              ),

              // 3. Strictly Isolated Tab Views with Structured Job Cards
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 1: Active Tasks (Strictly ongoing dispatched trips only)
                    _buildBookingsListView(
                      context,
                      tabKey: 'active',
                      bookings: activeJobs,
                      emptyTitle: isCompanyDriver
                          ? 'No assigned tasks yet.'
                          : 'No active freight tasks in progress.',
                      emptySubtitle: isCompanyDriver
                          ? 'Your company fleet manager has not dispatched a delivery task to your truck yet.'
                          : 'Go online on the Driver Dashboard map to accept available jobs.',
                      emptyIcon: Iconsax.truck_fast,
                    ),
                    // Tab 2: Completed Trips
                    _buildBookingsListView(
                      context,
                      tabKey: 'completed',
                      bookings: completedJobs,
                      emptyTitle: 'No completed trips recorded yet.',
                      emptySubtitle:
                          'Finished freight shipments and waybill receipts will be archived here.',
                      emptyIcon: Iconsax.verify,
                    ),
                    // Tab 3: Cancelled / Released Trips
                    _buildBookingsListView(
                      context,
                      tabKey: 'cancelled',
                      bookings: cancelledJobs,
                      emptyTitle: 'No cancelled or released freight tasks.',
                      emptySubtitle:
                          'Released jobs return back to the available map pool.',
                      emptyIcon: Iconsax.close_circle,
                    ),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Color _getTabAccentColor(int tabIndex) {
    switch (tabIndex) {
      case 0:
        return const Color(0xFF16A34A);
      case 1:
        return const Color(0xFF0284C7);
      case 2:
        return const Color(0xFFDC2626);
      default:
        return AvailColors.primary;
    }
  }

  Tab _buildStatusTab({
    required String label,
    required int count,
    required bool isSelected,
    required Color activeBg,
    required Color activeFg,
    required Color idleBg,
    required Color idleFg,
  }) {
    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (count > 0) ...[
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
              decoration: BoxDecoration(
                color: isSelected ? activeBg : idleBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: isSelected ? activeFg : idleFg,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Poppins',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Top Summary Header Card (Tappable to switch directly to each job status tab)
  Widget _buildSummaryStatsHeader(
    BuildContext context, {
    required int activeCount,
    required int completedCount,
    required int cancelledCount,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              accentColor: const Color(0xFF16A34A),
              label: 'ACTIVE',
              value: '$activeCount Job${activeCount == 1 ? "" : "s"}',
              isSelected: _selectedTabIndex == 0,
              onTap: () => _jumpToTab(0),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildHeaderMiniStat(
              context: context,
              icon: Iconsax.verify,
              iconColor: const Color(0xFF0284C7),
              accentColor: const Color(0xFF0284C7),
              label: 'DELIVERED',
              value: '$completedCount Trip${completedCount == 1 ? "" : "s"}',
              isSelected: _selectedTabIndex == 1,
              onTap: () => _jumpToTab(1),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildHeaderMiniStat(
              context: context,
              icon: Iconsax.close_circle,
              iconColor: cancelledCount > 0 ? const Color(0xFFDC2626) : Colors.grey,
              accentColor: const Color(0xFFDC2626),
              label: 'CANCELLED',
              value: '$cancelledCount',
              isSelected: _selectedTabIndex == 2,
              onTap: () => _jumpToTab(2),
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
    required Color accentColor,
    required String label,
    required String value,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha: isDark ? 0.14 : 0.08)
                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? accentColor.withValues(alpha: 0.55)
                  : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6.5),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: iconColor, size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 9,
                        fontFamily: 'Poppins',
                        color: isSelected
                            ? accentColor
                            : (isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
                        letterSpacing: 0.4,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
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
        ),
      ),
    );
  }

  Widget _buildBookingsListView(
    BuildContext context, {
    required String tabKey,
    required List<BookingModel> bookings,
    required String emptyTitle,
    required String emptySubtitle,
    required IconData emptyIcon,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (bookings.isEmpty) {
      return RefreshIndicator(
        color: AvailColors.primary,
        onRefresh: _handleRefresh,
        child: ListView(
          key: PageStorageKey('tasks_tab_${tabKey}_empty'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 72),
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF334155) : Colors.grey.shade200,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(emptyIcon, size: 40, color: Colors.grey.shade400),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    emptyTitle,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    emptySubtitle,
                    style: TextStyle(
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                      fontSize: 12,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AvailColors.primary,
      onRefresh: _handleRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          if (!isWide) {
            return ListView.builder(
              key: PageStorageKey('tasks_tab_$tabKey'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AvailSizes.defaultspace),
              itemCount: bookings.length,
              itemBuilder: (context, index) {
                final booking = bookings[index];
                return KeyedSubtree(
                  key: ValueKey('${tabKey}_${booking.id}'),
                  child: _buildStructuredTaskCard(context, booking),
                );
              },
            );
          }

          final rowCount = (bookings.length / 2).ceil();
          return ListView.builder(
            key: PageStorageKey('tasks_tab_${tabKey}_wide'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AvailSizes.defaultspace),
            itemCount: rowCount,
            itemBuilder: (context, rowIndex) {
              final firstIndex = rowIndex * 2;
              final secondIndex = firstIndex + 1;
              final firstBooking = bookings[firstIndex];
              final secondBooking =
                  secondIndex < bookings.length ? bookings[secondIndex] : null;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: KeyedSubtree(
                      key: ValueKey('${tabKey}_${firstBooking.id}'),
                      child: _buildStructuredTaskCard(context, firstBooking),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: secondBooking != null
                        ? KeyedSubtree(
                            key: ValueKey('${tabKey}_${secondBooking.id}'),
                            child: _buildStructuredTaskCard(context, secondBooking),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// Enterprise Freight Job Card with Route Timeline Component
  Widget _buildStructuredTaskCard(BuildContext context, BookingModel booking) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _getStatusColor(booking);
    final statusLabel = _getStatusLabel(booking);

    String rawDisplayId = booking.bookingId.trim();
    if (rawDisplayId.isEmpty) {
      if (booking.id.startsWith('cx_')) {
        final parts = booking.id.split('_');
        rawDisplayId = parts.length > 1 ? parts[1] : booking.id;
      } else {
        rawDisplayId = booking.id;
      }
    }
    final displayId = rawDisplayId.length > 10 && !rawDisplayId.contains('-')
        ? rawDisplayId.substring(0, 8).toUpperCase()
        : rawDisplayId.toUpperCase();
    final isPaidOnline = booking.isPaidOnline;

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
                    Builder(
                      builder: (_) {
                        final Color badgeBg;
                        final Color badgeFg;
                        final String badgeText;
                        if (isPaidOnline) {
                          badgeBg = isDark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50;
                          badgeFg = isDark ? Colors.blue.shade200 : Colors.blue.shade900;
                          badgeText = '💳 ONLINE PAID';
                        } else if (booking.isPaidCash) {
                          badgeBg = isDark ? Colors.teal.withValues(alpha: 0.18) : Colors.teal.shade50;
                          badgeFg = isDark ? Colors.teal.shade200 : Colors.teal.shade900;
                          badgeText = '💵 PAID IN CASH ✓';
                        } else if (booking.isCashPendingConfirmation) {
                          badgeBg = isDark ? Colors.amber.withValues(alpha: 0.18) : Colors.amber.shade50;
                          badgeFg = isDark ? Colors.amber.shade200 : Colors.amber.shade900;
                          badgeText = '💵 CASH PENDING';
                        } else if (booking.isCashDisputed) {
                          badgeBg = isDark ? Colors.red.withValues(alpha: 0.18) : Colors.red.shade50;
                          badgeFg = isDark ? Colors.red.shade200 : Colors.red.shade900;
                          badgeText = '⚠️ CASH DISPUTED';
                        } else {
                          badgeBg = isDark ? Colors.orange.withValues(alpha: 0.16) : Colors.orange.shade50;
                          badgeFg = isDark ? Colors.orange.shade200 : Colors.orange.shade900;
                          badgeText = '💵 CASH ON DELIVERY';
                        }
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badgeText,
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
                          if (booking.driverImage != null &&
                              booking.driverImage!.trim().isNotEmpty &&
                              booking.driverImage!.trim().startsWith('http')) ...[
                            ClipOval(
                              child: CachedNetworkImage(
                                imageUrl: booking.driverImage!.trim(),
                                width: 15,
                                height: 15,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) =>
                                    const Icon(Iconsax.user, size: 13, color: Colors.blue),
                              ),
                            ),
                          ] else ...[
                            const Icon(Iconsax.user, size: 13, color: Colors.blue),
                          ],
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
                        if (booking.isChatActive) ...[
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
                        ],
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

  Color _getStatusColor(BookingModel booking) {
    if (booking.isCancelledStatus) return const Color(0xFFDC2626);
    if (booking.isCompletedStatus) return const Color(0xFF16A34A);

    switch (booking.normalizedStatus) {
      case 'confirmed':
      case 'accepted':
      case 'assigned':
      case 'dispatched':
        return const Color(0xFF8B5CF6);
      case 'onthewaytopickup':
      case 'enroute':
      case 'enroutepickup':
      case 'arrivedpickup':
      case 'arrivedatpickup':
      case 'arrived':
      case 'loading':
        return const Color(0xFF3B82F6);
      case 'pickedup':
      case 'loaded':
      case 'intransit':
      case 'inprogress':
      case 'started':
      case 'arriveddropoff':
      case 'unloading':
        return const Color(0xFF10B981);
      default:
        return Colors.orange;
    }
  }

  String _getStatusLabel(BookingModel booking) {
    if (booking.isCancelledStatus) return 'CANCELLED';
    if (booking.isCompletedStatus) return 'DELIVERED';

    switch (booking.normalizedStatus) {
      case 'confirmed':
      case 'accepted':
      case 'assigned':
      case 'dispatched':
        return 'ASSIGNED';
      case 'onthewaytopickup':
      case 'enroute':
      case 'enroutepickup':
        return 'EN ROUTE PICKUP';
      case 'arrivedpickup':
      case 'arrivedatpickup':
      case 'arrived':
      case 'loading':
        return 'AT PICKUP';
      case 'pickedup':
      case 'loaded':
      case 'intransit':
      case 'inprogress':
      case 'started':
        return 'IN TRANSIT';
      case 'arriveddropoff':
      case 'unloading':
        return 'AT DROPOFF';
      default:
        return booking.status.toUpperCase();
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
