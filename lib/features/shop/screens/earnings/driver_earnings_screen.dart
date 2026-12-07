import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/appBar/appbar.dart';
import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/constants/sizes.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../../utils/helpers/helper_functions.dart';
import '../../../personalization/controllers/localization_controller.dart';
import '../../../personalization/controllers/payment_controller.dart';
import '../../controllers/driver_earnings_controller.dart';
import '../../models/payment_details_model.dart';
import '../../models/booking_model.dart';
import '../../utils/receipt_generator.dart';
import '../active_jobs/active_job_detail_screen.dart';

class DriverEarningsScreen extends StatelessWidget {
  const DriverEarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<DriverEarningsController>()
        ? Get.find<DriverEarningsController>()
        : Get.put(DriverEarningsController(), permanent: true);
    final isDesktop = SiteLayout.isDesktop(context);
    final canPop = Navigator.of(context).canPop();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: isDark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
        drawer: isDesktop && canPop ? const WebDrawer() : null,
        appBar: isDesktop && !canPop
            ? null
            : AvailAppbar(
                showBackArrow: canPop,
                backArrowColor: isDark ? Colors.white : Colors.black87,
                title: Text(
                  'Earnings & Wallet',
                  style: TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.bold, fontSize: 20),
                ),
          showBackgroundColor: false,
          actions: [
            Obx(() {
              final loc = LocalizationController.instance;
              return InkWell(
                onTap: () => loc.showCurrencyPicker(context),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: AvailColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AvailColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        loc.selectedCurrencySymbol.value,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        loc.selectedCurrency.value,
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? Colors.white : Colors.black87),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.arrow_drop_down, size: 16, color: isDark ? Colors.white : Colors.black87),
                    ],
                  ),
                ),
              );
            }),
            IconButton(
              icon: Icon(Iconsax.wallet_3, color: isDark ? Colors.white : Colors.black87, size: 22),
              tooltip: 'Wallet & Payment Methods',
              onPressed: () => Get.toNamed(AvailRoutes.paymentMethods),
            ),
            const NotificationBellIcon(),
          ],
        ),
        body: Obx(() {
          if (controller.isLoading.value) {
            return const Center(child: CircularProgressIndicator(color: AvailColors.primary));
          }

          final owed = controller.commissionOwed.value;
          final isBlocked = controller.isCommissionBlocked.value;

          return RefreshIndicator(
            color: AvailColors.primary,
            onRefresh: () async {
              controller.fetchEarningsData();
              await Future.delayed(const Duration(milliseconds: 600));
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AvailSizes.defaultspace),
              child: ResponsiveContentContainer(
                maxWidth: 1100,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  // 1. PLATFORM COMMISSION FEE WARNING BANNER (5% Standard Fee)
                  if (owed > 0)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDark ? Colors.red.withValues(alpha: 0.4) : Colors.red.shade300,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.red.withValues(alpha: 0.2) : Colors.red.shade100,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Iconsax.warning_2, color: Colors.red, size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'Pending Platform Fee Owed',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? Colors.red.shade300 : Colors.red,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        InkWell(
                                          onTap: () => _showPlatformFeePolicyModal(context, controller),
                                          child: Icon(Iconsax.info_circle, size: 15, color: isDark ? Colors.red.shade300 : Colors.red),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Pay ${AvailFormatter.formatCurrency(owed)} to unlock accepting new tasks.',
                                      style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade300 : Colors.grey[800]),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () => _showMoMoSettlementModal(context, controller, owed),
                              icon: const Icon(Iconsax.wallet_3, size: 16, color: Colors.white),
                              label: Text('Pay ${AvailFormatter.formatCurrency(owed)} via Paystack', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade800,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                          if (controller.pendingReference.value.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => controller.manualVerifyPayment(),
                                icon: Icon(Iconsax.shield_tick, size: 16, color: isDark ? Colors.red.shade300 : Colors.red),
                                label: Text(
                                  'I Have Paid / Verify Pending Payment',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.red.shade300 : Colors.red),
                                ),
                                style: OutlinedButton.styleFrom(
                                  side: BorderSide(color: Colors.red.shade400),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? Colors.green.withValues(alpha: 0.35) : Colors.green.shade200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_rounded, color: isDark ? Colors.green.shade300 : Colors.green, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Account Active • No Pending Platform Fees',
                              style: TextStyle(fontWeight: FontWeight.bold, color: isDark ? Colors.green.shade300 : Colors.green, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // 2. HERO FINANCIAL SUMMARY CARD (Titanium Fintech Grade)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFF0F172A),
                          Color(0xFF13253B),
                          Color(0xFF1E293B),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.35),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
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
                                    color: Colors.white.withValues(alpha: 0.08),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Iconsax.wallet_3,
                                    size: 14,
                                    color: Colors.white70,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  "Net Driver Earnings",
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isBlocked
                                    ? Colors.red.withValues(alpha: 0.2)
                                    : const Color(0xFF16A34A).withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isBlocked ? Colors.red : const Color(0xFF16A34A),
                                ),
                              ),
                              child: Text(
                                isBlocked ? 'LOCKED' : 'ACTIVE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  fontFamily: 'Poppins',
                                  color: isBlocked ? Colors.redAccent : const Color(0xFF4ADE80),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          AvailFormatter.formatCurrency(controller.totalNetEarnings.value),
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'Poppins',
                            color: Color(0xFF34D399),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const Divider(color: Colors.white12, height: 28),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  "Today's Net (Gross)",
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white60,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${AvailFormatter.formatCurrency(controller.todayNetEarnings.value)} (${AvailFormatter.formatCurrency(controller.todayEarnings.value)})',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Poppins',
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'Completed Trips',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white60,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${controller.completedTripsCount.value} Trips',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Poppins',
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Total Gross Fare',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.white60,
                                    fontFamily: 'Poppins',
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AvailFormatter.formatCurrency(controller.totalEarnings.value),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: 'Poppins',
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                InkWell(
                                  onTap: () => _showPlatformFeePolicyModal(context, controller),
                                  borderRadius: BorderRadius.circular(4),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Platform Fees',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.white60,
                                          fontFamily: 'Poppins',
                                        ),
                                      ),
                                      SizedBox(width: 4),
                                      Icon(Iconsax.info_circle, size: 12, color: Colors.white70),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AvailFormatter.formatCurrency(controller.totalPlatformFee.value),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    fontFamily: 'Poppins',
                                    color: Colors.red.shade300,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Quick Action Banner to Manage & Add Wallet
                  Builder(builder: (ctx) {
                    final isDark = Theme.of(ctx).brightness == Brightness.dark;
                    return InkWell(
                      onTap: () => Get.toNamed(AvailRoutes.paymentMethods),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AvailColors.primary.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Iconsax.wallet_3, color: AvailColors.primary, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Payout & Settlement Wallet',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      fontFamily: 'Poppins',
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Manage saved Mobile Money accounts for fast settlements',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontFamily: 'Poppins',
                                      color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AvailColors.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Iconsax.add, size: 14, color: Colors.white),
                                  SizedBox(width: 4),
                                  Text(
                                    'Add Wallet',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'Poppins',
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),

                  const SizedBox(height: 16),

                  // 3. TAB BAR FOR COMPLETED TRIPS RECEIPTS & SETTLEMENTS
                  Builder(builder: (ctx) {
                    final isDark = Theme.of(ctx).brightness == Brightness.dark;
                    return Container(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: TabBar(
                        labelColor: AvailColors.primary,
                        unselectedLabelColor: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                        indicatorColor: AvailColors.primary,
                        indicatorWeight: 3,
                        labelStyle: const TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                        unselectedLabelStyle: const TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.w500,
                          fontSize: 13,
                        ),
                        tabs: const [
                          Tab(text: 'Trip Receipts'),
                          Tab(text: 'Fee Payments'),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 12),

                  SizedBox(
                    height: 380,
                    child: TabBarView(
                      children: [
                        // Tab 1: Completed Trip Receipts Only
                        _buildCompletedTripsTab(context, controller),
                        // Tab 2: Mobile Money Fee Settlements
                        _buildFeeSettlementsTab(context, controller),
                      ],
                    ),
                  ),
                ],
              ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCompletedTripsTab(BuildContext context, DriverEarningsController controller) {
    if (controller.completedBookings.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Iconsax.receipt_item, size: 44, color: Colors.grey),
              const SizedBox(height: 10),
              Text('No completed trips recorded yet.', style: TextStyle(color: Colors.grey[600], fontSize: 13, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: controller.completedBookings.length,
      itemBuilder: (context, index) {
        final booking = controller.completedBookings[index];
        return _buildReceiptCard(context, booking, controller);
      },
    );
  }

  Widget _buildFeeSettlementsTab(BuildContext context, DriverEarningsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (controller.settlementTransactions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Iconsax.card, size: 44, color: Colors.grey),
              const SizedBox(height: 10),
              Text(
                'No fee settlement payments yet.',
                style: TextStyle(color: isDark ? Colors.grey.shade400 : Colors.grey[600], fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      itemCount: controller.settlementTransactions.length,
      itemBuilder: (context, index) {
        final tx = controller.settlementTransactions[index];
        final amount = (tx['amount'] as num?)?.toDouble() ?? 0.0;
        final network = tx['network']?.toString() ?? 'Mobile Money';
        final phone = tx['phone']?.toString() ?? '';
        final reference = tx['reference']?.toString() ?? '';

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.green.withValues(alpha: 0.15) : Colors.green.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded, color: Colors.green, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Platform Fee Settled ($network)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                    ),
                    if (phone.isNotEmpty)
                      Text('MoMo: $phone', style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey[600])),
                    if (reference.isNotEmpty)
                      Text('Ref: $reference', style: TextStyle(fontSize: 10, color: Colors.grey[500])),
                  ],
                ),
              ),
              Text(AvailFormatter.formatCurrency(amount), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: Colors.green)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReceiptCard(BuildContext context, BookingModel booking, DriverEarningsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final breakdown = controller.calculateTripFeeBreakdown(booking);
    final gross = booking.price;
    final commission = breakdown['platformFee'] as double;
    final netPayout = breakdown['driverNetPayout'] as double;
    final percent = breakdown['commissionPercent'] as double;
    final categoryName = breakdown['categoryName'] as String;
    final isPaidOnline = booking.isPaidOnline;

    return GestureDetector(
      onTap: () => Get.to(() => ActiveJobDetailScreen(booking: booking)),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02), blurRadius: 4, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AvailHelperFunctions.getFormattedDate(booking.timestamp),
                      style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold),
                    ),
                    if (categoryName.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        categoryName,
                        style: TextStyle(fontSize: 10, color: isDark ? Colors.blueGrey.shade200 : Colors.blueGrey, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ],
                ),
                Row(
                  children: [
                    Builder(
                      builder: (_) {
                        final Color badgeBg;
                        final Color badgeFg;
                        final String badgeText;
                        if (isPaidOnline) {
                          badgeBg = isDark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50;
                          badgeFg = isDark ? Colors.blue.shade200 : Colors.blue.shade900;
                          badgeText = 'PAID ONLINE';
                        } else if (booking.isPaidCash) {
                          badgeBg = isDark ? Colors.teal.withValues(alpha: 0.18) : Colors.teal.shade50;
                          badgeFg = isDark ? Colors.teal.shade200 : Colors.teal.shade900;
                          badgeText = 'PAID IN CASH ✓';
                        } else if (booking.isCashPendingConfirmation) {
                          badgeBg = isDark ? Colors.amber.withValues(alpha: 0.18) : Colors.amber.shade50;
                          badgeFg = isDark ? Colors.amber.shade200 : Colors.amber.shade900;
                          badgeText = 'CASH PENDING';
                        } else if (booking.isCashDisputed) {
                          badgeBg = isDark ? Colors.red.withValues(alpha: 0.18) : Colors.red.shade50;
                          badgeFg = isDark ? Colors.red.shade200 : Colors.red.shade900;
                          badgeText = 'CASH DISPUTED';
                        } else {
                          badgeBg = isDark ? Colors.orange.withValues(alpha: 0.16) : Colors.orange.shade50;
                          badgeFg = isDark ? Colors.orange.shade200 : Colors.orange.shade900;
                          badgeText = 'CASH ON DELIVERY';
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
                              color: badgeFg,
                              fontSize: 9,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Iconsax.document_download, size: 18, color: Colors.green),
                      tooltip: 'Download PDF Receipt',
                      constraints: const BoxConstraints(),
                      padding: EdgeInsets.zero,
                      onPressed: () => ReceiptGenerator.downloadOrShareReceipt(context, booking),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Iconsax.location5, size: 14, color: Colors.green),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    booking.pickupAddress,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Iconsax.arrow_right_3, size: 12, color: Colors.grey),
                ),
                const Icon(Iconsax.flag5, size: 14, color: Colors.red),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    booking.dropoffAddress,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gross Fare: ${AvailFormatter.formatCurrency(gross)}',
                      style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.black54),
                    ),
                    const SizedBox(height: 1),
                    InkWell(
                      onTap: () => _showPlatformFeePolicyModal(context, controller),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Fee (${percent.toStringAsFixed(0)}%): - ${AvailFormatter.formatCurrency(commission)}',
                            style: TextStyle(fontSize: 11, color: isDark ? Colors.red.shade300 : Colors.red.shade700, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 3),
                          Icon(Iconsax.info_circle, size: 12, color: isDark ? Colors.red.shade300 : Colors.red.shade700),
                        ],
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Net Driver Payout', style: TextStyle(fontSize: 10, color: Colors.grey)),
                    Text(AvailFormatter.formatCurrency(netPayout), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.green)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showMoMoSettlementModal(BuildContext context, DriverEarningsController controller, double owedAmount) {
    final payController = Get.isRegistered<PaymentController>()
        ? Get.find<PaymentController>()
        : Get.put(PaymentController());

    final savedPayments = payController.savedPayments;
    final initialWallet = payController.selectedPayment.value.id.isNotEmpty
        ? payController.selectedPayment.value
        : (savedPayments.isNotEmpty ? savedPayments.first : null);

    PaymentDetailsModel? selectedWallet = initialWallet;
    bool isCustomNumberMode = savedPayments.isEmpty;
    bool useWebViewCheckout = false;

    String resolveNetworkName(String? raw) {
      final code = (raw ?? '').toLowerCase();
      if (code.contains('mtn')) return 'MTN Mobile Money';
      if (code.contains('telecel') || code.contains('vod')) return 'Telecel Cash';
      if (code.contains('airtel') || code.contains('atl')) return 'AirtelTigo Money';
      return 'MTN Mobile Money';
    }

    String selectedNetwork = initialWallet != null
        ? resolveNetworkName(initialWallet.network ?? initialWallet.method.code)
        : 'MTN Mobile Money';

    final phoneController = TextEditingController(
      text: initialWallet?.mobileNumber ?? (controller.driverPhone.value.isNotEmpty ? controller.driverPhone.value : ''),
    );

    final ghsAmount = controller.getNormalizedGHSAmount(owedAmount);
    final payAmountLabel = AvailFormatter.currencyCode == 'GHS'
        ? 'GH¢ ${ghsAmount.toStringAsFixed(2)}'
        : '${AvailFormatter.formatCurrency(owedAmount)} (GH¢ ${ghsAmount.toStringAsFixed(2)})';

    String getNetworkImage(String network) {
      final n = network.toLowerCase();
      if (n.contains('mtn')) return AvailImages.mtn;
      if (n.contains('telecel') || n.contains('vod')) return AvailImages.telecel;
      if (n.contains('airtel') || n.contains('atl')) return AvailImages.airteltigo;
      return '';
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                top: 20,
                left: 20,
                right: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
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
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: AvailColors.primary.withValues(alpha: 0.15), shape: BoxShape.circle),
                        child: Icon(Iconsax.shield_tick, color: isDark ? AvailColors.primary : Colors.black87, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Settle Platform Commission Fee',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _showPlatformFeePolicyModal(context, controller),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(Iconsax.info_circle, size: 18, color: isDark ? Colors.grey.shade400 : Colors.black54),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              'Pay $payAmountLabel via Paystack',
                              style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey[600]),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Text('Payment Channel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              'Mobile Money',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: !useWebViewCheckout ? Colors.black : (isDark ? Colors.grey.shade200 : Colors.black87),
                              ),
                            ),
                          ),
                          selected: !useWebViewCheckout,
                          selectedColor: AvailColors.primary,
                          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                          onSelected: (_) => setModalState(() => useWebViewCheckout = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              'Card / Paystack Web',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: useWebViewCheckout ? Colors.black : (isDark ? Colors.grey.shade200 : Colors.black87),
                              ),
                            ),
                          ),
                          selected: useWebViewCheckout,
                          selectedColor: AvailColors.primary,
                          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                          onSelected: (_) => setModalState(() => useWebViewCheckout = true),
                        ),
                      ),
                    ],
                  ),

                  if (!useWebViewCheckout) ...[
                    // Case 1: Driver has saved wallets
                    if (savedPayments.isNotEmpty && !isCustomNumberMode) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Choose Saved Wallet', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                          Row(
                            children: [
                              TextButton.icon(
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await Get.toNamed(AvailRoutes.paymentMethods);
                                  await payController.loadUserPayments();
                                },
                                icon: Icon(Iconsax.setting_4, size: 13, color: isDark ? Colors.grey.shade400 : Colors.blueGrey),
                                label: Text('Manage', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.grey.shade400 : Colors.blueGrey)),
                                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                              ),
                              const SizedBox(width: 12),
                              TextButton.icon(
                                onPressed: () => setModalState(() => isCustomNumberMode = true),
                                icon: const Icon(Iconsax.edit_2, size: 13, color: AvailColors.primary),
                                label: const Text('Other number', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AvailColors.primary)),
                                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Column(
                        children: savedPayments.map((wallet) {
                          final isSelected = selectedWallet?.id == wallet.id;
                          final netCode = wallet.network ?? wallet.method.code;
                          final img = getNetworkImage(netCode);
                          final name = wallet.method.name.isNotEmpty ? wallet.method.name : resolveNetworkName(netCode);
                          final phoneDisplay = wallet.mobileNumber ?? (wallet.last4 != null ? '•••• ${wallet.last4}' : '');

                          return InkWell(
                            onTap: () {
                              setModalState(() {
                                selectedWallet = wallet;
                                phoneController.text = wallet.mobileNumber ?? '';
                                selectedNetwork = resolveNetworkName(netCode);
                              });
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected ? AvailColors.primary : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF0F172A) : Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                                    ),
                                    child: img.isNotEmpty
                                        ? Image.asset(img, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Iconsax.wallet_3, size: 18))
                                        : const Icon(Iconsax.wallet_3, size: 18),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                                        const SizedBox(height: 2),
                                        Text(phoneDisplay, style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600, fontWeight: FontWeight.w500)),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isSelected ? AvailColors.primary : Colors.grey.shade400,
                                        width: 2,
                                      ),
                                    ),
                                    child: isSelected
                                        ? Center(
                                            child: Container(
                                              width: 10,
                                              height: 10,
                                              decoration: const BoxDecoration(shape: BoxShape.circle, color: AvailColors.primary),
                                            ),
                                          )
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ] else ...[
                      // Case 2: Custom / Direct number input
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Select Mobile Money Network', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                          if (savedPayments.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => setModalState(() => isCustomNumberMode = false),
                              icon: const Icon(Iconsax.wallet_3, size: 13, color: AvailColors.primary),
                              label: const Text('Use saved wallet', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AvailColors.primary)),
                              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 0), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ['MTN Mobile Money', 'Telecel Cash', 'AirtelTigo Money'].map((net) {
                          final isSelected = selectedNetwork == net;
                          return ChoiceChip(
                            label: Text(
                              net,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.black : (isDark ? Colors.grey.shade200 : Colors.black87),
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AvailColors.primary,
                            backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                            onSelected: (_) => setModalState(() => selectedNetwork = net),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: phoneController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'Mobile Money Number (e.g. 0551234567)',
                          prefixIcon: const Icon(Iconsax.call),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                  ] else ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.blue.withValues(alpha: 0.14) : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isDark ? Colors.blue.withValues(alpha: 0.35) : Colors.blue.shade100),
                      ),
                      child: Row(
                        children: [
                          const Icon(Iconsax.lock, size: 18, color: Colors.blue),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'You will be redirected to the secure Paystack Checkout page to pay with Card, Mobile Money, or Bank.',
                              style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade200 : Colors.black87),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final phone = phoneController.text.trim();
                        if (!useWebViewCheckout && phone.isEmpty) return;

                        Navigator.pop(ctx);
                        await controller.payCommissionFee(
                          owedAmount,
                          phone,
                          useWebViewCheckout ? 'Paystack Checkout' : selectedNetwork,
                          useWebViewCheckout: useWebViewCheckout,
                        );
                      },
                      icon: const Icon(Iconsax.tick_circle, size: 18, color: Colors.black),
                      label: Text(
                        'Pay $payAmountLabel',
                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AvailColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Interactive Modal explaining the Dynamic Journey Platform Fee Policy
  void _showPlatformFeePolicyModal(BuildContext context, DriverEarningsController controller) {
    final categories = controller.pricingConfig.value.journeyCategories;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: MediaQuery.of(ctx).padding.bottom + 20,
          ),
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
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AvailColors.primary.withValues(alpha: 0.15), shape: BoxShape.circle),
                    child: Icon(Iconsax.routing, color: isDark ? AvailColors.primary : Colors.black87, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Transparent Platform Fee Policy',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
                        ),
                        const SizedBox(height: 2),
                        const Text('Lower commission rates on long-distance hauls', style: TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.blue.withValues(alpha: 0.14) : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? Colors.blue.withValues(alpha: 0.35) : Colors.blue.shade100),
                ),
                child: Row(
                  children: [
                    const Icon(Iconsax.shield_tick, color: Colors.blue, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Our platform rewards long-haul freight drivers! As journey distance increases, platform commission fees decrease, and drivers receive road allowances.',
                        style: TextStyle(fontSize: 11.5, color: isDark ? Colors.grey.shade200 : Colors.black87, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('JOURNEY RATES & COMMISSION TIERS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.grey, letterSpacing: 0.8)),
              const SizedBox(height: 8),
              ...categories.map((cat) {
                final percent = cat.platformCommissionPercent.toStringAsFixed(0);
                final allowance = cat.roadAllowance > 0
                    ? ' • Driver Road Allowance: \$${cat.roadAllowance.toStringAsFixed(0)}'
                    : '';

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AvailColors.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$percent%',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: Colors.black),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cat.categoryName,
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Max: ${cat.maxDistanceKm >= 9999 ? "500+ km" : "${cat.maxDistanceKm.toInt()} km"}$allowance',
                              style: TextStyle(fontSize: 11, color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${(100 - cat.platformCommissionPercent).toStringAsFixed(0)}% Payout',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AvailColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: const Text('Got it, Thank You', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
