import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../data/repositories/support/support_config_repository.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  void _showTicketModal(BuildContext context, SupportConfigRepository supportRepo) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bookingRefCtrl = TextEditingController();
    final subjectCtrl = TextEditingController();
    final messageCtrl = TextEditingController();
    String selectedCategory = 'Commission & Paystack Settlement';
    bool isSubmitting = false;

    final categories = [
      'Commission & Paystack Settlement',
      'Cargo Damage / Incident Report',
      'Shipper No-Show / Demurrage',
      'Didit KYC / Operations Approval',
      'Fleet Roster & Vehicle Issue',
      'Technical / GPS Bug',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              top: 16,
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
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: dark ? Colors.grey[700] : Colors.grey[300],
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Iconsax.ticket, color: AvailColors.primary, size: 22),
                      const SizedBox(width: 10),
                      Text(
                        'Submit Dispatch Support Ticket',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: dark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tickets are routed directly to Haujzo Portal Operations with your driver ID.',
                    style: TextStyle(fontSize: 12, color: dark ? Colors.grey[400] : Colors.grey[600]),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    dropdownColor: dark ? const Color(0xFF1E293B) : Colors.white,
                    decoration: InputDecoration(
                      labelText: 'Issue Category',
                      prefixIcon: const Icon(Iconsax.category),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: categories
                        .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13))))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedCategory = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: bookingRefCtrl,
                    decoration: InputDecoration(
                      labelText: 'Trip / Booking Reference ID (Optional)',
                      prefixIcon: const Icon(Iconsax.hashtag),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: subjectCtrl,
                    decoration: InputDecoration(
                      labelText: 'Subject',
                      prefixIcon: const Icon(Iconsax.document_text),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: messageCtrl,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'Describe the issue, timeline, or claim details',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              if (subjectCtrl.text.trim().isEmpty ||
                                  messageCtrl.text.trim().isEmpty) {
                                Get.snackbar(
                                  'Missing Details',
                                  'Please enter both a subject and description.',
                                  snackPosition: SnackPosition.BOTTOM,
                                );
                                return;
                              }

                              setModalState(() => isSubmitting = true);
                              final authUser =
                                  AuthenticationRepository.instance.authUser ??
                                      FirebaseAuth.instance.currentUser;
                              final ticketCode =
                                  'HZ-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
                              final fallbackEmail = supportRepo.supportConfig.value.supportEmail;

                              try {
                                await FirebaseFirestore.instance
                                    .collection('support_tickets')
                                    .add({
                                  'ticketCode': ticketCode,
                                  'driverId': authUser?.uid ?? '',
                                  'driverEmail': authUser?.email ?? '',
                                  'category': selectedCategory,
                                  'bookingRef': bookingRefCtrl.text.trim(),
                                  'subject': subjectCtrl.text.trim(),
                                  'message': messageCtrl.text.trim(),
                                  'status': 'open',
                                  'platform': 'Haujzo Pro',
                                  'createdAt': FieldValue.serverTimestamp(),
                                });

                                if (ctx.mounted) Navigator.pop(ctx);
                                Get.snackbar(
                                  'Ticket Dispatched',
                                  'Ticket #$ticketCode logged with Haujzo Portal Operations.',
                                  snackPosition: SnackPosition.BOTTOM,
                                  backgroundColor: Colors.green.shade800,
                                  colorText: Colors.white,
                                  duration: const Duration(seconds: 5),
                                );
                              } catch (e) {
                                if (ctx.mounted) Navigator.pop(ctx);
                                Get.snackbar(
                                  'Logged Offline / Email Fallback',
                                  'Could not sync online ($e). Please email $fallbackEmail with Ref #$ticketCode.',
                                  snackPosition: SnackPosition.BOTTOM,
                                  backgroundColor: Colors.black87,
                                  colorText: Colors.white,
                                  duration: const Duration(seconds: 5),
                                );
                              }
                            },
                      icon: isSubmitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Iconsax.send_1, color: Colors.white, size: 18),
                      label: Text(
                        isSubmitting ? 'Sending...' : 'Send to Haujzo Operations',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AvailColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final supportRepo = SupportConfigRepository.instance;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Dispatcher & Driver Support',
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
      body: Obx(() {
        final cfg = supportRepo.supportConfig.value;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Emergency & Fast Dispatch Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.red.shade900, Colors.red.shade700],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Iconsax.warning_2, color: Colors.white, size: 24),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'On-Trip Road Emergency & Cargo SOS',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'If you encounter an accident, breakdown, cargo tampering, or security threat during an active haul:\n'
                    '1. Move to a safe shoulder and secure the cargo.\n'
                    '2. Call the Emergency Line or Dispatch Desk immediately.\n'
                    '3. Capture scene photos & obtain a police report within 24–48 hrs.',
                    style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: supportRepo.callEmergency,
                        icon: const Icon(Iconsax.warning_2, color: Colors.red, size: 18),
                        label: Text(
                          'Emergency SOS (${cfg.emergencyNumber})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.red),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: supportRepo.callSupport,
                        icon: const Icon(Iconsax.call, color: Colors.white, size: 17),
                        label: Text(
                          'Dispatch Desk (${cfg.supportPhone})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: Colors.white),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white70),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (cfg.disputeNotice.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AvailColors.primary.withValues(alpha: dark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AvailColors.primary.withValues(alpha: dark ? 0.4 : 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Iconsax.shield_tick, color: AvailColors.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        cfg.disputeNotice,
                        style: TextStyle(
                          fontSize: 12.2,
                          color: dark ? Colors.grey.shade200 : Colors.grey.shade800,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Support Channels
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _cardDecoration(dark),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Support Channels',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: dark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _iconCircle(Iconsax.call, Colors.green),
                    title: const Text('Dispatcher & Support Hotline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                    subtitle: Text('${cfg.supportPhone} • ${cfg.supportHours}', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                    trailing: const Icon(Iconsax.arrow_right_3, size: 16, color: Colors.grey),
                    onTap: supportRepo.callSupport,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _iconCircle(Iconsax.sms, Colors.blue),
                    title: const Text('Email Driver Operations', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                    subtitle: Text('${cfg.supportEmail} • Appeals, disputes & claims', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Copy email',
                          icon: const Icon(Iconsax.copy, size: 18, color: Colors.grey),
                          onPressed: supportRepo.copySupportEmail,
                        ),
                        const Icon(Iconsax.arrow_right_3, size: 16, color: Colors.grey),
                      ],
                    ),
                    onTap: () => supportRepo.emailSupport(subject: 'Haujzo Pro Driver Support Request'),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _iconCircle(Iconsax.warning_2, Colors.red),
                    title: const Text('Emergency Safety Number', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                    subtitle: Text('${cfg.emergencyNumber} • Urgent roadside, accident & SOS', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                    trailing: const Icon(Iconsax.arrow_right_3, size: 16, color: Colors.grey),
                    onTap: supportRepo.callEmergency,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: _iconCircle(Iconsax.ticket, AvailColors.primary),
                    title: const Text('Open In-App Support Ticket', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                    subtitle: const Text('Submit commission, demurrage, or cargo incident claims', style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                    trailing: const Icon(Iconsax.arrow_right_3, size: 16, color: Colors.grey),
                    onTap: () => _showTicketModal(context, supportRepo),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // FAQs aligned with real app rules
            Container(
              padding: const EdgeInsets.all(16),
              decoration: _cardDecoration(dark),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Iconsax.info_circle, color: dark ? AvailColors.primary : AvailColors.secondary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Operational Rules, SLAs & FAQs',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: dark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildFaqItem(
                    dark: dark,
                    question: 'How are platform commission tiers calculated?',
                    answer:
                        'Haujzo Pro uses distance-tiered commission rates: Intra-City (<= 50 km): 15%, Medium (50–200 km): 15%, Long Haul (200–500 km): 12%, and Interstate (> 500 km): 10% (subject to live platform pricing config). Long-haul trips pay lower commission fees.',
                  ),
                  const Divider(height: 22),
                  _buildFaqItem(
                    dark: dark,
                    question: 'Why is my account blocked from accepting trips after a Cash job?',
                    answer:
                        'On Cash on Delivery (COD) bookings, you collect the full gross fare in cash, so the platform commission portion is added to your "Commission Owed" balance. New job dispatch locks automatically until you settle the balance via Paystack (MTN, Telecel, AirtelTigo Mobile Money or Card/Web Checkout).',
                  ),
                  const Divider(height: 22),
                  _buildFaqItem(
                    dark: dark,
                    question: 'Can I collect cash on a "Paid Online" booking?',
                    answer:
                        'No. If a booking shows "PAID ONLINE", the shipper has already paid through Paystack. Never demand cash from the shipper or receiver—your net payout is handled through platform settlement and an Official PDF Receipt is generated.',
                  ),
                  const Divider(height: 22),
                  _buildFaqItem(
                    dark: dark,
                    question: 'Why won\'t the app let me mark a trip Arrived or Delivered?',
                    answer:
                        'For anti-fraud protection, trip stages progress strictly in sequence and require your live GPS to be inside the pickup or dropoff geofence radius. Enable High-Accuracy GPS and ensure you are at the physical terminal.',
                  ),
                  const Divider(height: 22),
                  _buildFaqItem(
                    dark: dark,
                    question: 'How long do Didit KYC/KYB & Operations approval take?',
                    answer:
                        'Didit biometric & document checks complete in 1–5 minutes. Afterwards, Haujzo Portal operations conducts a final review of your Commercial Driver\'s License, ID, and roadworthiness (usually 2–24 business hours).',
                  ),
                  const Divider(height: 22),
                  _buildFaqItem(
                    dark: dark,
                    question: 'How do demurrage / waiting claims and shipper no-shows work?',
                    answer:
                        'Ensure you tap arrival only when physically inside the pickup/dropoff geofence so GPS dwell timestamps are recorded. Any detention or shipper no-show claim must be submitted within 14 days and is subject to Haujzo Portal audit and shipper recovery.',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Get.toNamed(AvailRoutes.termsOfService),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'View Terms of Service',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: dark ? Colors.white : Colors.black87),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Get.toNamed(AvailRoutes.privacyPolicy),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      'Privacy & Telematics',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: dark ? Colors.white : Colors.black87),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),
          ],
        );
      }),
    );
  }

  BoxDecoration _cardDecoration(bool dark) {
    return BoxDecoration(
      color: dark ? const Color(0xFF1E293B) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.15 : 0.02),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  Widget _iconCircle(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _buildFaqItem({required bool dark, required String question, required String answer}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          question,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
            color: dark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          answer,
          style: TextStyle(
            fontSize: 12.2,
            color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}
