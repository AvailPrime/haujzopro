import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../data/repositories/support/support_config_repository.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Privacy Policy & Telematics Notice',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 17,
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
          // Header Summary Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AvailColors.navyGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: AvailColors.secondary.withValues(alpha: 0.25),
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
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AvailColors.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Iconsax.shield_tick, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Haujzo Pro Data Privacy Policy',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15.5,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Effective: Nov 17, 2026 • Google Play, Act 843 & GDPR',
                            style: TextStyle(color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'This Privacy Policy explains how Haujzo Pro collects, uses, streams, stores, and protects personal credentials, identity biometrics, financial records, audio/photo communications, and geolocation telematics for independent drivers, corporate fleet carriers, and company roster drivers.',
                  style: TextStyle(color: Colors.white70, fontSize: 12.2, height: 1.45),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 1. PROMINENT BACKGROUND LOCATION DISCLOSURE (GOOGLE PLAY DATA SAFETY)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: dark ? Colors.amber.withValues(alpha: 0.12) : Colors.amber.shade50,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: dark ? Colors.amber.withValues(alpha: 0.4) : Colors.amber.shade400,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Iconsax.location_cross,
                      color: dark ? Colors.amber.shade300 : Colors.amber.shade900,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Prominent Disclosure: Live Location Telematics',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: dark ? Colors.amber.shade300 : Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Haujzo Pro collects precise and approximate location data (ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION) while you use the app to enable real-time freight matching, live shipper shipment tracking, turn-by-turn navigation, geofence arrival verification, and dispute telemetry.\n\n'
                  '• When Collection Occurs: Live GPS coordinates, speed, and heading/bearing are streamed via Firebase Realtime Database and Cloud Firestore only when you are toggled "Online" or actively executing an assigned freight booking while using the app.\n'
                  '• Who Receives Your Location: Your live map pin, vehicle plate, and ETA are visible to the booking Shipper (on the Haujzo Shipper app), your Corporate Fleet Manager (if applicable), and Haujzo Portal operations controllers.\n'
                  '• When Collection Stops: Location streaming halts once you toggle "Offline" with no active trips remaining, or revoke location permission in device settings.',
                  style: TextStyle(
                    fontSize: 12.2,
                    color: dark ? Colors.amber.shade100 : Colors.brown.shade900,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          _buildDataCard(
            dark: dark,
            title: '1. Identity, Commercial License & Didit Biometric KYC/KYB',
            icon: Iconsax.user_tag,
            body:
                'We collect your legal name, email, phone number, profile photo, vehicle make/model/plate, Commercial Driver\'s License (CDL) number, license class, expiry date, and National ID/Passport details (or Corporate Registration/Tax ID and HQ address for Fleet Carriers).\n\n'
                'Through our integration with Didit Protocol (verification.didit.me), we process ID document images and 3D biometric facial liveness scans solely for identity verification, anti-impersonation, and regulatory compliance. Verification decisions and audit webhooks are stored securely for operations compliance.',
          ),

          _buildDataCard(
            dark: dark,
            title: '2. Camera, Microphone (Voice Notes) & Cargo Photos',
            icon: Iconsax.camera,
            body:
                '• Camera & Photo Library (CAMERA): Used only when you actively capture or upload your profile photo, complete Didit identity/document scans, or share cargo/waybill photos in Trip Chat.\n'
                '• Microphone (RECORD_AUDIO): Used strictly when you press and hold to record voice notes inside Trip Chat for shipper/receiver coordination. Audio clips are uploaded to encrypted Firebase Storage and accessible only to trip participants and Haujzo Portal dispute reviewers. Haujzo Pro NEVER records audio passively or in the background.',
          ),

          _buildDataCard(
            dark: dark,
            title: '3. Route Telematics, Geofencing & Anti-Fraud Telemetry',
            icon: Iconsax.routing_2,
            body:
                'During active bookings, Haujzo Pro records route coordinates, distance traveled, ETA trajectories, and geofence entry/exit events at pickup, intermediate stops, and dropoff terminals. This telemetry is used to validate sequential stage transitions, detect GPS spoofing, substantiate demurrage reviews, and resolve cargo claims.',
          ),

          _buildDataCard(
            dark: dark,
            title: '4. Payout Wallets, Paystack Settlements & Tax Ledgers',
            icon: Iconsax.card_pos,
            body:
                'We store your saved Mobile Money payout details (network provider, registered account name, and phone number) and transaction ledgers (gross fare, platform commission, net payout, commission settlements, and Official Freight Delivery Receipt PDFs).\n\n'
                'Online commission settlements and checkout flows are processed by Paystack under PCI-DSS security standards. Haujzo never collects or stores your raw Mobile Money PIN, card CVV, or full card credentials.',
          ),

          _buildDataCard(
            dark: dark,
            title: '5. Third-Party Processors & Controlled Data Sharing',
            icon: Iconsax.share,
            body:
                'We share only necessary operational data with:\n'
                '• Cargo Shippers (Haujzo App): First name, profile photo, rating, phone contact, truck details, and live trip GPS.\n'
                '• Corporate Fleet Operators: Assigned truck/driver status and active trip progress for fleet roster drivers.\n'
                '• Core Service Providers: Google Firebase (Auth, Firestore, Realtime DB, Cloud Storage, Functions, Messaging), Google Maps Platform (Maps & Directions), Didit Protocol (KYC/KYB), Paystack (Payments), and currency exchange rate APIs.\n'
                '• Legal Authorities: Where required by valid court order, law enforcement inquiry, or contraband/accident investigation.',
          ),

          _buildDataCard(
            dark: dark,
            title: '6. Data Retention, Legal Archival & Fraud Prevention',
            icon: Iconsax.archive_tick,
            body:
                'We retain your active account profile while you operate on Haujzo Pro. Even after permanent account deletion, Haujzo legally retains or anonymizes completed freight manifests, official PDF receipts, Paystack settlement records, dispute logs, and fraud/ban identifiers for statutory tax, commercial transport, and anti-fraud compliance periods.',
          ),

          Obx(() {
            final cfg = SupportConfigRepository.instance.supportConfig.value;
            return _buildDataCard(
              dark: dark,
              title: '7. Your Privacy Rights & In-App Account Deletion',
              icon: Iconsax.trash,
              body:
                  'You may inspect, update, or permanently delete your Haujzo Pro account directly inside the app at any time once you pass the Pre-Deletion Clearance Check (no active freight trips and no unsettled platform commission balances). Your sign-in credentials, profile photo, saved payout wallets, push tokens, and live GPS tracking are deleted immediately.\n\n'
                  'Data Protection & Support Contact:\n'
                  'Privacy / DPO Email: privacy@haujzo.com\n'
                  'Support Email: ${cfg.supportEmail}\n'
                  'Support Desk: ${cfg.supportPhone}\n'
                  'Emergency Line: ${cfg.emergencyNumber}',
            );
          }),

          const SizedBox(height: 8),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Get.toNamed(AvailRoutes.accountDeletion),
              icon: const Icon(Iconsax.user_remove, color: Colors.red, size: 18),
              label: const Text(
                'Go to Delete Account',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: BorderSide(color: dark ? Colors.red.withValues(alpha: 0.5) : Colors.red.shade300),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildDataCard({
    required bool dark,
    required String title,
    required IconData icon,
    required String body,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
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
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: dark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            body,
            style: TextStyle(
              fontSize: 12.3,
              color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
              height: 1.48,
            ),
          ),
        ],
      ),
    );
  }
}
