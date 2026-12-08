import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../data/repositories/support/support_config_repository.dart';
import '../../../../features/authentication/models/driver_model.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../shop/controllers/fleet/fleet_controller.dart';
import '../../../shop/screens/fleet/fleet_management_screen.dart';
import '../../controllers/driver_profile_controller.dart';
import '../../widgets/driver_availability_card.dart';
import '../verification/didit_verification_screen.dart';

class DriverProfileScreen extends StatelessWidget {
  const DriverProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<DriverProfileController>()
        ? Get.find<DriverProfileController>()
        : Get.put(DriverProfileController(), permanent: true);
    final isDesktop = SiteLayout.isDesktop(context);
    final canPop = Navigator.of(context).canPop();
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      drawer: isDesktop && canPop ? const WebDrawer() : null,
      appBar: isDesktop && !canPop
          ? null
          : AppBar(
              title: Text(
                'Driver Profile',
                style: TextStyle(
                  color: dark ? Colors.white : Colors.black,
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
              backgroundColor: Colors.transparent,
              elevation: 0,
              actions: [
                IconButton(
                  icon: Icon(Iconsax.setting_2, color: dark ? Colors.white : Colors.black87),
                  tooltip: 'Settings & Preferences',
                  onPressed: () => Get.toNamed(AvailRoutes.settings),
                ),
                const NotificationBellIcon(),
              ],
            ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return const Center(child: CircularProgressIndicator(color: AvailColors.primary));
        }

        final driver = controller.driver.value;
        final name = driver != null && driver.fullName.trim().isNotEmpty ? driver.fullName : 'Driver Account';
        final email = driver != null && driver.email.isNotEmpty ? driver.email : 'driver@haujzo.com';
        final phone = driver != null && driver.phoneNumber.isNotEmpty ? driver.phoneNumber : 'N/A';
        final plate = driver != null && driver.licensePlate.isNotEmpty ? driver.licensePlate : 'GT-8420-22';
        final dLic = driver?.licenseNumber ?? '';
        final model = driver != null && driver.vehicleModel.isNotEmpty ? driver.vehicleModel : 'Heavy Cargo Truck';
        final vType = driver != null && driver.vehicleType.isNotEmpty ? driver.vehicleType : 'Truck / Container';
        final photoUrl = driver?.profilePicture ?? '';
        final rating = driver?.rating ?? 5.0;

        final isBusiness = driver?.isBusiness ?? false;
        final isLicenseMissing = !isBusiness && dLic.trim().isEmpty;
        final isDiditVerified = driver?.isVerified ?? false;

        return RefreshIndicator(
          color: AvailColors.primary,
          onRefresh: () async {
            controller.fetchDriverProfile();
            await Future.delayed(const Duration(milliseconds: 600));
          },
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: ResponsiveContentContainer(
              maxWidth: 1100,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                // 1. MISSING COMMERCIAL LICENSE BANNER (INDIVIDUAL DRIVERS ONLY)
                if (!isBusiness && isLicenseMissing)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: dark ? Colors.orange.withValues(alpha: 0.14) : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: dark ? Colors.orange.withValues(alpha: 0.4) : Colors.orange.shade300,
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
                                color: dark ? Colors.orange.withValues(alpha: 0.2) : Colors.orange.shade100,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Iconsax.card_pos, color: Colors.orange, size: 20),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Action Required: Commercial License',
                                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange, fontSize: 13),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Please input your Commercial Driving License number to keep your driver account verified and active for freight dispatch.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: dark ? Colors.grey.shade300 : Colors.grey[800],
                                    ),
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
                            onPressed: () => _showInputLicenseModal(context, controller, dLic),
                            icon: const Icon(Iconsax.edit, size: 16, color: Colors.black),
                            label: const Text(
                              'Input Commercial License No.',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // 2. HERO PROFILE & EXECUTIVE DRIVER CARD (Titanium Logistics Tier)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF0F172A),
                        Color(0xFF13253B),
                        Color(0xFF1E293B),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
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
                    children: [
                      GestureDetector(
                        onTap: () => _showPhotoPickerModal(context, controller),
                        child: Stack(
                          children: [
                            Container(
                              width: 92,
                              height: 92,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AvailColors.primary.withValues(alpha: 0.18),
                                border: Border.all(color: AvailColors.primary, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: AvailColors.primary.withValues(alpha: 0.3),
                                    blurRadius: 14,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: ClipOval(
                                child: photoUrl.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: photoUrl,
                                        fit: BoxFit.cover,
                                        placeholder: (ctx, url) => const CircularProgressIndicator(color: AvailColors.primary, strokeWidth: 2),
                                        errorWidget: (ctx, url, err) => Center(
                                          child: Text(
                                            name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'D',
                                            style: const TextStyle(
                                              fontSize: 36,
                                              fontWeight: FontWeight.w800,
                                              fontFamily: 'Poppins',
                                              color: AvailColors.primary,
                                            ),
                                          ),
                                        ),
                                      )
                                    : Center(
                                        child: Text(
                                          name.isNotEmpty ? name.substring(0, 1).toUpperCase() : 'D',
                                          style: const TextStyle(
                                            fontSize: 36,
                                            fontWeight: FontWeight.w800,
                                            fontFamily: 'Poppins',
                                            color: AvailColors.primary,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: AvailColors.primary,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.25),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Icon(Iconsax.camera, color: Colors.white, size: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              isBusiness && driver?.companyName.isNotEmpty == true ? driver!.companyName : name,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Poppins',
                                color: Colors.white,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            isDiditVerified ? Icons.verified_rounded : Icons.shield_outlined,
                            color: isDiditVerified ? const Color(0xFF38BDF8) : Colors.grey.shade400,
                            size: 19,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        email,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'Poppins',
                          color: Colors.grey.shade400,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Account Type & Verification Status Badges
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isBusiness ? Colors.amber.withValues(alpha: 0.2) : Colors.blue.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: (isBusiness ? Colors.amber : Colors.blue).withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(isBusiness ? Iconsax.buildings : Iconsax.user, size: 13, color: isBusiness ? Colors.amber : Colors.blue),
                                const SizedBox(width: 5),
                                Text(
                                  isBusiness ? 'Corporate Fleet Carrier' : 'Independent Owner-Operator',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isBusiness ? Colors.amber : Colors.blue),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isDiditVerified ? Colors.green.withValues(alpha: 0.2) : Colors.orange.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: (isDiditVerified ? Colors.green : Colors.orange).withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(isDiditVerified ? Iconsax.verify : Iconsax.clock, size: 13, color: isDiditVerified ? Colors.greenAccent : Colors.orange),
                                const SizedBox(width: 5),
                                Text(
                                  isDiditVerified ? 'KYC Verified' : 'KYC Pending',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDiditVerified ? Colors.greenAccent : Colors.orange),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),
                      const Divider(color: Colors.white24, height: 1),
                      const SizedBox(height: 14),

                      // Quick Performance Metrics Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildHeroStat(
                            icon: Iconsax.star1,
                            iconColor: Colors.amber,
                            value: '${rating.toStringAsFixed(1)} ★',
                            label: 'Driver Rating',
                          ),
                          Container(width: 1, height: 28, color: Colors.white24),
                          _buildHeroStat(
                            icon: Iconsax.task_square,
                            iconColor: Colors.greenAccent,
                            value: '${controller.completedTripsCount.value}',
                            label: 'Trips Completed',
                          ),
                          Container(width: 1, height: 28, color: Colors.white24),
                          _buildHeroStat(
                            icon: Iconsax.shield_tick,
                            iconColor: (driver?.adminApprovalStatus.toLowerCase() == 'approved') ? Colors.greenAccent : Colors.orange,
                            value: (driver?.adminApprovalStatus.toLowerCase() == 'approved') ? 'Approved' : 'Review',
                            label: 'Operations Status',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // 2.0 LIVE DUTY / ONLINE AVAILABILITY TOGGLE
                const DriverAvailabilityCard(),

                const SizedBox(height: 14),

                // 2.1 QUICK ACTION SHORTCUTS (Edit Profile, Settings, Verification)
                Row(
                  children: [
                    Expanded(
                      child: _buildQuickActionButton(
                        dark: dark,
                        icon: Iconsax.edit_2,
                        label: 'Edit Info',
                        color: Colors.blue,
                        onTap: () => _showEditProfileModal(context, controller, driver),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildQuickActionButton(
                        dark: dark,
                        icon: Iconsax.verify,
                        label: 'Verification',
                        color: Colors.purple,
                        onTap: () => Get.to(() => const DiditVerificationScreen()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildQuickActionButton(
                        dark: dark,
                        icon: Iconsax.setting_2,
                        label: 'Settings',
                        color: AvailColors.primary,
                        onTap: () => Get.toNamed(AvailRoutes.settings),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 3. VEHICLE & DRIVER CREDENTIALS CARD
                _buildSectionTitle('Vehicle & Equipment Credentials', Iconsax.truck, dark),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: _cardBoxDecoration(dark),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(isBusiness ? Iconsax.buildings : Iconsax.truck_fast, color: AvailColors.primary, size: 22),
                              const SizedBox(width: 10),
                              Text(
                                isBusiness ? 'Corporate Carrier Profile' : 'Assigned Freight Vehicle',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Iconsax.edit_2, size: 18, color: Colors.blue),
                            onPressed: () => _showEditProfileModal(context, controller, driver),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      if (isBusiness) ...[
                        _buildDetailRow(dark, Iconsax.buildings, 'Company Legal Name', driver?.companyName.isNotEmpty == true ? driver!.companyName : 'Not Set'),
                        _buildDetailRow(dark, Iconsax.card, 'Registration / Tax ID', driver?.registrationNumber.isNotEmpty == true ? driver!.registrationNumber : 'Not Set'),
                        _buildDetailRow(dark, Iconsax.location, 'HQ Address', driver?.businessAddress.isNotEmpty == true ? driver!.businessAddress : 'Not Set'),
                        _buildDetailRow(dark, Iconsax.user, 'Authorized Dispatcher', name),
                        _buildDetailRow(dark, Iconsax.call, 'Business Phone', phone),
                        _buildDetailRow(dark, Iconsax.direct, 'Business Email', email),
                        _buildDetailRow(dark, Iconsax.truck_fast, 'Fleet Status', 'Multi-Vehicle Fleet Account'),
                      ] else ...[
                        _buildDetailRow(dark, Iconsax.truck_fast, 'Vehicle Category', vType.toUpperCase()),
                        _buildDetailRow(dark, Iconsax.driver, 'License Plate', plate),
                        _buildDetailRow(
                          dark,
                          Iconsax.personalcard,
                          'National ID / Passport',
                          driver?.idDocumentNumber.isNotEmpty == true
                              ? '${driver!.idDocumentType}: ${driver.idDocumentNumber}'
                              : 'Not Declared (Tap to Add)',
                          isWarning: driver?.idDocumentNumber.isEmpty ?? true,
                          onTap: () => Get.to(() => const DiditVerificationScreen()),
                        ),
                        _buildDetailRow(
                          dark,
                          Iconsax.card_pos,
                          'Commercial License No.',
                          dLic.isNotEmpty ? dLic : 'Not Provided (Tap to Input)',
                          isWarning: isLicenseMissing,
                          onTap: isLicenseMissing ? () => _showInputLicenseModal(context, controller, dLic) : null,
                        ),
                        _buildDetailRow(dark, Iconsax.box, 'Vehicle Model / Make', model),
                        _buildDetailRow(dark, Iconsax.call, 'Driver Phone Number', phone),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 4. FLEET VEHICLE & DRIVER ROSTER CARD (FOR CORPORATE FLEET ACCOUNTS)
                if (isBusiness) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFF1E293B) : const Color(0xFF0F172A).withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: dark ? const Color(0xFF334155) : const Color(0xFF0F172A).withValues(alpha: 0.15),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Iconsax.truck_fast,
                              color: dark ? AvailColors.primary : const Color(0xFF0F172A),
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Fleet Management & Vehicle Roster',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: dark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Register and manage multiple trucks, trailers, and company drivers for your business. Dispatch jobs directly to your fleet roster.',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Obx(() {
                          final fleetCtrl = FleetController.instance;
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: dark ? const Color(0xFF0F172A) : Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: dark ? const Color(0xFF334155) : Colors.grey.shade200,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Iconsax.truck, size: 16, color: AvailColors.primary),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${fleetCtrl.trucks.length} Trucks (${fleetCtrl.availableTrucks.length} Ready)',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                Container(
                                  width: 1,
                                  height: 16,
                                  color: dark ? const Color(0xFF334155) : Colors.grey.shade300,
                                ),
                                Row(
                                  children: [
                                    const Icon(Iconsax.user, size: 16, color: Colors.blue),
                                    const SizedBox(width: 6),
                                    Text(
                                      '${fleetCtrl.drivers.length} Drivers',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () => Get.to(() => const FleetManagementScreen()),
                            icon: const Icon(Iconsax.buildings, size: 16, color: Colors.black),
                            label: const Text(
                              'Open Corporate Fleet Hub',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // 5. VERIFICATION & REGULATORY COMPLIANCE HUB
                _buildSectionTitle('Compliance & Operations Status', Iconsax.shield_tick, dark),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: _cardBoxDecoration(dark),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Didit KYC Tile
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: isDiditVerified
                                ? (dark ? Colors.green.withValues(alpha: 0.16) : Colors.green.shade50)
                                : (dark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isDiditVerified ? Iconsax.verify : Iconsax.finger_scan,
                            color: isDiditVerified ? Colors.green : Colors.blue,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              isBusiness ? 'Didit Corporate KYB' : 'Didit Driver Identity KYC',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDiditVerified
                                    ? (dark ? Colors.green.withValues(alpha: 0.18) : Colors.green.shade50)
                                    : (dark ? Colors.orange.withValues(alpha: 0.18) : Colors.orange.shade50),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isDiditVerified ? 'VERIFIED' : 'PENDING',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isDiditVerified
                                      ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                                      : (dark ? Colors.orange.shade300 : Colors.orange.shade900),
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          isDiditVerified
                              ? 'Biometric face match & official ID verified by Didit Protocol.'
                              : 'Tap to complete instant biometric verification.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDiditVerified
                                ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                                : (dark ? Colors.grey.shade400 : Colors.grey[700]),
                          ),
                        ),
                        trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                        onTap: () => Get.to(() => const DiditVerificationScreen()),
                      ),

                      const Divider(height: 20),

                      // Admin Operations Approval Tile
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                ? (dark ? Colors.green.withValues(alpha: 0.16) : Colors.green.shade50)
                                : (driver?.adminApprovalStatus.toLowerCase() == 'rejected'
                                    ? (dark ? Colors.red.withValues(alpha: 0.16) : Colors.red.shade50)
                                    : (dark ? Colors.orange.withValues(alpha: 0.16) : Colors.orange.shade50)),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                ? Iconsax.tick_circle
                                : (driver?.adminApprovalStatus.toLowerCase() == 'rejected' ? Iconsax.close_circle : Iconsax.clock),
                            color: (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                ? Colors.green
                                : (driver?.adminApprovalStatus.toLowerCase() == 'rejected' ? Colors.red : Colors.orange),
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            const Text(
                              'Haujzo Operations Approval',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                    ? (dark ? Colors.green.withValues(alpha: 0.18) : Colors.green.shade50)
                                    : (driver?.adminApprovalStatus.toLowerCase() == 'rejected'
                                        ? (dark ? Colors.red.withValues(alpha: 0.18) : Colors.red.shade50)
                                        : (dark ? Colors.orange.withValues(alpha: 0.18) : Colors.orange.shade50)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                    ? 'APPROVED'
                                    : (driver?.adminApprovalStatus.toLowerCase() == 'rejected' ? 'DECLINED' : 'IN REVIEW'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                      ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                                      : (driver?.adminApprovalStatus.toLowerCase() == 'rejected'
                                          ? (dark ? Colors.red.shade300 : Colors.red.shade800)
                                          : (dark ? Colors.orange.shade300 : Colors.orange.shade900)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                              ? 'Fully approved to go online and accept commercial freight shipments.'
                              : (driver?.adminApprovalStatus.toLowerCase() == 'rejected'
                                  ? (driver?.adminRejectionReason.isNotEmpty == true ? 'Reason: ${driver!.adminRejectionReason}' : 'Contact support for details.')
                                  : 'Portal dispatchers are reviewing your roadworthiness & insurance credentials.'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: (driver?.adminApprovalStatus.toLowerCase() == 'approved')
                                ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                                : (dark ? Colors.grey.shade400 : Colors.grey[700]),
                          ),
                        ),
                        trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                        onTap: () => Get.to(() => const DiditVerificationScreen()),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 6. 24/7 ROADSIDE SAFETY & INCIDENT RESPONSE
                _buildSectionTitle('Roadside Safety & Dispatch Help', Iconsax.call_calling, dark),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: _cardBoxDecoration(dark),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Direct line to live dispatchers for accidents, vehicle breakdowns, or route emergencies.',
                        style: TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () => _callDispatcherSupport(context),
                              icon: const Icon(Iconsax.call, size: 16, color: Colors.white),
                              label: const Text('Dispatcher Hotline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.white)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green.shade700,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 0,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _showSafetySOSModal(context),
                              icon: const Icon(Iconsax.warning_2, size: 16, color: Colors.red),
                              label: const Text('Emergency SOS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red)),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                side: BorderSide(color: dark ? Colors.red.withValues(alpha: 0.5) : Colors.red.shade300),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 7. LEGAL, POLICIES & COMPLIANCE AGREEMENTS
                _buildSectionTitle('Legal Agreements & Compliance', Iconsax.shield_security, dark),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: _cardBoxDecoration(dark),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildLegalTile(
                        dark: dark,
                        icon: Iconsax.document_text,
                        iconColor: Colors.blueAccent,
                        title: 'Terms of Service',
                        subtitle: 'Independent carrier, fleet partner & demurrage rules',
                        onTap: () => Get.toNamed(AvailRoutes.termsOfService),
                      ),
                      const Divider(height: 16),
                      _buildLegalTile(
                        dark: dark,
                        icon: Iconsax.shield_security,
                        iconColor: Colors.teal,
                        title: 'Privacy Policy & Telematics Disclosures',
                        subtitle: 'Prominent live location & Didit KYC notice',
                        onTap: () => Get.toNamed(AvailRoutes.privacyPolicy),
                      ),
                      const Divider(height: 16),
                      _buildLegalTile(
                        dark: dark,
                        icon: Iconsax.support,
                        iconColor: Colors.orange,
                        title: 'Driver Support Center & FAQs',
                        subtitle: 'Roadside help, demurrage SLAs & payment guides',
                        onTap: () => Get.toNamed(AvailRoutes.helpSupport),
                      ),
                      const Divider(height: 16),
                      _buildLegalTile(
                        dark: dark,
                        icon: Iconsax.info_circle,
                        iconColor: Colors.purple,
                        title: 'About Haujzo Pro Ecosystem',
                        subtitle: 'Driver & Fleet Carrier Edition v1.0.10',
                        onTap: () => Get.toNamed(AvailRoutes.aboutUs),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // 8. SETTINGS & SIGN OUT BUTTONS
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Get.toNamed(AvailRoutes.settings),
                        icon: Icon(Iconsax.setting_2, size: 16, color: dark ? Colors.white : Colors.black87),
                        label: Text(
                          'Settings',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: dark ? Colors.white : Colors.black87,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _showSignOutConfirmation(context),
                        icon: const Icon(Iconsax.logout, size: 16, color: Colors.white),
                        label: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade800,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // 9. ACCOUNT & DATA DELETION BUTTON
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => Get.toNamed(AvailRoutes.accountDeletion),
                    icon: const Icon(Iconsax.user_remove, size: 16, color: Colors.red),
                    label: const Text(
                      'Account & Data Deletion',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.red),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      side: BorderSide(color: dark ? Colors.red.withValues(alpha: 0.45) : Colors.red.shade200),
                      backgroundColor: dark ? Colors.red.withValues(alpha: 0.12) : Colors.red.shade50.withValues(alpha: 0.45),
                    ),
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon, bool dark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 15, color: dark ? Colors.grey.shade400 : Colors.grey.shade700),
          const SizedBox(width: 6),
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
              color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _cardBoxDecoration(bool dark) {
    return BoxDecoration(
      color: dark ? const Color(0xFF1E293B) : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.18 : 0.03),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  Widget _buildHeroStat({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 4),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white)),
          ],
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required bool dark,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.15 : 0.02),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: dark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(bool dark, IconData icon, String label, String val, {bool isWarning = false, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: isWarning ? Colors.orange : (dark ? Colors.grey.shade400 : Colors.grey[700])),
            const SizedBox(width: 10),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const Spacer(),
            Text(
              val,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isWarning ? Colors.orange : (dark ? Colors.white : Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegalTile({
    required bool dark,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (iconColor ?? AvailColors.primary).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: iconColor ?? AvailColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: dark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
          ],
        ),
      ),
    );
  }

  void _callDispatcherSupport(BuildContext context) async {
    await SupportConfigRepository.instance.callSupport();
  }

  void _showSafetySOSModal(BuildContext context) {
    final supportRepo = SupportConfigRepository.instance;
    final dark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Obx(() {
        final cfg = supportRepo.supportConfig.value;
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Iconsax.warning_2, color: Colors.red, size: 24),
                  SizedBox(width: 10),
                  Text('Emergency Safety SOS', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.red)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'If you are in immediate danger, encounter an accident, or need urgent road assistance, contact emergency services or our 24/7 dispatch desk:',
                style: TextStyle(fontSize: 12, color: dark ? Colors.grey.shade300 : Colors.grey[800], height: 1.4),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    supportRepo.callEmergency();
                  },
                  icon: const Icon(Iconsax.call, color: Colors.white, size: 18),
                  label: Text(
                    'Call Emergency Line (${cfg.emergencyNumber})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800, padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    supportRepo.callSupport();
                  },
                  icon: Icon(Iconsax.support, color: dark ? Colors.white : Colors.black87, size: 18),
                  label: Text(
                    'Call Support Desk (${cfg.supportPhone})',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: dark ? Colors.white : Colors.black87),
                  ),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    supportRepo.emailSupport(subject: 'Haujzo Pro Driver Urgent Support / Dispute');
                  },
                  icon: const Icon(Iconsax.sms, color: Colors.blue, size: 18),
                  label: Text(
                    'Email Support (${cfg.supportEmail})',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blue),
                  ),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  void _showPhotoPickerModal(BuildContext context, DriverProfileController controller) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
            ),
            const SizedBox(height: 16),
            const Text('Update Profile Photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 16),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AvailColors.primary.withValues(alpha: 0.15), shape: BoxShape.circle),
                child: Icon(Iconsax.camera, color: dark ? AvailColors.primary : Colors.black, size: 20),
              ),
              title: const Text('Take Photo (Camera)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              onTap: () {
                Navigator.pop(ctx);
                controller.uploadProfilePicture(ImageSource.camera);
              },
            ),
            const Divider(height: 12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: dark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Iconsax.gallery, color: Colors.blue, size: 20),
              ),
              title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              onTap: () {
                Navigator.pop(ctx);
                controller.uploadProfilePicture(ImageSource.gallery);
              },
            ),
            const Divider(height: 12),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: dark ? Colors.purple.withValues(alpha: 0.16) : Colors.purple.shade50,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Iconsax.link, color: Colors.purple, size: 20),
              ),
              title: const Text('Input Photo URL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              onTap: () {
                Navigator.pop(ctx);
                _showInputPhotoUrlModal(context, controller);
              },
            ),
            if (controller.driver.value?.profilePicture.isNotEmpty == true) ...[
              const Divider(height: 12),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: dark ? Colors.red.withValues(alpha: 0.16) : Colors.red.shade50,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Iconsax.trash, color: Colors.red, size: 20),
                ),
                title: const Text('Remove Photo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.red)),
                onTap: () {
                  Navigator.pop(ctx);
                  controller.removeProfilePicture();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showInputPhotoUrlModal(BuildContext context, DriverProfileController controller) {
    final urlCtrl = TextEditingController(text: controller.driver.value?.profilePicture ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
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
              child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Icon(Iconsax.link, color: AvailColors.primary, size: 22),
                SizedBox(width: 10),
                Text('Input Profile Photo URL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Text('Paste a direct web image link to set as your profile photo:', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
            const SizedBox(height: 16),
            TextField(
              controller: urlCtrl,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Image URL (https://...)',
                prefixIcon: const Icon(Iconsax.link),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 20),
            Obx(
              () => SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: controller.isSaving.value
                      ? null
                      : () async {
                          final url = urlCtrl.text.trim();
                          if (url.isEmpty) return;

                          final success = await controller.updateProfilePictureUrl(url);
                          if (success && ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                        },
                  icon: controller.isSaving.value
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : const Icon(Iconsax.tick_circle, color: Colors.black, size: 18),
                  label: Text(
                    controller.isSaving.value ? 'Saving...' : 'Save Photo URL',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AvailColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInputLicenseModal(BuildContext context, DriverProfileController controller, String currentLicense) {
    final licenseCtrl = TextEditingController(text: currentLicense);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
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
              child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
            ),
            const SizedBox(height: 16),
            const Row(
              children: [
                Icon(Iconsax.card_pos, color: AvailColors.primary, size: 22),
                SizedBox(width: 10),
                Text('Commercial Driving License No.', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Input your official Commercial Driving License number for tracking and official verification:',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: licenseCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'License Number (e.g. DL-98240-GH)',
                prefixIcon: const Icon(Iconsax.card_pos),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 20),
            Obx(
              () => SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: controller.isSaving.value
                      ? null
                      : () async {
                          final lic = licenseCtrl.text.trim();
                          if (lic.isEmpty) return;

                          final success = await controller.updateLicenseNumber(lic);
                          if (success && ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                        },
                  icon: controller.isSaving.value
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : const Icon(Iconsax.tick_circle, color: Colors.black, size: 18),
                  label: Text(
                    controller.isSaving.value ? 'Saving...' : 'Save License Number',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AvailColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditProfileModal(BuildContext context, DriverProfileController controller, DriverModel? driver) {
    final isBusiness = driver?.isBusiness ?? false;
    final companyNameCtrl = TextEditingController(text: driver?.companyName ?? '');
    final regNoCtrl = TextEditingController(text: driver?.registrationNumber ?? '');
    final addressCtrl = TextEditingController(text: driver?.businessAddress ?? '');
    final firstNameCtrl = TextEditingController(text: driver?.firstName ?? '');
    final lastNameCtrl = TextEditingController(text: driver?.lastName ?? '');
    final phoneCtrl = TextEditingController(text: driver?.phoneNumber ?? '');
    final plateCtrl = TextEditingController(text: driver?.licensePlate ?? '');
    final dLicCtrl = TextEditingController(text: driver?.licenseNumber ?? '');
    final modelCtrl = TextEditingController(text: driver?.vehicleModel ?? '');
    String selectedVehicleType = driver?.vehicleType.isNotEmpty == true ? driver!.vehicleType : 'truck';

    final vehicleTypes = ['truck', 'container', 'van', 'car', 'motor'];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10))),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Icon(isBusiness ? Iconsax.buildings : Iconsax.user_edit, color: AvailColors.primary, size: 22),
                        const SizedBox(width: 10),
                        Text(
                          isBusiness ? 'Edit Company Fleet Profile' : 'Edit Driver & Vehicle Profile',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (isBusiness) ...[
                      TextField(
                        controller: companyNameCtrl,
                        decoration: InputDecoration(
                          labelText: 'Company Legal Name',
                          prefixIcon: const Icon(Iconsax.buildings),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: regNoCtrl,
                        decoration: InputDecoration(
                          labelText: 'Business Reg / Tax ID (TIN)',
                          prefixIcon: const Icon(Iconsax.card),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: addressCtrl,
                        decoration: InputDecoration(
                          labelText: 'Headquarters / Office Address',
                          prefixIcon: const Icon(Iconsax.location),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: firstNameCtrl,
                            decoration: InputDecoration(
                              labelText: isBusiness ? 'Contact First Name' : 'First Name',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: lastNameCtrl,
                            decoration: InputDecoration(
                              labelText: isBusiness ? 'Contact Last Name' : 'Last Name',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: isBusiness ? 'Official Phone Number' : 'Phone Number',
                        prefixIcon: const Icon(Iconsax.call),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!isBusiness) ...[
                      TextField(
                        controller: dLicCtrl,
                        decoration: InputDecoration(
                          labelText: 'Commercial Driving License No.',
                          prefixIcon: const Icon(Iconsax.card_pos),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: plateCtrl,
                        decoration: InputDecoration(
                          labelText: 'License Plate Number',
                          prefixIcon: const Icon(Iconsax.driver),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: modelCtrl,
                        decoration: InputDecoration(
                          labelText: 'Vehicle Model & Make',
                          prefixIcon: const Icon(Iconsax.truck_fast),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text('Select Vehicle Category', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: vehicleTypes.map((v) {
                          final isSelected = selectedVehicleType.toLowerCase() == v.toLowerCase();
                          final isDarkModal = Theme.of(context).brightness == Brightness.dark;
                          return ChoiceChip(
                            label: Text(
                              v.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.black : (isDarkModal ? Colors.white : Colors.black87),
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AvailColors.primary,
                            backgroundColor: isDarkModal ? const Color(0xFF1E293B) : Colors.grey.shade100,
                            onSelected: (_) => setModalState(() => selectedVehicleType = v),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Obx(
                      () => SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: controller.isSaving.value
                              ? null
                              : () async {
                                  final fn = firstNameCtrl.text.trim();
                                  final ln = lastNameCtrl.text.trim();
                                  final ph = phoneCtrl.text.trim();
                                  final lp = plateCtrl.text.trim();
                                  final dl = dLicCtrl.text.trim();
                                  final vm = modelCtrl.text.trim();
                                  final comp = companyNameCtrl.text.trim();
                                  final reg = regNoCtrl.text.trim();
                                  final addr = addressCtrl.text.trim();

                                  if (fn.isEmpty || ph.isEmpty) return;

                                  final success = await controller.updateProfileDetails(
                                    firstName: fn,
                                    lastName: ln,
                                    phone: ph,
                                    licensePlate: isBusiness ? '' : lp,
                                    licenseNumber: isBusiness ? '' : dl,
                                    vehicleModel: isBusiness ? '' : vm,
                                    vehicleType: isBusiness ? 'fleet' : selectedVehicleType,
                                    companyName: isBusiness ? comp : null,
                                    registrationNumber: isBusiness ? reg : null,
                                    businessAddress: isBusiness ? addr : null,
                                  );

                                  if (success && ctx.mounted) {
                                    Navigator.pop(ctx);
                                  }
                                },
                          icon: controller.isSaving.value
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                              : const Icon(Iconsax.tick_circle, color: Colors.black, size: 18),
                          label: Text(
                            controller.isSaving.value ? 'Saving...' : 'Save Profile Changes',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AvailColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showSignOutConfirmation(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Iconsax.logout, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Text('Sign Out Account', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          'Are you sure you want to sign out of your driver account?',
          style: TextStyle(fontSize: 13, color: dark ? Colors.grey.shade300 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final authRepo = Get.find<AuthenticationRepository>();
              await authRepo.logout();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
            child: const Text('Sign Out', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
