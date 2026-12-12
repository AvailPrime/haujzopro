import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';

import '../../../../commons/widgets/appBar/appbar.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/sizes.dart';
import '../../controllers/verification_controller.dart';
import '../../../authentication/models/driver_model.dart';

class DiditVerificationScreen extends StatefulWidget {
  const DiditVerificationScreen({super.key});

  @override
  State<DiditVerificationScreen> createState() => _DiditVerificationScreenState();
}

class _DiditVerificationScreenState extends State<DiditVerificationScreen> {
  final _kycFormKey = GlobalKey<FormState>();

  String _idDocType = 'National ID';
  late final TextEditingController _idDocNameController;
  late final TextEditingController _idDocNumberController;
  late final TextEditingController _idDocExpiryController;

  late final TextEditingController _licenseNameController;
  late final TextEditingController _licenseNumberController;
  String _licenseClass = 'Class C - Heavy Goods (Rigid Truck)';
  late final TextEditingController _licenseExpiryController;

  bool _isEditingKycDocs = false;
  bool _isSavingDocs = false;
  bool _initializedWithDriver = false;

  @override
  void initState() {
    super.initState();
    _idDocNameController = TextEditingController();
    _idDocNumberController = TextEditingController();
    _idDocExpiryController = TextEditingController();

    _licenseNameController = TextEditingController();
    _licenseNumberController = TextEditingController();
    _licenseExpiryController = TextEditingController();
  }

  @override
  void dispose() {
    _idDocNameController.dispose();
    _idDocNumberController.dispose();
    _idDocExpiryController.dispose();
    _licenseNameController.dispose();
    _licenseNumberController.dispose();
    _licenseExpiryController.dispose();
    super.dispose();
  }

  void _populateControllersFromDriver(dynamic driver) {
    if (driver == null) return;
    if (driver.idDocumentType.isNotEmpty) _idDocType = driver.idDocumentType;
    _idDocNameController.text = driver.idDocumentName.isNotEmpty ? driver.idDocumentName : driver.fullName;
    _idDocNumberController.text = driver.idDocumentNumber;
    _idDocExpiryController.text = driver.idDocumentExpiry;

    _licenseNameController.text = driver.licenseName.isNotEmpty ? driver.licenseName : driver.fullName;
    _licenseNumberController.text = driver.licenseNumber;
    if (driver.licenseClass.isNotEmpty) _licenseClass = driver.licenseClass;
    _licenseExpiryController.text = driver.licenseExpiry;
  }

  void _syncControllersWithDriver(dynamic driver) {
    if (_initializedWithDriver) return;
    if (driver != null && (driver.id as String).isNotEmpty) {
      _populateControllersFromDriver(driver);
      _initializedWithDriver = true;
    }
  }

