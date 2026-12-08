import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:truck_booking_drivers/utils/constants/image_strings.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';

class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'About Haujzo Pro',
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
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Brand Hero Card
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
            decoration: BoxDecoration(
              gradient: AvailColors.navyGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AvailColors.secondary.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: dark ? Border.all(color: const Color(0xFF334155)) : null,
                  ),
                  child: Image.asset(
                    AvailImages.appLogo,
                    width: 210,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Iconsax.truck_fast, size: 40, color: AvailColors.primary),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'HAUJZO PRO',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Driver & Fleet Carrier Edition',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white70),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: AvailColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Version 1.0.10+16 • Build 2026.12',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          _buildInfoCard(
            dark: dark,
            title: 'Our Mission',
            icon: Iconsax.radar_2,
            content:
                'To power reliable commercial road freight by connecting verified independent truck drivers and corporate fleet carriers with verified cargo loads, transparent distance-tiered rates, real-time route telematics, and automated digital settlements.',
          ),

          const SizedBox(height: 12),

          // 3-Tier Ecosystem
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Iconsax.element_3, color: dark ? AvailColors.primary : AvailColors.secondary, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      'The Haujzo Freight Ecosystem',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: dark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildEcosystemItem(
                  dark: dark,
                  tag: 'Haujzo Pro',
                  role: 'Drivers & Fleet Carriers',
                  desc:
                      'Used by independent owner-operators, corporate fleet managers, and company roster drivers to accept loads, navigate with 3D voice guidance, coordinate in trip chat, and settle earnings/commissions.',
                  color: AvailColors.primary,
                ),
                const Divider(height: 20),
                _buildEcosystemItem(
                  dark: dark,
                  tag: 'Haujzo',
                  role: 'Shippers & Cargo Owners',
                  desc:
                      'Used by businesses, importers, and individuals to book verified commercial trucks, attach waybills/manifests, track shipments live, and pay securely online or on delivery.',
                  color: dark ? Colors.blue.shade400 : Colors.blue.shade700,
                ),
                const Divider(height: 20),
                _buildEcosystemItem(
                  dark: dark,
                  tag: 'Haujzo Portal',
                  role: 'Operations & Compliance Hub',
                  desc:
                      'Central dispatch & compliance hub managing dual-gate KYC/KYB approvals, live road corridor rates, fleet safety audits, and 24/7 incident/dispute resolution.',
                  color: dark ? Colors.purple.shade300 : Colors.purple.shade700,
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Core Technology Capabilities
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Iconsax.cpu_setting, color: dark ? AvailColors.primary : AvailColors.secondary, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      'Core Platform Capabilities',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: dark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _capRow(dark, Iconsax.routing, '3D Voice Navigation & Traffic', 'Google Directions traffic routing with Google Maps, Waze, and offline corridor fallback.'),
                _capRow(dark, Iconsax.shield_tick, 'Didit KYC/KYB + Operations Gate', 'Biometric facial liveness, ID/CDL checks, and corporate carrier verification.'),
                _capRow(dark, Iconsax.wallet_check, 'Paystack & Official PDF Receipts', 'Instant Mobile Money / Card settlements, multi-currency display, and downloadable PDF receipts.'),
                _capRow(dark, Iconsax.buildings, 'Corporate Fleet Roster Hub', 'Multi-truck management, roster driver PIN login, and direct job delegation.'),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Quick Legal Shortcuts
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Get.toNamed(AvailRoutes.termsOfService),
                  icon: Icon(Iconsax.document_text, size: 16, color: dark ? Colors.white : AvailColors.secondary),
                  label: Text('Terms', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: dark ? Colors.white : AvailColors.secondary)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Get.toNamed(AvailRoutes.privacyPolicy),
                  icon: Icon(Iconsax.shield_security, size: 16, color: dark ? Colors.white : AvailColors.secondary),
                  label: Text('Privacy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: dark ? Colors.white : AvailColors.secondary)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Get.toNamed(AvailRoutes.helpSupport),
                  icon: Icon(Iconsax.support, size: 16, color: dark ? Colors.white : AvailColors.secondary),
                  label: Text('Support', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: dark ? Colors.white : AvailColors.secondary)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _capRow(bool dark, IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: dark ? AvailColors.primary.withValues(alpha: 0.15) : AvailColors.orangeSurface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: AvailColors.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: dark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard({
    required bool dark,
    required String title,
    required IconData icon,
    required String content,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AvailColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: dark ? AvailColors.primary : AvailColors.secondary, size: 18),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: dark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            content,
            style: TextStyle(
              fontSize: 12.5,
              color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEcosystemItem({
    required bool dark,
    required String tag,
    required String role,
    required String desc,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(top: 6, right: 10),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(tag, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color)),
                  const SizedBox(width: 8),
                  Text('($role)', style: TextStyle(fontSize: 12, color: dark ? Colors.grey.shade400 : Colors.grey, fontWeight: FontWeight.w500)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 12.2,
                  color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
                  height: 1.38,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
