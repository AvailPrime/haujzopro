import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/helpers/helper_functions.dart';
import '../../controllers/payment_controller.dart';
import 'add_new_payment.dart';

class DriverPaymentMethodsScreen extends StatelessWidget {
  const DriverPaymentMethodsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(PaymentController());
    final dark = AvailHelperFunctions.isDarkMode(context);

    final bgColor = dark ? AvailColors.dark : const Color(0xFFF8FAFC);
    final cardColor = dark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final titleColor = dark ? Colors.white : const Color(0xFF0F172A);

    final isDesktop = SiteLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: bgColor,
      drawer: isDesktop ? const WebDrawer() : null,
      appBar: AppBar(
        title: Text(
          'Wallet',
          style: TextStyle(color: titleColor, fontWeight: FontWeight.bold, fontSize: 20),
        ),
        backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Iconsax.arrow_left, color: titleColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Iconsax.add_circle, color: AvailColors.primary, size: 24),
            tooltip: 'Add Wallet',
            onPressed: () async {
              await Get.to(() => const AddNewPaymentScreen());
              await controller.loadUserPayments();
            },
          ),
          const NotificationBellIcon(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AvailColors.primary,
        elevation: 3,
        onPressed: () async {
          await Get.to(() => const AddNewPaymentScreen());
          await controller.loadUserPayments();
        },
        icon: const Icon(Iconsax.wallet_add, color: Colors.black, size: 20),
        label: const Text(
          'Add Wallet',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return const Center(child: CircularProgressIndicator(color: AvailColors.primary));
        }

        final payments = controller.savedPayments;
        final selectedPayment = controller.selectedPayment.value;

        return RefreshIndicator(
          color: AvailColors.primary,
          onRefresh: () => controller.loadUserPayments(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: ResponsiveContentContainer(
              maxWidth: 900,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Premium Driver Wallet Hero Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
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
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AvailColors.primary,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Icon(Iconsax.wallet_3, color: Colors.black87, size: 22),
                              ),
                              const SizedBox(width: 12),
                              const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Settlement & Payouts',
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Verified Mobile Money Accounts',
                                    style: TextStyle(color: Colors.white60, fontSize: 11),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.green.shade400, width: 1),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.shield_rounded, color: Colors.greenAccent, size: 12),
                                SizedBox(width: 4),
                                Text(
                                  'PAYSTACK SECURED',
                                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Your saved Mobile Money wallets allow instant 1-tap commission fee settlements and automatic carrier payouts without re-entering numbers.',
                        style: TextStyle(color: Colors.grey.shade300, fontSize: 12, height: 1.45),
                      ),
                      const Divider(color: Colors.white24, height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Active Wallets: ${payments.length}',
                            style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          InkWell(
                            onTap: () => Get.toNamed(AvailRoutes.earnings),
                            child: const Row(
                              children: [
                                Text('View Earnings', style: TextStyle(color: AvailColors.primary, fontSize: 12, fontWeight: FontWeight.bold)),
                                SizedBox(width: 4),
                                Icon(Iconsax.arrow_right_3, size: 12, color: AvailColors.primary),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // 2. Section Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Iconsax.cards, size: 16, color: dark ? Colors.grey.shade400 : Colors.grey.shade700),
                        const SizedBox(width: 8),
                        Text(
                          'SAVED WALLET ACCOUNTS',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.9,
                            color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                    InkWell(
                      onTap: () async {
                        await Get.to(() => const AddNewPaymentScreen());
                        await controller.loadUserPayments();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AvailColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Iconsax.add, size: 13, color: dark ? AvailColors.primary : Colors.black87),
                            const SizedBox(width: 4),
                            Text(
                              'Add New',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: dark ? AvailColors.primary : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 3. List of Saved Methods
                if (payments.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Iconsax.wallet_add, size: 40, color: dark ? AvailColors.primary : Colors.black87),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'No Wallets Added Yet',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Add your Mobile Money account (MTN, Telecel, AirtelTigo) to enjoy quick, seamless commission settlements and carrier payouts.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade600, height: 1.4),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: () => Get.to(() => const AddNewPaymentScreen()),
                          icon: const Icon(Iconsax.add, size: 18, color: Colors.black),
                          label: const Text('Add Wallet', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AvailColors.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            elevation: 0,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...payments.map((p) {
                    final isSelected = selectedPayment.id == p.id;
                    final networkCode = (p.network ?? p.method.code).toLowerCase();
                    final image = _getNetworkImage(networkCode);
                    final displayName = p.method.name.isNotEmpty
                        ? p.method.name
                        : '${networkCode.toUpperCase()} Mobile Money';

                    return InkWell(
                      onTap: () => controller.selectPayment(p),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isSelected ? AvailColors.primary : borderColor,
                            width: isSelected ? 2 : 1,
                          ),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2)),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: image.isNotEmpty
                                  ? Image.asset(
                                      image,
                                      fit: BoxFit.contain,
                                      errorBuilder: (context, error, stackTrace) =>
                                          const Icon(Iconsax.wallet_3, color: Colors.black87, size: 24),
                                    )
                                  : const Icon(Iconsax.card, color: Colors.black87),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: titleColor),
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: dark ? Colors.green.withValues(alpha: 0.18) : Colors.green.shade50,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: dark ? Colors.green.withValues(alpha: 0.5) : Colors.green.shade300,
                                            ),
                                          ),
                                          child: const Text('DEFAULT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.green)),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    p.mobileNumber != null && p.mobileNumber!.isNotEmpty
                                        ? p.mobileNumber!
                                        : '•••• ${p.last4 ?? ''}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                                  ),
                                  if ((p.accountName ?? '').trim().isNotEmpty)
                                    Text(
                                      'Account Name: ${p.accountName!.trim()}',
                                      style: TextStyle(fontSize: 11, color: Colors.teal.shade700, fontWeight: FontWeight.w600),
                                    )
                                  else if (p.method.type == 'mobile_money')
                                    InkWell(
                                      onTap: () async {
                                        await Get.to(() => AddNewPaymentScreen(paymentToEdit: p));
                                        await controller.loadUserPayments();
                                      },
                                      child: const Padding(
                                        padding: EdgeInsets.only(top: 2),
                                        child: Text(
                                          '⚠ Missing Account Name (Tap to edit & add name)',
                                          style: TextStyle(fontSize: 10.5, color: Colors.orange, fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                  icon: const Icon(Iconsax.edit_2, size: 18, color: Colors.blueAccent),
                                  tooltip: 'Edit Wallet',
                                  onPressed: () async {
                                    await Get.to(() => AddNewPaymentScreen(paymentToEdit: p));
                                    await controller.loadUserPayments();
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                                  icon: const Icon(Iconsax.trash, size: 18, color: Colors.redAccent),
                                  tooltip: 'Remove',
                                  onPressed: () => controller.deletePayment(p.id),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 90),
              ],
            ),
            ),
          ),
        );
      }),
    );
  }

  String _getNetworkImage(String network) {
    if (network.contains('mtn')) return AvailImages.mtn;
    if (network.contains('telecel') || network.contains('vod')) return AvailImages.telecel;
    if (network.contains('airtel') || network.contains('atl')) return AvailImages.airteltigo;
    if (network.contains('card')) return AvailImages.creditCard;
    return '';
  }
}
