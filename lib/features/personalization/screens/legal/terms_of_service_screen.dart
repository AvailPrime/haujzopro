import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../utils/constants/colors.dart';

class TermsOfServiceScreen extends StatefulWidget {
  final int initialTabIndex;
  const TermsOfServiceScreen({super.key, this.initialTabIndex = 0});

  @override
  State<TermsOfServiceScreen> createState() => _TermsOfServiceScreenState();
}

class _TermsOfServiceScreenState extends State<TermsOfServiceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    final int targetIndex =
        (Get.arguments is int) ? (Get.arguments as int) : widget.initialTabIndex;
    _tabController =
        TabController(length: 4, vsync: this, initialIndex: targetIndex.clamp(0, 3));
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Terms of Service & Agreements',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 17.5,
            color: dark ? Colors.white : Colors.black87,
          ),
        ),
        backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Iconsax.arrow_left, color: dark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.of(context).pop(),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: dark ? AvailColors.primary : AvailColors.secondary,
          unselectedLabelColor: dark ? Colors.grey.shade400 : Colors.grey,
          indicatorColor: AvailColors.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          tabs: const [
            Tab(icon: Icon(Iconsax.user, size: 17), text: 'Driver & Platform'),
            Tab(icon: Icon(Iconsax.truck_fast, size: 17), text: 'Fleet Carrier'),
            Tab(icon: Icon(Iconsax.box_tick, size: 17), text: 'Cargo & Demurrage'),
            Tab(icon: Icon(Iconsax.shield_cross, size: 17), text: 'Anti-Fraud & Rules'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDriverPlatformTerms(dark),
          _buildFleetCarrierTerms(dark),
          _buildCargoDemurrageTerms(dark),
          _buildAntiFraudRulesTerms(dark),
        ],
      ),
    );
  }

  /// TAB 1: DRIVER & GENERAL PLATFORM TERMS
  Widget _buildDriverPlatformTerms(bool dark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildLegalHeaderCard(
          title: 'Haujzo Pro Driver & Carrier Master Terms',
          version: 'Version 2.0 • Effective: November 17, 2026',
          summary:
              'Binding commercial agreement governing individual owner-operators, drivers, and carriers accessing freight dispatch, telematics, and settlement tools on Haujzo Pro.',
          accent: AvailColors.primary,
        ),
        const SizedBox(height: 14),
        _buildSectionCard(
          dark: dark,
          title: '1. Technology Marketplace Role (Not a Motor Carrier)',
          icon: Iconsax.hierarchy,
          content:
              'Haujzo ("Platform") provides digital freight-matching, GPS telematics, invoicing, and payment settlement software connecting cargo shippers (via the Haujzo Shipper app) with independent commercial drivers and fleet carriers (via Haujzo Pro). Haujzo is strictly a technology intermediary—NOT a motor carrier of record, freight forwarder, customs broker, bailee, or insurer. Haujzo never takes physical possession, custody, or title to any cargo.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '2. Independent Contractor Status & Sole Obligations',
          icon: Iconsax.briefcase,
          content:
              'You operate strictly as an independent commercial transport contractor (or employee/agent of an independent Fleet Carrier), and NOT as an employee, agent, partner, or joint venturer of Haujzo. You have no authority to bind Haujzo. You are solely responsible for all vehicle fuel, maintenance, road tolls, weighbridge/axle fines, haulage permits, commercial motor insurance, income taxes, social security, and statutory levies.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '3. Dual-Gate Eligibility, Didit KYC & Discretionary Access',
          icon: Iconsax.verify,
          content:
              'To go online and accept bookings, you must hold an active, unexpired Commercial Driver\'s License (CDL) matching your truck class, valid National ID or Passport, vehicle registration, roadworthiness certificate, and motor insurance. You expressly consent to automated biometric liveness and ID/KYB checks via Didit Protocol AND manual operational review by Haujzo Portal.\n\n'
              'Haujzo reserves sole, unilateral discretion to decline, suspend, throttle, or revoke your account access at any time—including automatically when your license or ID document expires—without liability for lost earnings.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '4. Dynamic Tiered Commission & Rate Binding',
          icon: Iconsax.percentage_circle,
          content:
              'Freight fares and platform commission percentages are calculated dynamically by the Platform Pricing Engine based on vehicle category, cargo profile, route distance tier (e.g., Intra-City <=50 km: 15%, Medium 50–200 km: 15%, Long Haul 200–500 km: 12%, Interstate >500 km: 10%, subject to live platform schedule updates), and applicable road allowances.\n\n'
              'By tapping to accept a booking in Haujzo Pro, you irrevocably agree to the displayed gross fare, platform commission percentage, and net payout for that trip.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '5. Paid Online vs. Cash-on-Delivery (COD) & Fiduciary Trust',
          icon: Iconsax.wallet_money,
          content:
              '• Paid Online Bookings (Paystack): When a trip is marked "Paid Online", the shipper has already settled the fare through Paystack. You are STRICTLY PROHIBITED from requesting or collecting any cash from the shipper or receiver. Collecting cash on an online-paid trip constitutes fraud, triggering immediate permanent deactivation, full clawback, and legal recovery.\n'
              '• Cash on Delivery (COD) Bookings: When collecting gross fare in cash, you collect Haujzo\'s platform commission share solely as a fiduciary collection agent holding those funds in trust for Haujzo. That commission immediately accrues as an enforceable debt ("commissionOwed").\n'
              '• Automatic Dispatch Lock: Whenever commissionOwed exceeds zero, Haujzo Pro automatically restricts your account ("isCommissionBlocked") from accepting new bookings until settled in full via Paystack (Mobile Money or Card/Web Checkout in GHS or applicable settlement currency).',
        ),
        _buildSectionCard(
          dark: dark,
          title: '6. Set-Off, Clawback & Settlement Hold Rights',
          icon: Iconsax.card_slash,
          content:
              'Haujzo expressly reserves the unconditional right to deduct, set off, or claw back any unpaid platform commissions, Paystack chargebacks, reversed transactions, duplicate payouts, verified cargo damage/loss assessments, or contractual penalties from any pending online payouts, wallet balances, or future trip settlements.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '7. Strict Anti-Circumvention & 12-Month Non-Solicitation',
          icon: Iconsax.forbidden_2,
          content:
              'For twelve (12) months following any booking or introduction made through Haujzo, you shall not directly or indirectly solicit, quote, accept, or fulfill off-platform freight shipments for that shipper, consignee, or broker outside Haujzo Pro.\n\n'
              'Breach of this covenant entitles Haujzo to: (a) immediate permanent account termination, (b) forfeiture of any pending unpaid balances as reasonable liquidated damages for platform bypass, and (c) full legal recovery of evaded commissions and enforcement costs.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '8. Geofencing, Sequential Stage Integrity & GPS Telematics',
          icon: Iconsax.location,
          content:
              'Active foreground GPS telematics while online and during assigned trips is a mandatory condition of platform dispatch. Trips must progress strictly sequentially (Confirmed -> On the Way to Pickup -> In Transit -> Delivered) within verified GPS pickup and dropoff geofences. Using mock-location software, GPS spoofers, VPN manipulation, or attempting premature stage completion constitutes material breach and fraud.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '9. Cancellations, Shipper No-Shows & Dispatch Priority',
          icon: Iconsax.close_circle,
          content:
              'Once accepted, cancelling or releasing a job back to the open pool without verifiable force majeure damages shipper trust, degrades your rating and dispatch priority, and may trigger suspension for repeated cancellations. Company roster drivers have no independent authority to cancel company-assigned trips.\n\n'
              'Shipper cancellation or no-show compensation is not automatic; it is granted solely upon Haujzo Portal verification of GPS arrival timestamps, waiting duration, and in-app communication logs.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '10. Broad Indemnification & Limitation of Liability',
          icon: Iconsax.shield_security,
          content:
              'TO THE MAXIMUM EXTENT PERMITTED BY LAW, YOU AGREE TO FULLY DEFEND, INDEMNIFY, AND HOLD HARMLESS HAUJZO, ITS AFFILIATES, OFFICERS, AND DISPATCHERS FROM ALL CLAIMS, LOSSES, CARGO DAMAGE, TRAFFIC ACCIDENTS, BODILY INJURY, DEATH, THIRD-PARTY PROPERTY DAMAGE, CUSTOMS SEIZURES, REGULATORY FINES, OR TAX LIABILITIES ARISING OUT OF YOUR VEHICLE OPERATION, CARGO CARRIAGE, OR BREACH OF THESE TERMS.\n\n'
              'HAUJZO PROVIDES THE PLATFORM "AS IS" AND DISCLAIMS ALL IMPLIED WARRANTIES. HAUJZO SHALL NEVER BE LIABLE FOR INDIRECT, INCIDENTAL, CONSEQUENTIAL, OR LOST-PROFIT DAMAGES. HAUJZO\'S MAXIMUM AGGREGATE LIABILITY SHALL NOT EXCEED THE PLATFORM COMMISSION FEES RETAINED FROM YOUR COMPLETED TRIPS IN THE THREE (3) MONTHS PRECEDING THE CLAIM.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '11. Telemetry Evidence, 14-Day Claim Window & Arbitration',
          icon: Iconsax.judge,
          content:
              'Platform GPS coordinates, geofence entry timestamps, in-app chat/voice notes, digital receipts, and Paystack transaction records constitute conclusive prima facie evidence in any fare, demurrage, or cargo dispute.\n\n'
              'Any billing, commission, or demurrage dispute must be submitted in writing via Support Ticket within fourteen (14) calendar days of trip completion; claims raised thereafter are permanently waived. Unresolved disputes undergo Haujzo Portal Operations adjudication (30 days), followed by binding commercial arbitration.',
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  /// TAB 2: CORPORATE FLEET CARRIER TERMS
  Widget _buildFleetCarrierTerms(bool dark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildNoticeBanner(
          dark: dark,
          title: 'Corporate Fleet & Logistics Carrier Master Agreement',
          subtitle:
              'Governs registered haulage companies, fleet owners, and dispatchers operating multi-truck fleets and roster drivers on Haujzo Pro.',
          icon: Iconsax.buildings,
          color: dark ? const Color(0xFF38BDF8) : AvailColors.secondary,
          bgColor: dark ? const Color(0xFF1E293B) : AvailColors.navySurface,
        ),
        const SizedBox(height: 16),
        _buildSectionCard(
          dark: dark,
          title: '1. Corporate Carrier Authority & Licensing',
          icon: Iconsax.building_4,
          content:
              'The Fleet Manager registering a Corporate Fleet account represents and warrants full legal authority to bind the corporate entity, and certifies that the company holds valid incorporation documents, Tax Identification Number (TIN), commercial haulage permits, and statutory fleet insurance.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '2. Didit KYB & Operations Verification',
          icon: Iconsax.security_card,
          content:
              'Corporate Fleet accounts must pass Didit Protocol Know Your Business (KYB) verification and Haujzo Portal Operations review before dispatching vehicles. Haujzo may request updated corporate filings, insurance certificates, or vehicle roadworthiness documents at any time.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '3. Strict Vicarious & Joint Liability for Roster Drivers & Trucks',
          icon: Iconsax.profile_2user,
          content:
              'The Corporate Fleet Carrier is 100% jointly, severally, and vicariously liable for every act, omission, traffic violation, cargo loss, theft, delay, cash-collection fraud, or misconduct committed by any driver ("fleet_drivers") or vehicle ("trucks") registered under its fleet—including Phone+PIN company roster drivers.\n\n'
              'Any cargo claim, unpaid COD commission, or penalty incurred by a roster driver is directly enforceable against the Fleet Carrier account and its settlements.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '4. Company Roster Driver Controls & Wage Independence',
          icon: Iconsax.user_tick,
          content:
              'Company Roster Drivers logged in via Company Phone + PIN operate exclusively under their Fleet Carrier\'s direction: they do not see open marketplace bookings, cannot accept independent loads, and cannot independently cancel or release assigned trips.\n\n'
              'All financial settlements, payouts, and platform commissions occur strictly between Haujzo and the Corporate Fleet account. Haujzo has zero responsibility or liability for driver wages, fuel allowances, commissions, labor disputes, or employment benefits between the Fleet Carrier and its personnel.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '5. Ban on Unauthorized Subcontracting & Re-Brokering',
          icon: Iconsax.truck_remove,
          content:
              'Fleet Carriers may assign or reassign accepted bookings ONLY to verified, roadworthy trucks and licensed drivers registered on their own active Haujzo Pro roster. Re-brokering or handing a Haujzo load to unverified third-party trucks or unregistered drivers is strictly prohibited, voids any insurance/platform protection, and results in immediate termination.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '6. Vehicle Roadworthiness & Fleet Audit Rights',
          icon: Iconsax.truck_time,
          content:
              'Fleet Carriers must maintain all trucks in safe, roadworthy condition. Haujzo Portal operations reserves the right to place individual vehicles into "maintenance" hold or suspend the entire fleet account upon safety complaints, expired permits, or cargo incidents.',
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  /// TAB 3: CARGO CARRIAGE, POD & DEMURRAGE POLICY
  Widget _buildCargoDemurrageTerms(bool dark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildNoticeBanner(
          dark: dark,
          title: 'Cargo Custody, POD, Demurrage & Claims Policy',
          subtitle:
              'Rules governing loading inspection, cargo custody, digital handover, detention waiting windows, prohibited goods, and loss claims.',
          icon: Iconsax.box_tick,
          color: dark ? Colors.green.shade300 : Colors.green.shade900,
          bgColor: dark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50,
        ),
        const SizedBox(height: 16),
        _buildSectionCard(
          dark: dark,
          title: '1. Pre-Transit Cargo Inspection & Presumption of Good Order',
          icon: Iconsax.search_status,
          content:
              'Before departing the pickup terminal, the driver must verify cargo quantity, weight, container size/status (Empty or Loaded), packaging integrity, and attached waybills/manifests. Any pre-existing damage, broken seals, or count shortages MUST be recorded via timestamped photos in Trip Chat before transit begins.\n\n'
              'Failure to document pre-existing defects prior to departure creates a binding legal presumption that the cargo was received by the carrier in complete, undamaged condition.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '2. Geofenced Delivery Handover & Official PDF Receipt',
          icon: Iconsax.receipt_item,
          content:
              'Delivery completion must occur inside the verified dropoff geofence upon physical cargo handover to the named receiver/consignee. Confirming handover on the Proof of Delivery (POD) sheet marks the trip delivered, calculates net payout, and generates the Official Freight Delivery Receipt PDF. Confirming delivery remotely or prior to actual offloading is strictly prohibited.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '3. Waiting Window & Conditional Demurrage / Detention',
          icon: Iconsax.clock,
          content:
              'Where detention/demurrage applies on a booking, a standard free loading/offloading window (typically 120 minutes) commences only after the driver enters the verified pickup or dropoff geofence AND updates trip status to arrived.\n\n'
              'CRITICAL CONDITION: Demurrage compensation is strictly contingent upon: (a) continuous, uninterrupted GPS geofence dwell logs, (b) driver on-time arrival without carrier-caused delay, (c) Haujzo Portal audit approval, AND (d) successful recovery/payment of the detention charge from the shipper. Haujzo does not guarantee or underwrite uncollected shipper detention fees.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '4. Prohibited, Contraband & Undeclared Hazardous Cargo',
          icon: Iconsax.danger,
          content:
              'Carriers and drivers are strictly forbidden from transporting: illegal narcotics or controlled substances, unlicensed firearms/ammunition, Class 1 explosives or radioactive materials, undeclared hazardous/flammable chemicals, smuggled or sanctioned goods, illicit timber/minerals, endangered wildlife, or undeclared cash/bullion.\n\n'
              'You must inspect accessible cargo or decline suspicious loads immediately via Dispatch Hotline. Carrying contraband or unmanifested hazmat exposes the driver/carrier to immediate arrest, vehicle forfeiture, full indemnification liability, and permanent platform ban.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '5. Mandatory 24/48-Hour Accident & Cargo Loss Protocol',
          icon: Iconsax.warning_2,
          content:
              'In any road accident, theft, hijack, fire, or cargo damage event, the driver MUST: (1) notify the 24/7 Haujzo Dispatch Desk immediately, (2) obtain an official police/road-safety report where applicable, (3) preserve damaged cargo and capture scene photographs, and (4) submit a formal written incident claim via Support Ticket within 24 to 48 hours.\n\n'
              'Unreported incidents or unauthorized disposal of damaged cargo automatically defeats any insurance coverage and shifts 100% financial liability onto the carrier.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '6. Goods-in-Transit (GIT) Insurance Boundaries & Force Majeure',
          icon: Iconsax.shield_tick,
          content:
              'Where a booking carries platform/shipper GIT insurance ("isInsured"), coverage applies strictly within policy limits and NEVER covers carrier gross negligence, DUI/intoxication, unauthorized route detours, leaving a loaded truck unattended in unsecure areas, or unsealed/untarped weather damage. Carriers remain solely responsible for statutory third-party motor vehicle insurance.\n\n'
              'Force majeure delays (catastrophic weather, bridge collapse, verified civil unrest) excuse late delivery only if the driver notifies Dispatch promptly and protects the cargo.',
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  /// TAB 4: ACCEPTABLE USE, ANTI-FRAUD & DEACTIVATION RULES
  Widget _buildAntiFraudRulesTerms(bool dark) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildNoticeBanner(
          dark: dark,
          title: 'Zero-Tolerance, Anti-Fraud & Enforcement Policy',
          subtitle:
              'Platform security standards protecting shippers, compliant carriers, and Haujzo against fraud, tampering, and payment abuse.',
          icon: Iconsax.shield_cross,
          color: dark ? Colors.red.shade300 : Colors.red.shade900,
          bgColor: dark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50,
        ),
        const SizedBox(height: 16),
        _buildSectionCard(
          dark: dark,
          title: '1. Zero-Tolerance Immediate Deactivation Offenses',
          icon: Iconsax.close_square,
          content:
              'Haujzo Portal Operations enforces immediate suspension or permanent termination for any of the following:\n'
              '• GPS spoofing, mock-location apps, rooted-device telemetry tampering, or geofence bypass.\n'
              '• Demanding or collecting cash on a booking marked "Paid Online (Paystack)".\n'
              '• Soliciting or diverting Haujzo shippers to off-platform direct arrangements.\n'
              '• Uploading forged IDs, altered CDLs, or bypassing Didit biometric liveness checks.\n'
              '• Unauthorized swapping of drivers or vehicles without fleet reassignment.\n'
              '• Operating under the influence of alcohol/drugs, reckless driving, cargo theft, or threatening/abusive conduct toward shippers, receivers, or dispatch staff.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '2. 90-Day Payout Hold & Investigation Authority',
          icon: Iconsax.lock_1,
          content:
              'If an account, trip, or Paystack settlement is flagged for suspected fraud, GPS anomaly, shipper chargeback, double-charging, or cargo loss/damage, Haujzo may temporarily freeze wallet withdrawals and withhold pending settlements for up to ninety (90) days pending investigation, and permanently offset verified losses.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '3. Multi-Currency Display & FX Conversion Terms',
          icon: Iconsax.money_change,
          content:
              'Base platform pricing and ledgers are denominated in USD and dynamically converted into your chosen Display Currency (e.g., GHS, NGN, KES, EUR, GBP) via live or cached exchange rates for display convenience. Paystack local Mobile Money and Checkout transactions settle in GHS (or active gateway currency) at prevailing conversion rates. Minor exchange-rate rounding variances do not create claims against Haujzo.',
        ),
        _buildSectionCard(
          dark: dark,
          title: '4. Account Suspension Appeals & Final Determination',
          icon: Iconsax.message_edit,
          content:
              'Drivers or Fleet Carriers suspended for operational or compliance reasons may submit a written appeal with supporting evidence (dashcam, police report, weighbridge slip, or bank receipt) within seven (7) calendar days via in-app Support Ticket or pro-support@haujzo.com.\n\n'
              'Haujzo Portal Compliance reviews appeals in good faith; its written operational determination regarding platform access privileges is final.',
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildLegalHeaderCard({
    required String title,
    required String version,
    required String summary,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AvailColors.navyGradient,
        borderRadius: BorderRadius.circular(18),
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
                  color: accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Iconsax.document_text, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      version,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            summary,
            style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeBanner({
    required bool dark,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? color.withValues(alpha: 0.4) : color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: color)),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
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

  Widget _buildSectionCard({
    required bool dark,
    required String title,
    required IconData icon,
    required String content,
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
            content,
            style: TextStyle(
              fontSize: 12.5,
              color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
              height: 1.48,
            ),
          ),
        ],
      ),
    );
  }
}