  Future<void> _selectDate(BuildContext context, TextEditingController controller) async {
    final now = DateTime.now();
    DateTime initial = now.add(const Duration(days: 365));

    if (controller.text.isNotEmpty) {
      try {
        initial = DateTime.parse(controller.text.trim());
      } catch (_) {}
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 15)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: isDark
              ? const ColorScheme.dark(
                  primary: AvailColors.primary,
                  onPrimary: Colors.white,
                  surface: Color(0xFF1E293B),
                  onSurface: Colors.white,
                )
              : const ColorScheme.light(
                  primary: AvailColors.primary,
                  onPrimary: Colors.white,
                  onSurface: Colors.black,
                ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      setState(() {
        controller.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _saveKycDocuments(VerificationController controller) async {
    if (!_kycFormKey.currentState!.validate()) return;

    setState(() => _isSavingDocs = true);
    final success = await controller.saveDriverKycDocuments(
      idDocumentType: _idDocType,
      idDocumentName: _idDocNameController.text.trim(),
      idDocumentNumber: _idDocNumberController.text.trim(),
      idDocumentExpiry: _idDocExpiryController.text.trim(),
      licenseName: _licenseNameController.text.trim(),
      licenseNumber: _licenseNumberController.text.trim(),
      licenseClass: _licenseClass,
      licenseExpiry: _licenseExpiryController.text.trim(),
    );

    if (mounted) {
      setState(() {
        _isSavingDocs = false;
        if (success) _isEditingKycDocs = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(VerificationController());

    return Obx(() {
      final driver = controller.driverModel.value;
      _syncControllersWithDriver(driver);

      final isBusiness = driver.isBusiness;
      final isApproved = driver.isVerified;
      final statusLower = driver.diditStatus.toLowerCase();

      Color statusColor;
      IconData statusIcon;

      if (isApproved) {
        statusColor = Colors.green;
        statusIcon = Iconsax.verify;
      } else if (statusLower == 'in review' ||
          statusLower == 'pending_review' ||
          driver.verificationStatus == 'pending') {
        statusColor = Colors.orange;
        statusIcon = Iconsax.clock;
      } else if (statusLower == 'declined' ||
          statusLower == 'banned' ||
          driver.verificationStatus == 'declined') {
        statusColor = Colors.red;
        statusIcon = Iconsax.close_circle;
      } else if (statusLower == 'in progress') {
        statusColor = Colors.blue;
        statusIcon = Iconsax.refresh;
      } else {
        statusColor = Colors.grey;
        statusIcon = Iconsax.info_circle;
      }

      final displayStatus = isApproved
          ? 'Approved'
          : (driver.diditStatus.isEmpty || driver.diditStatus == 'Not Started'
              ? (driver.verificationStatus.isEmpty ? 'Not Started' : driver.verificationStatus.capitalizeFirst!)
              : driver.diditStatus);

      final screenTitle = isBusiness ? 'Company Verification (KYB)' : 'Driver Verification (KYC)';
      final dark = Theme.of(context).brightness == Brightness.dark;
      final businessAccent = dark ? const Color(0xFF38BDF8) : const Color(0xFF0F172A);

      return Scaffold(
        appBar: AvailAppbar(
          title: Text(screenTitle, style: const TextStyle(color: Colors.white, fontSize: 16)),
          showBackArrow: true,
          showBackgroundColor: true,
          backArrowColor: Colors.white,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AvailSizes.defaultspace),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              /// 1. Account Profile Context Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isBusiness
                      ? (dark ? const Color(0xFF1E293B) : const Color(0xFF0F172A).withValues(alpha: 0.05))
                      : AvailColors.primary.withValues(alpha: dark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isBusiness
                        ? (dark ? const Color(0xFF334155) : const Color(0xFF0F172A).withValues(alpha: 0.2))
                        : AvailColors.primary.withValues(alpha: dark ? 0.4 : 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isBusiness
                            ? (dark ? AvailColors.secondary : const Color(0xFF0F172A))
                            : AvailColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isBusiness ? Iconsax.buildings : Iconsax.user,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  isBusiness ? 'Corporate Fleet Account' : 'Individual Driver Account',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: isBusiness ? businessAccent : AvailColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isBusiness
                                      ? (dark ? Colors.purple.withValues(alpha: 0.2) : Colors.purple.shade50)
                                      : (dark ? Colors.blue.withValues(alpha: 0.2) : Colors.blue.shade50),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isBusiness ? 'KYB Required' : 'KYC Required',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: isBusiness
                                        ? (dark ? Colors.purple.shade200 : Colors.purple.shade800)
                                        : (dark ? Colors.blue.shade200 : Colors.blue.shade800),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isBusiness
                                ? 'Company: ${driver.companyName.isNotEmpty ? driver.companyName : "Fleet Business"}'
                                : 'Driver: ${driver.fullName.isNotEmpty ? driver.fullName : "Independent Driver"}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: dark ? Colors.grey.shade300 : const Color(0xFF334155),
                            ),
                          ),
                          if (isBusiness && driver.registrationNumber.isNotEmpty)
                            Text(
                              'Tax ID / Reg No: ${driver.registrationNumber}',
                              style: TextStyle(
                                fontSize: 11,
                                color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                              ),
                            ),
                          if (!isBusiness && driver.licenseNumber.isNotEmpty)
                            Text(
                              'Driving License: ${driver.licenseNumber}',
                              style: TextStyle(
                                fontSize: 11,
                                color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              /// 2. Didit Real-Time Automated Verification Status Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(statusIcon, color: statusColor, size: 26),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isBusiness
                                ? 'DIDIT Business (KYB) Verification'
                                : 'DIDIT Driver (KYC) Verification',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: statusColor,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            displayStatus,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: () => controller.syncDiditVerificationStatus(),
                          icon: const Icon(Iconsax.refresh, size: 20),
                          tooltip: 'Sync / Refresh Verification Status',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isBusiness
                          ? 'Real-time corporate verification for Fleet and Logistics Companies via Didit Protocol.'
                          : 'Real-time cryptographic verification of National ID/Passport and Commercial Driving License via Didit Protocol.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey.shade700),
                    ),
                    if (isBusiness && driver.diditBusinessSessionId.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Business Session ID: ${driver.diditBusinessSessionId}',
                        style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace'),
                      ),
                    ] else if (!isBusiness && driver.diditSessionId.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Session ID: ${driver.diditSessionId}',
                        style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace'),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              /// 2.1 Admin Operations Approval Status Card
              _buildAdminApprovalCard(context, driver: driver),

              const SizedBox(height: AvailSizes.spacebtwsections),

              /// 3. STRICT CONDITIONAL VERIFICATION SECTION
              /// If Individual Driver -> Show KYC with National ID & Driving License Form + DIDIT Scan
              /// If Fleet Company -> Show KYB ONLY
              if (!isBusiness)
                _buildIndividualDriverKycSection(
                  context,
                  controller: controller,
                  driver: driver,
                  isApproved: isApproved,
                )
              else ...[
                _buildKybCard(
                  context,
                  controller: controller,
                  isApproved: isApproved,
                  companyName: driver.companyName,
                  regNumber: driver.registrationNumber,
                ),
                const SizedBox(height: 18),
                _buildAdminReviewCard(
                  context,
                  driver: driver,
                  controller: controller,
                ),
              ],

              const SizedBox(height: AvailSizes.spacebtwsections),

              /// 4. Cargo & Shipper Trust Notice
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: dark ? Colors.blue.withValues(alpha: 0.14) : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: dark ? Colors.blue.withValues(alpha: 0.4) : Colors.blue.shade200,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Iconsax.shield_tick,
                      color: dark ? Colors.blue.shade300 : Colors.blue.shade700,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBusiness ? 'Why Fleet KYB Verification?' : 'Why Driver KYC & License Verification?',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: dark ? Colors.blue.shade200 : Colors.blue.shade900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isBusiness
                                ? 'Corporate KYB verified fleets unlock Enterprise Shipping contracts, bulk booking assignments, and corporate billing invoices from commercial shippers.'
                                : 'Commercial truck drivers transport high-value cargo. Declaring your valid National ID/Passport and Commercial Driving License ensures insurance coverage, compliance with transport laws, and immediate freight booking dispatch.',
                            style: TextStyle(
                              fontSize: 12,
                              color: dark ? Colors.blue.shade100 : Colors.blue.shade900,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              /// 5. Account Type Switcher Dialog Trigger
              Center(
                child: TextButton.icon(
                  onPressed: () => _showAccountTypeSwitchDialog(context, controller, isBusiness),
                  icon: const Icon(Iconsax.repeat, size: 16),
                  label: Text(
                    isBusiness
                        ? 'Need to verify as an Individual Driver instead?'
                        : 'Need to verify as a Corporate Fleet / Company instead?',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  /// Individual Driver Comprehensive KYC Section:
  /// STEP 1: National ID / Passport & Commercial Driving License Form
  /// STEP 2: DIDIT Biometric Live Document & Face Scan
  Widget _buildIndividualDriverKycSection(
    BuildContext context, {
    required VerificationController controller,
    required dynamic driver,
    required bool isApproved,
  }) {
    final bool hasDocs = driver.hasSubmittedKycDocs as bool;
    final bool showForm = !hasDocs || _isEditingKycDocs;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Driver Credentials & KYC',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: dark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            if (hasDocs && !isApproved)
              TextButton.icon(
                onPressed: () => setState(() {
                  _isEditingKycDocs = !_isEditingKycDocs;
                  if (_isEditingKycDocs) {
                    _populateControllersFromDriver(driver);
                  }
                }),
                icon: Icon(_isEditingKycDocs ? Icons.close : Iconsax.edit_2, size: 14),
                label: Text(_isEditingKycDocs ? 'Cancel Edit' : 'Edit Details', style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 8),

        /// STEP 1: DOCUMENT CREDENTIAL DECLARATIONS
        if (!showForm)
          // Registered Documents Summary Card
          _buildDeclaredCredentialsCard(context, driver: driver, isApproved: isApproved)
        else
          // Document Input Form
          _buildCredentialsForm(context, controller: controller),

        const SizedBox(height: 18),

        /// STEP 2: DIDIT LIVE BIOMETRIC SCAN
        _buildDiditScanCard(
          context,
          controller: controller,
          hasDocs: hasDocs,
          isApproved: isApproved,
        ),

        const SizedBox(height: 18),

        /// STEP 3: FLEET OPERATIONS ADMIN FINAL REVIEW & ACTIVATION
        _buildAdminReviewCard(
          context,
          driver: driver,
          controller: controller,
        ),
      ],
    );
  }

  /// STEP 3: Fleet Operations Admin Final Review Card
  Widget _buildAdminReviewCard(
    BuildContext context, {
    required dynamic driver,
    required VerificationController controller,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bool isKycDone = (driver.isVerified as bool? ?? false);
    final bool isAdminApproved = (driver.isApprovedByAdmin as bool? ?? false);
    final String adminStatus = (driver.adminApprovalStatus as String? ?? 'pending').toLowerCase();
    final bool isRejected = adminStatus == 'rejected';
    final String rejectionReason = (driver.adminRejectionReason as String? ?? '');

    Color badgeColor;
    String badgeText;
    IconData icon;
    String title;
    String description;

    if (isAdminApproved) {
      badgeColor = Colors.green;
      badgeText = 'FINALIZED & ACTIVE';
      icon = Iconsax.verify;
      title = 'Step 3: Admin Operations Finalized';
      description =
          'Congratulations! Your commercial vehicle details and credentials have been officially approved by Fleet Operations. You are fully authorized to accept freight jobs.';
    } else if (isRejected) {
      badgeColor = Colors.red;
      badgeText = 'ACTION REQUIRED';
      icon = Iconsax.close_circle;
      title = 'Step 3: Admin Review Declined';
      description = rejectionReason.isNotEmpty
          ? 'Rejection reason: $rejectionReason. Please update your details or contact operations.'
          : 'Your credentials could not be approved by the fleet administration. Please contact support.';
    } else if (isKycDone) {
      badgeColor = Colors.orange;
      badgeText = 'UNDER ADMIN REVIEW';
      icon = Iconsax.clock;
      title = 'Step 3: Awaiting Admin Finalization';
      description =
          'Your Didit identity verification is complete! Our Fleet Operations team is reviewing your vehicle registration, commercial license class, and Goods-in-Transit compliance. Reviews typically take 12–24 hours.';
    } else {
      badgeColor = Colors.grey;
      badgeText = 'LOCKED (STEP 2 PENDING)';
      icon = Iconsax.shield_security;
      title = 'Step 3: Admin Final Verification';
      description =
          'Once you complete the live biometric scan in Step 2, your application will be queued for Fleet Operations to finalize vehicle roadworthiness, license endorsements, and insurance.';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isAdminApproved
              ? (dark ? Colors.green.withValues(alpha: 0.45) : Colors.green.shade300)
              : (isKycDone
                  ? (dark ? Colors.orange.withValues(alpha: 0.45) : Colors.orange.shade300)
                  : (dark ? const Color(0xFF334155) : Colors.grey.shade200)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: badgeColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: dark ? Colors.grey.shade300 : Colors.grey.shade700,
                  height: 1.4,
                ),
          ),
          if (isKycDone && !isAdminApproved && !isRejected) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: dark ? Colors.orange.withValues(alpha: 0.14) : Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: dark ? Colors.orange.withValues(alpha: 0.4) : Colors.orange.shade200,
                ),
              ),
              child: const Row(
                children: [
                  Icon(Iconsax.info_circle, size: 16, color: Colors.orange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You cannot view or accept freight jobs until an Admin approves your documents.',
                      style: TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Card displaying registered document details (National ID/Passport & Commercial License)
  Widget _buildDeclaredCredentialsCard(
    BuildContext context, {
    required dynamic driver,
    required bool isApproved,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bool isIdExpired = driver.isIdDocumentExpired as bool;
    final bool isLicExpired = driver.isLicenseExpired as bool;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.03),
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
              const Icon(Iconsax.document_text_1, color: Colors.blue, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Step 1: Declared Credentials',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isApproved
                      ? (dark ? Colors.green.withValues(alpha: 0.18) : Colors.green.shade50)
                      : (dark ? Colors.blue.withValues(alpha: 0.18) : Colors.blue.shade50),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isApproved ? 'VERIFIED' : 'REGISTERED',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: isApproved
                        ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                        : (dark ? Colors.blue.shade300 : Colors.blue.shade800),
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),

          // 1. Identity Document (National ID / Passport)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isIdExpired
                    ? (dark ? Colors.red.withValues(alpha: 0.16) : Colors.red.shade50)
                    : (dark ? Colors.blue.withValues(alpha: 0.16) : Colors.blue.shade50),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _idDocType == 'Passport' ? Iconsax.airplane : Iconsax.personalcard,
                color: isIdExpired ? Colors.red : Colors.blue,
                size: 20,
              ),
            ),
            title: Text(
              '${driver.idDocumentType}: ${driver.idDocumentNumber}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Name on ID: ${driver.idDocumentName}',
                  style: TextStyle(fontSize: 11, color: dark ? Colors.grey.shade400 : Colors.grey.shade700),
                ),
                Text(
                  isIdExpired ? 'EXPIRED on ${driver.idDocumentExpiry}' : 'Expires: ${driver.idDocumentExpiry}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isIdExpired ? FontWeight.bold : FontWeight.normal,
                    color: isIdExpired ? Colors.red : (dark ? Colors.grey.shade400 : Colors.grey.shade700),
                  ),
                ),
              ],
            ),
            trailing: isIdExpired
                ? const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22)
                : const Icon(Icons.check_circle, color: Colors.green, size: 20),
          ),

          const Divider(height: 16),

          // 2. Commercial Driving License
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isLicExpired
                    ? (dark ? Colors.red.withValues(alpha: 0.16) : Colors.red.shade50)
                    : (dark ? Colors.orange.withValues(alpha: 0.16) : Colors.orange.shade50),
                shape: BoxShape.circle,
              ),
              child: Icon(Iconsax.card_tick, color: isLicExpired ? Colors.red : Colors.orange, size: 20),
            ),
            title: Text(
              'Commercial Driving License: ${driver.licenseNumber}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Name on License: ${driver.licenseName}',
                  style: TextStyle(fontSize: 11, color: dark ? Colors.grey.shade400 : Colors.grey.shade700),
                ),
                Text(
                  'Class: ${driver.licenseClass}',
                  style: TextStyle(fontSize: 11, color: dark ? Colors.grey.shade400 : Colors.grey.shade700),
                ),
                Text(
                  isLicExpired ? 'EXPIRED on ${driver.licenseExpiry}' : 'Expires: ${driver.licenseExpiry}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isLicExpired ? FontWeight.bold : FontWeight.normal,
                    color: isLicExpired ? Colors.red : (dark ? Colors.grey.shade400 : Colors.grey.shade700),
                  ),
                ),
              ],
            ),
            trailing: isLicExpired
                ? const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 22)
                : const Icon(Icons.check_circle, color: Colors.green, size: 20),
          ),
        ],
      ),
    );
  }

  /// Interactive Form for declaring National ID / Passport & Commercial License details
  Widget _buildCredentialsForm(
    BuildContext context, {
    required VerificationController controller,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Form(
        key: _kycFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AvailColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Iconsax.edit, color: AvailColors.primary, size: 20),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Step 1: Enter Official Credentials',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Input your legal document details exactly as they appear on your physical cards.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                  ),
            ),
            const SizedBox(height: 16),

            /// SECTION A: Identity Document (National ID / Passport)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF0F172A) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Iconsax.personalcard, size: 18, color: Colors.blue),
                      SizedBox(width: 8),
                      Text(
                        'A. Primary Identity Document',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.blue),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Toggle between National ID and Passport
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Iconsax.personalcard, size: 14),
                              SizedBox(width: 6),
                              Text('National ID', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                          selected: _idDocType == 'National ID',
                          selectedColor: AvailColors.primary.withValues(alpha: 0.25),
                          onSelected: (val) {
                            if (val) setState(() => _idDocType = 'National ID');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Iconsax.airplane, size: 14),
                              SizedBox(width: 6),
                              Text('Passport', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                          selected: _idDocType == 'Passport',
                          selectedColor: AvailColors.primary.withValues(alpha: 0.25),
                          onSelected: (val) {
                            if (val) setState(() => _idDocType = 'Passport');
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _idDocNameController,
                    decoration: InputDecoration(
                      labelText: 'Legal Name on $_idDocType',
                      prefixIcon: const Icon(Iconsax.user),
                      hintText: 'e.g. Kwame Mensah',
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'Legal name required' : null,
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: _idDocNumberController,
                    decoration: InputDecoration(
                      labelText: '$_idDocType Number',
                      prefixIcon: const Icon(Iconsax.card),
                      hintText: _idDocType == 'National ID' ? 'e.g. GHA-721839201-4' : 'e.g. G1289012',
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'Document number required' : null,
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: _idDocExpiryController,
                    readOnly: true,
                    onTap: () => _selectDate(context, _idDocExpiryController),
                    decoration: InputDecoration(
                      labelText: '$_idDocType Expiry Date',
                      prefixIcon: const Icon(Iconsax.calendar_1),
                      suffixIcon: const Icon(Icons.arrow_drop_down),
                      hintText: 'YYYY-MM-DD',
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'Expiry date required' : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            /// SECTION B: Commercial Driving License
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF0F172A) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Iconsax.card_tick, size: 18, color: Colors.orange),
                      SizedBox(width: 8),
                      Text(
                        'B. Commercial Driving License',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.orange),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: _licenseNameController,
                    decoration: const InputDecoration(
                      labelText: 'Name on Driving License',
                      prefixIcon: Icon(Iconsax.user_tag),
                      hintText: 'e.g. Kwame Mensah',
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'License name required' : null,
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: _licenseNumberController,
                    decoration: const InputDecoration(
                      labelText: 'Commercial License Number',
                      prefixIcon: Icon(Iconsax.card_tick),
                      hintText: 'e.g. DL-98240-GH',
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'License number required' : null,
                  ),
                  const SizedBox(height: 10),

                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _licenseClass,
                    dropdownColor: dark ? const Color(0xFF1E293B) : Colors.white,
                    decoration: const InputDecoration(
                      labelText: 'License Class / Vehicle Authorization',
                      prefixIcon: Icon(Iconsax.truck),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Class C - Heavy Goods (Rigid Truck)',
                        child: Text(
                          'Class C - Heavy Rigid Truck (15T+)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Class D - Heavy Goods (Container/Multi-Axle)',
                        child: Text(
                          'Class D - Heavy Freight / Multi-Axle',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Class F - Articulated Truck / Flatbed',
                        child: Text(
                          'Class F - Articulated / Flatbed Trailer',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'Class B - Light Goods / Commercial Van',
                        child: Text(
                          'Class B - Light Commercial Van',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _licenseClass = val);
                    },
                  ),
                  const SizedBox(height: 10),

                  TextFormField(
                    controller: _licenseExpiryController,
                    readOnly: true,
                    onTap: () => _selectDate(context, _licenseExpiryController),
                    decoration: const InputDecoration(
                      labelText: 'Driving License Expiry Date',
                      prefixIcon: Icon(Iconsax.calendar_2),
                      suffixIcon: Icon(Icons.arrow_drop_down),
                      hintText: 'YYYY-MM-DD',
                    ),
                    validator: (val) => val == null || val.trim().isEmpty ? 'License expiry required' : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSavingDocs ? null : () => _saveKycDocuments(controller),
                style: ElevatedButton.styleFrom(
                  backgroundColor: dark ? AvailColors.primary : const Color(0xFF0F172A),
                  foregroundColor: dark ? Colors.black : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isSavingDocs
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Save & Confirm Official Credentials', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Step 2 Card: DIDIT Live Biometric Scan
  Widget _buildDiditScanCard(
    BuildContext context, {
    required VerificationController controller,
    required bool hasDocs,
    required bool isApproved,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AvailColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Iconsax.camera, color: AvailColors.primary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Step 2: DIDIT Live Biometric Scan',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: hasDocs
                            ? (dark ? Colors.green.withValues(alpha: 0.18) : Colors.green.shade50)
                            : (dark ? Colors.orange.withValues(alpha: 0.18) : Colors.orange.shade50),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        hasDocs ? 'Step 1 Complete - Ready for Scan' : 'Step 1 Credentials Required',
                        style: TextStyle(
                          fontSize: 10,
                          color: hasDocs
                              ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                              : (dark ? Colors.orange.shade300 : Colors.orange.shade900),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Launch the live verification portal to scan your physical $_idDocType card, capture your Commercial Driving License, and perform a 3D facial liveness check.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                  height: 1.4,
                ),
          ),
          const SizedBox(height: 12),
          const _FeatureRow(text: 'Physical National ID / Passport capture'),
          const _FeatureRow(text: 'Commercial Driving License capture'),
          const _FeatureRow(text: '3D biometric facial liveness matching'),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: !hasDocs
                  ? () {
                      setState(() => _isEditingKycDocs = true);
                      Get.snackbar(
                        'Credentials Required',
                        'Please enter and save your ID & Commercial License details above first.',
                        snackPosition: SnackPosition.BOTTOM,
                      );
                    }
                  : () => controller.startDiditVerification(isKyb: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: hasDocs ? AvailColors.primary : (dark ? const Color(0xFF334155) : Colors.grey.shade400),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                isApproved
                    ? 'Re-scan with DIDIT Live KYC'
                    : (hasDocs ? 'Launch DIDIT Live KYC Scan' : 'Complete Step 1 to Unlock Scan'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Fleet & Logistics Company Verification Card (KYB)
  Widget _buildKybCard(
    BuildContext context, {
    required VerificationController controller,
    required bool isApproved,
    required String companyName,
    required String regNumber,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.18 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF38BDF8).withValues(alpha: 0.14)
                      : const Color(0xFF0F172A).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Iconsax.buildings,
                  color: dark ? const Color(0xFF38BDF8) : const Color(0xFF0F172A),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Fleet & Company Verification (KYB)',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: dark ? Colors.purple.withValues(alpha: 0.2) : Colors.purple.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Fleet Operator / Business Entity',
                        style: TextStyle(
                          fontSize: 10,
                          color: dark ? Colors.purple.shade200 : Colors.purple.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Corporate verification for Logistics Fleets, Trucking Companies, and Transport Enterprises via official Business Registries.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                  height: 1.4,
                ),
          ),
          const SizedBox(height: 12),
          const _FeatureRow(text: 'Official Business Registration & Tax ID (TIN) check'),
          const _FeatureRow(text: 'Fleet licensing & Director identity verification'),
          const _FeatureRow(text: 'Enterprise shipping contract qualification'),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => controller.startDiditVerification(isKyb: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: dark ? AvailColors.primary : const Color(0xFF0F172A),
                foregroundColor: dark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                isApproved ? 'Re-verify Company KYB' : 'Start Fleet KYB Verification',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Switch account type modal to easily correct or adjust account mode
  void _showAccountTypeSwitchDialog(BuildContext context, VerificationController controller, bool currentIsBusiness) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final companyNameCtrl = TextEditingController(text: controller.driverModel.value.companyName);
    final regNoCtrl = TextEditingController(text: controller.driverModel.value.registrationNumber);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    currentIsBusiness ? 'Switch to Individual Driver' : 'Switch to Corporate Fleet',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              currentIsBusiness
                  ? 'Switching to Individual Driver requires Personal Identity KYC (National ID/Passport + Commercial License) instead of Company KYB.'
                  : 'Switching to Corporate Fleet requires Company Registration (KYB) for fleet operators and trucking enterprises.',
              style: TextStyle(
                fontSize: 12,
                color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                height: 1.3,
              ),
            ),
            if (!currentIsBusiness) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: companyNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Company Legal Name',
                  prefixIcon: Icon(Iconsax.building),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: regNoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Registration No. / Tax ID (TIN)',
                  prefixIcon: Icon(Iconsax.card),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (currentIsBusiness) {
                    await controller.updateAccountType('individual');
                  } else {
                    await controller.updateAccountType(
                      'business',
                      companyName: companyNameCtrl.text,
                      registrationNumber: regNoCtrl.text,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: currentIsBusiness
                      ? AvailColors.primary
                      : (dark ? AvailColors.primary : const Color(0xFF0F172A)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  currentIsBusiness ? 'Confirm Switch to Individual (KYC)' : 'Confirm Switch to Company (KYB)',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdminApprovalCard(BuildContext context, {required DriverModel driver}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final status = driver.adminApprovalStatus.toLowerCase();
    final isApproved = status == 'approved';
    final isRejected = status == 'rejected';

    Color cardColor;
    Color borderColor;
    IconData icon;
    String title;
    String message;
    String badgeText;

    if (isApproved) {
      cardColor = dark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50;
      borderColor = dark ? Colors.green.shade400 : Colors.green.shade400;
      icon = Iconsax.verify;
      title = 'Admin Operations: Approved';
      badgeText = 'APPROVED';
      message = 'Your driver credentials and vehicle specs have been approved by the Admin team. You are fully authorized to go online and accept freight shipments.';
    } else if (isRejected) {
      cardColor = dark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50;
      borderColor = dark ? Colors.red.shade400 : Colors.red.shade400;
      icon = Iconsax.close_circle;
      title = 'Admin Operations: Application Declined';
      badgeText = 'DECLINED';
      message = driver.adminRejectionReason.isNotEmpty
          ? 'Declined Reason: ${driver.adminRejectionReason}\nPlease update your documents or contact support.'
          : 'Your account was declined by the administrator. Please contact support for details.';
    } else {
      cardColor = dark ? Colors.amber.withValues(alpha: 0.14) : Colors.amber.shade50;
      borderColor = dark ? Colors.amber.shade400 : Colors.amber.shade400;
      icon = Iconsax.clock;
      title = 'Admin Operations: Pending Review';
      badgeText = 'PENDING APPROVAL';
      message = driver.isVerified
          ? 'Didit identity verification passed! Our operations admin is now reviewing your driving credentials and vehicle details before approving your account to accept jobs.'
          : 'Admin review commences once your Didit identity verification is completed.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: dark ? borderColor.withValues(alpha: 0.5) : borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: borderColor, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: borderColor,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: borderColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              fontSize: 12,
              color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
              height: 1.4,
            ),
          ),
          if (isApproved && driver.adminApprovalDate.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Approved On: ${driver.adminApprovalDate}',
              style: TextStyle(fontSize: 10, color: dark ? Colors.grey.shade400 : Colors.grey.shade600),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline, color: Colors.green, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: dark ? Colors.grey.shade300 : const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
