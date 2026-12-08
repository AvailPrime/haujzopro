import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../data/services/driver_preferences_service.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../shop/controllers/driver_earnings_controller.dart';
import '../../controllers/driver_profile_controller.dart';
import '../../controllers/localization_controller.dart';
import '../../widgets/driver_availability_card.dart';

class DriverSettingsScreen extends StatelessWidget {
  const DriverSettingsScreen({super.key});

  bool get _isCompanyDriver => GetStorage().read('is_company_driver') == true;

  @override
  Widget build(BuildContext context) {
    final prefs = DriverPreferencesService.instance;
    final profileCtrl = Get.isRegistered<DriverProfileController>()
        ? Get.find<DriverProfileController>()
        : Get.put(DriverProfileController(), permanent: true);

    final isDesktop = SiteLayout.isDesktop(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      drawer: isDesktop ? const WebDrawer() : null,
      appBar: AppBar(
        title: Text(
          'Settings & Preferences',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: dark ? Colors.white : Colors.black87,
          ),
        ),
        backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Iconsax.arrow_left, color: dark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ResponsiveContentContainer(
        maxWidth: 900,
        child: Obx(
          () => ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          children: [
            // 0. Account Summary Banner
            _buildAccountContextCard(profileCtrl),

            const SizedBox(height: 16),

            // 0.5 Duty & Online Availability Toggle
            _buildSectionHeader('Availability & Duty Status', Iconsax.radar_2),
            const DriverAvailabilityCard(),

            const SizedBox(height: 20),

            // 1. Currency & Wallet
            _buildSectionHeader('Currency & Wallet', Iconsax.global),
            _buildCard([
              Obx(() {
                final loc = LocalizationController.instance;
                return _buildSettingTile(
                  icon: Iconsax.money_change,
                  iconColor: AvailColors.primary,
                  title: 'Display Currency',
                  subtitle:
                      'Active: ${loc.selectedCurrency.value} (${loc.selectedCurrencySymbol.value}) • Paystack settles in GHS',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: dark ? AvailColors.primary.withValues(alpha: 0.18) : AvailColors.orangeSurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      loc.selectedCurrency.value,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.5,
                        color: AvailColors.primary,
                      ),
                    ),
                  ),
                  onTap: () => loc.showCurrencyPicker(context),
                );
              }),
              if (!_isCompanyDriver) ...[
                const Divider(height: 1),
                _buildSettingTile(
                  icon: Iconsax.wallet_3,
                  iconColor: Colors.green,
                  title: 'Payout & Settlement Wallet',
                  subtitle: 'Manage MTN, Telecel & AirtelTigo Mobile Money accounts',
                  trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                  onTap: () => Get.toNamed(AvailRoutes.paymentMethods),
                ),
              ],
            ]),

            const SizedBox(height: 20),

            // 2. Navigation & GPS Telematics
            _buildSectionHeader('Navigation & Telematics', Iconsax.routing),
            _buildCard([
              _buildSettingTile(
                icon: Iconsax.map_1,
                iconColor: Colors.teal,
                title: 'Navigation & GPS Controls',
                subtitle:
                    '${prefs.preferredMapNav.value} • High-Accuracy: ${prefs.highAccuracyGps.value ? "On" : "Balanced"} • Voice: ${prefs.voiceGuidance.value ? "On" : "Muted"}',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.navigationSettings),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: _iconBadge(Iconsax.location, Colors.blue),
                title: const Text(
                  'High-Accuracy Telematics',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Continuous GPS updates for geofence verification & live shipper ETAs',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
                value: prefs.highAccuracyGps.value,
                activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                activeThumbColor: AvailColors.primary,
                onChanged: prefs.setHighAccuracyGps,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: _iconBadge(Iconsax.volume_high, Colors.amber.shade800),
                title: const Text(
                  'Voice Turn-by-Turn Guidance',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Spoken navigation cues during active freight deliveries',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
                value: prefs.voiceGuidance.value,
                activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                activeThumbColor: AvailColors.primary,
                onChanged: prefs.setVoiceGuidance,
              ),
            ]),

            const SizedBox(height: 20),

            // 3. Dispatch & Sound Alerts
            _buildSectionHeader('Dispatch & Sound Alerts', Iconsax.notification_bing),
            _buildCard([
              _buildSettingTile(
                icon: Iconsax.notification_status,
                iconColor: Colors.orange,
                title: 'Alert & Notification Center',
                subtitle:
                    'Dispatch Chime: ${prefs.loudDispatchAlerts.value ? "Loud" : "Silent"} • Haptics: ${prefs.vibrationAlerts.value ? "On" : "Off"}',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.dispatchAlertsSettings),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: _iconBadge(Iconsax.notification_1, Colors.orange),
                title: const Text(
                  'Loud Load Dispatch Chime',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Spoken & audible alert when a new load offer or assignment arrives',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
                value: prefs.loudDispatchAlerts.value,
                activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                activeThumbColor: AvailColors.primary,
                onChanged: prefs.setLoudDispatchAlerts,
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: _iconBadge(Iconsax.mobile, Colors.purple),
                title: const Text(
                  'Haptic Vibration Alerts',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Vibrate phone on booking offers, map interactions, and urgent alerts',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
                value: prefs.vibrationAlerts.value,
                activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                activeThumbColor: AvailColors.primary,
                onChanged: prefs.setVibrationAlerts,
              ),
            ]),

            const SizedBox(height: 20),

            // 4. Security, Verification & Offline Data
            _buildSectionHeader('Security, KYC & Offline Data', Iconsax.security_user),
            _buildCard([
              _buildSettingTile(
                icon: Iconsax.verify,
                iconColor: Colors.indigo,
                title: 'Identity & Compliance Verification',
                subtitle: 'Didit KYC/KYB, CDL validity & Haujzo Operations status',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.verification),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.key,
                iconColor: Colors.deepOrange,
                title: 'Password & Sign-In Security',
                subtitle: _isCompanyDriver
                    ? 'Company PIN managed by your Corporate Fleet Manager'
                    : 'Send a secure Firebase password reset link to your email',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => _showChangePasswordDialog(context),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.folder_connection,
                iconColor: Colors.cyan,
                title: 'Offline Corridors, FX Sync & Cache',
                subtitle: 'Manage cached active trips, exchange rates & temporary storage',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.dataOfflineSettings),
              ),
            ]),

            const SizedBox(height: 20),

            // 5. Legal, Compliance & Support (Main Focus)
            _buildSectionHeader('Legal, Compliance & Support', Iconsax.shield_tick),
            _buildCard([
              _buildSettingTile(
                icon: Iconsax.document_text,
                iconColor: Colors.blueAccent,
                title: 'Terms of Service & Carrier Agreements',
                subtitle: 'Driver, Fleet Carrier, Cargo/Demurrage & Anti-Fraud rules',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.termsOfService, arguments: 0),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.box_tick,
                iconColor: Colors.green.shade700,
                title: 'Cargo Custody, POD & Demurrage Policy',
                subtitle: 'Inspection presumptions, conditional detention & claims',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.termsOfService, arguments: 2),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.shield_cross,
                iconColor: Colors.red.shade700,
                title: 'Zero-Tolerance & Anti-Fraud Rules',
                subtitle: 'GPS spoofing, off-platform ban & 90-day hold policy',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.termsOfService, arguments: 3),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.shield_security,
                iconColor: Colors.teal,
                title: 'Privacy Policy & Telematics Disclosures',
                subtitle: 'Precise GPS, camera/voice notes, Didit & Paystack notice',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.privacyPolicy),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.support,
                iconColor: Colors.orange,
                title: 'Support Center, 24/7 Hotline & Tickets',
                subtitle: 'Road emergencies, in-app ticket dispatch & operational FAQs',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.helpSupport),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.info_circle,
                iconColor: Colors.purple,
                title: 'About Haujzo Pro Ecosystem',
                subtitle: 'Driver & Carrier Edition v1.0.10+16 (Build 2026.12)',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.aboutUs),
              ),
            ]),

            const SizedBox(height: 20),

            // 6. Account Actions
            _buildSectionHeader('Account Actions', Iconsax.profile_delete),
            _buildCard([
              _buildSettingTile(
                icon: Iconsax.user_remove,
                iconColor: Colors.red,
                title: 'Delete Account',
                subtitle: 'Permanently delete your Haujzo Pro account & personal data',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => Get.toNamed(AvailRoutes.accountDeletion),
              ),
              const Divider(height: 1),
              _buildSettingTile(
                icon: Iconsax.logout,
                iconColor: Colors.red.shade800,
                title: 'Sign Out Account',
                subtitle: 'Safely go offline and sign out of Haujzo Pro',
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
                onTap: () => _showSignOutConfirmation(context),
              ),
            ]),

            const SizedBox(height: 28),

            // Footer
            Center(
              child: Column(
                children: [
                  Text(
                    'Haujzo Pro • Commercial Freight Logistics Platform',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'v1.0.10+16 (Build 2026.12) • com.haujzopro.app',
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildAccountContextCard(DriverProfileController profileCtrl) {
    final storage = GetStorage();
    final driver = profileCtrl.driver.value;
    final isBusiness = driver?.isBusiness ?? false;
    final roleLabel = _isCompanyDriver
        ? 'Company Roster Driver'
        : (isBusiness ? 'Corporate Fleet Carrier' : 'Independent Owner-Operator');
    final displayName = _isCompanyDriver
        ? (storage.read('company_driver_name') ?? 'Fleet Driver').toString()
        : (isBusiness && (driver?.companyName.isNotEmpty ?? false)
            ? driver!.companyName
            : (driver?.fullName.trim().isNotEmpty == true ? driver!.fullName : 'Haujzo Pro Driver'));
    final contact = _isCompanyDriver
        ? (storage.read('company_driver_phone') ?? '').toString()
        : (driver?.email.isNotEmpty == true ? driver!.email : (driver?.phoneNumber ?? ''));

    final rawPhotoUrl = (driver?.profilePicture ?? '').trim();
    final authPhotoUrl = (FirebaseAuth.instance.currentUser?.photoURL ?? '').trim();
    final photoUrl = rawPhotoUrl.isNotEmpty
        ? rawPhotoUrl
        : (!_isCompanyDriver ? authPhotoUrl : '');

    final canWork = driver?.canWork ?? false;
    final commOwed = Get.isRegistered<DriverEarningsController>()
        ? Get.find<DriverEarningsController>().commissionOwed.value
        : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AvailColors.navyGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AvailColors.secondary.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildAccountAvatar(
                photoUrl: photoUrl,
                displayName: displayName,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$roleLabel${contact.isNotEmpty ? " • $contact" : ""}',
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _statusPill(
                canWork ? 'Dispatch Ready' : 'Verification Pending',
                canWork ? Colors.greenAccent : Colors.orangeAccent,
              ),
              if (commOwed > 0.005)
                _statusPill(
                  'Fee Due: ${AvailFormatter.formatCurrency(commOwed)}',
                  Colors.redAccent,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAccountAvatar({
    required String photoUrl,
    required String displayName,
  }) {
    final trimmedUrl = photoUrl.trim();
    final hasValidUrl =
        trimmedUrl.startsWith('http://') || trimmedUrl.startsWith('https://');
    final initial =
        displayName.trim().isNotEmpty ? displayName.trim()[0].toUpperCase() : 'H';

    Widget initialFallback() => Center(
          child: Text(
            initial,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        );

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AvailColors.primary,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      child: ClipOval(
        child: hasValidUrl
            ? CachedNetworkImage(
                imageUrl: trimmedUrl,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                placeholder: (ctx, url) => const Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                ),
                errorWidget: (ctx, url, err) => initialFallback(),
              )
            : initialFallback(),
      ),
    );
  }

  Widget _statusPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10.5),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Builder(builder: (ctx) {
      final dark = Theme.of(ctx).brightness == Brightness.dark;
      return Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(
          children: [
            Icon(icon, size: 15, color: AvailColors.primary),
            const SizedBox(width: 8),
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: dark ? Colors.grey.shade400 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildCard(List<Widget> children) {
    return Builder(builder: (ctx) {
      final dark = Theme.of(ctx).brightness == Brightness.dark;
      return Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.2 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );
    });
  }

  Widget _iconBadge(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: _iconBadge(icon, iconColor),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontFamily: 'Poppins',
          fontSize: 13.5,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(
          fontSize: 11.5,
          fontFamily: 'Poppins',
          color: Colors.grey,
        ),
      ),
      trailing: trailing,
    );
  }

  void _showChangePasswordDialog(BuildContext context) {
    if (_isCompanyDriver) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text(
            'Company Driver Credentials',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          content: const Text(
            'You are signed in as a Company Roster Driver using your Corporate Fleet PIN. Please contact your Fleet Manager to reset or update your login PIN.',
            style: TextStyle(fontSize: 13, height: 1.45),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(backgroundColor: AvailColors.secondary),
              child: const Text('Understood', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
      return;
    }

    final email = AuthenticationRepository.instance.authUser?.email ?? '';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Reset Account Password',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          email.isNotEmpty
              ? 'A secure password reset link will be sent to your registered email address:\n\n$email'
              : 'Please contact Haujzo Portal support to update your account password.',
          style: const TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          if (email.isNotEmpty)
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
                  Get.snackbar(
                    'Reset Email Sent',
                    'Please check your inbox ($email) to update your password.',
                    snackPosition: SnackPosition.BOTTOM,
                    backgroundColor: Colors.green,
                    colorText: Colors.white,
                  );
                } catch (e) {
                  Get.snackbar(
                    'Notice',
                    'Unable to send reset email: $e',
                    snackPosition: SnackPosition.BOTTOM,
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: AvailColors.primary),
              child: const Text(
                'Send Reset Link',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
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
          'Signing out will set your dispatch status to Offline. Active bookings remain saved to your account.',
          style: TextStyle(fontSize: 13, color: dark ? Colors.grey.shade300 : Colors.black87, height: 1.4),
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
