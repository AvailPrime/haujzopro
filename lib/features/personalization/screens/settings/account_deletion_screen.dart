import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../../shop/controllers/active_jobs_controller.dart';
import '../../../shop/controllers/driver_earnings_controller.dart';

class AccountDeletionScreen extends StatefulWidget {
  const AccountDeletionScreen({super.key});

  @override
  State<AccountDeletionScreen> createState() => _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends State<AccountDeletionScreen> {
  final _storage = GetStorage();
  final _noteController = TextEditingController();
  final _passwordController = TextEditingController();

  String _selectedReason = 'No longer operating on Haujzo Pro';
  bool _understoodRetention = false;
  bool _isDeleting = false;
  bool _obscurePassword = true;

  final List<String> _reasons = const [
    'No longer operating on Haujzo Pro',
    'Switching to a Corporate Fleet Carrier account',
    'Privacy or data telematics concerns',
    'Technical or dispatch experience issues',
    'Other reason',
  ];

  @override
  void dispose() {
    _noteController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _isCompanyDriver => _storage.read('is_company_driver') == true;

  double get _commissionOwed {
    if (Get.isRegistered<DriverEarningsController>()) {
      return Get.find<DriverEarningsController>().commissionOwed.value;
    }
    return 0.0;
  }

  int get _activeJobsCount {
    if (Get.isRegistered<ActiveJobsController>()) {
      return Get.find<ActiveJobsController>().activeBookings.length;
    }
    return 0;
  }

  bool get _hasBlockingObligations =>
      _isCompanyDriver || _commissionOwed > 0.005 || _activeJobsCount > 0;

  Future<void> _confirmAndDeleteAccount() async {
    if (!_understoodRetention) {
      Get.snackbar(
        'Confirmation Required',
        'Please acknowledge the permanent account deletion notice before proceeding.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange.shade800,
        colorText: Colors.white,
      );
      return;
    }

    if (_hasBlockingObligations) {
      Get.snackbar(
        'Action Blocked',
        'Please resolve active trips or pending platform commission balances first.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade800,
        colorText: Colors.white,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Iconsax.warning_2, color: Colors.red.shade800, size: 24),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Delete Account Now?',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: const Text(
          'Your Haujzo Pro account, profile details, saved payout wallets, and fleet records will be permanently deleted right away.\n\n'
          'This action is immediate and cannot be undone.',
          style: TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
            child: const Text(
              'Yes, Delete Permanently',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await _executeDeletion();
  }

  Future<void> _executeDeletion({String? password}) async {
    setState(() => _isDeleting = true);

    try {
      await AuthenticationRepository.instance.deleteAccount(
        password: password,
        reason: _selectedReason,
        notes: _noteController.text.trim(),
      );

      Get.snackbar(
        'Account Deleted',
        'Your Haujzo Pro account and personal data have been permanently deleted.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green.shade800,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        if (mounted) {
          setState(() => _isDeleting = false);
          await _promptPasswordForReauth();
        }
        return;
      }
      Get.snackbar(
        'Deletion Failed',
        e.message ?? 'Could not complete account deletion (${e.code}).',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade800,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
    } catch (e) {
      Get.snackbar(
        'Deletion Failed',
        'Unable to delete account: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.shade800,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<void> _promptPasswordForReauth() async {
    _passwordController.clear();
    final email = AuthenticationRepository.instance.authUser?.email ??
        FirebaseAuth.instance.currentUser?.email ??
        '';

    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Iconsax.lock, color: AvailColors.primary, size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Confirm Your Password',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'For your security, please enter your password${email.isNotEmpty ? " for $email" : ""} to permanently delete your account right now.',
                style: const TextStyle(fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Account Password',
                  prefixIcon: const Icon(Iconsax.key, size: 18),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword ? Iconsax.eye_slash : Iconsax.eye, size: 18),
                    onPressed: () => setDialogState(() => _obscurePassword = !_obscurePassword),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: () {
                final pwd = _passwordController.text;
                if (pwd.isEmpty) return;
                Navigator.of(ctx).pop(pwd);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
              child: const Text(
                'Confirm & Delete',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    if (password != null && password.isNotEmpty && mounted) {
      await _executeDeletion(password: password);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Delete Account',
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
          // Warning Header
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: dark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: dark ? Colors.red.withValues(alpha: 0.4) : Colors.red.shade200,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Iconsax.warning_2,
                      color: dark ? Colors.red.shade300 : Colors.red.shade800,
                      size: 24,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Immediate & Permanent Account Deletion',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: dark ? Colors.red.shade200 : Colors.red.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Deleting your account immediately removes your Haujzo Pro login, driver profile, saved payout wallets, and vehicle details. This action is permanent and cannot be undone.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: dark ? Colors.red.shade200 : Colors.red.shade900,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Pre-Deletion Eligibility Check
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardDecoration(dark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pre-Deletion Clearance Check',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: dark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 12),
                _checkRow(
                  dark: dark,
                  label: 'Account Ownership',
                  status: _isCompanyDriver
                      ? 'Company Roster Driver (Managed by Fleet)'
                      : 'Independent / Fleet Owner Account',
                  ok: !_isCompanyDriver,
                ),
                const Divider(height: 16),
                _checkRow(
                  dark: dark,
                  label: 'Active In-Progress Freight Jobs',
                  status: _activeJobsCount == 0
                      ? 'None (Cleared)'
                      : '$_activeJobsCount Active Trip(s) Remaining',
                  ok: _activeJobsCount == 0,
                ),
                const Divider(height: 16),
                _checkRow(
                  dark: dark,
                  label: 'Pending Platform Commission Owed',
                  status: _commissionOwed <= 0.005
                      ? 'Settled (${AvailFormatter.formatCurrency(0)})'
                      : '${AvailFormatter.formatCurrency(_commissionOwed)} Outstanding',
                  ok: _commissionOwed <= 0.005,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // What is Deleted vs Retained
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardDecoration(dark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Data Purge & Legal Retention Policy',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: dark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '• Deleted Immediately: Your sign-in credentials, profile photo, saved Mobile Money payout wallets, push notification tokens, and live GPS location tracking.\n'
                  '• Retained in Compliance Archive: Basic identity/contact snapshot, vehicle & CDL records, completed freight waybills, trip earnings/commission totals, and transaction ledger as required by commercial transport laws, tax regulations, and fraud prevention.',
                  style: TextStyle(
                    fontSize: 12,
                    color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Reason & Notes
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _cardDecoration(dark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reason for Leaving (Optional)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: dark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 10),
                ..._reasons.map((r) {
                  final sel = _selectedReason == r;
                  return InkWell(
                    onTap: () => setState(() => _selectedReason = r),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(
                            sel ? Icons.radio_button_checked : Icons.radio_button_off,
                            size: 18,
                            color: sel ? AvailColors.primary : Colors.grey,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              r,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                                color: dark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Additional feedback (optional)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _understoodRetention,
                  activeColor: Colors.red.shade700,
                  onChanged: (v) => setState(() => _understoodRetention = v ?? false),
                  title: Text(
                    'I understand that my account and personal profile data will be permanently deleted right away and cannot be recovered.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: dark ? Colors.grey.shade300 : Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (_isDeleting || _hasBlockingObligations) ? null : _confirmAndDeleteAccount,
              icon: _isDeleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Iconsax.trash, color: Colors.white, size: 18),
              label: Text(
                _isDeleting
                    ? 'Deleting Account...'
                    : (_hasBlockingObligations
                        ? 'Resolve Obligations Above to Delete'
                        : 'Delete My Account Now'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade800,
                disabledBackgroundColor: dark ? const Color(0xFF334155) : Colors.grey.shade400,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _checkRow({
    required bool dark,
    required String label,
    required String status,
    required bool ok,
  }) {
    return Row(
      children: [
        Icon(
          ok ? Iconsax.tick_circle : Iconsax.close_circle,
          color: ok ? Colors.green : Colors.red,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.5,
                  color: dark ? Colors.white : Colors.black87,
                ),
              ),
              Text(
                status,
                style: TextStyle(
                  fontSize: 11.5,
                  color: ok
                      ? (dark ? Colors.green.shade300 : Colors.green.shade800)
                      : (dark ? Colors.red.shade300 : Colors.red.shade800),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  BoxDecoration _cardDecoration(bool dark) {
    return BoxDecoration(
      color: dark ? const Color(0xFF1E293B) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.15 : 0.02),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}
