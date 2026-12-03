import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/constants/sizes.dart';
import '../../controllers/login_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _soloFormKey = GlobalKey<FormState>();
  final _companyFormKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(LoginController());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AvailColors.black : AvailColors.light,
      body: SafeArea(
        child: SiteLayout(
          mobile: MaxWidthContainer(
            maxWidth: 500,
            alwaysDecorate: true,
            child: _buildLoginContent(context, controller, isDark),
          ),
          tablet: MaxWidthContainer(
            maxWidth: 500,
            alwaysDecorate: true,
            child: _buildLoginContent(context, controller, isDark),
          ),
          desktop: MaxWidthContainer(
            maxWidth: 500,
            alwaysDecorate: true,
            child: _buildLoginContent(context, controller, isDark),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginContent(BuildContext context, LoginController controller, bool isDark) {
    final isWide = SiteLayout.isWide(context);
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? AvailSizes.defaultspace : 20,
        vertical: isWide ? 40 : 28,
      ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset(
              AvailImages.haujzoProLogo,
              height: 46,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(Iconsax.truck_fast, size: 42, color: AvailColors.primary),
            ),
            const SizedBox(height: 18),
            Text(
              'Welcome Back, Driver!',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Sign in to access assigned freight trips, navigation, and live deliveries.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 24),

            // Mode Switcher Tabs
            Obx(
              () => Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => controller.isCompanyDriverTab.value = false,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                          decoration: BoxDecoration(
                            color: !controller.isCompanyDriverTab.value
                                ? AvailColors.primary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: !controller.isCompanyDriverTab.value
                                ? [
                                    BoxShadow(
                                      color: AvailColors.primary.withValues(alpha: 0.28),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Owner / Solo Driver',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                fontFamily: 'Poppins',
                                color: !controller.isCompanyDriverTab.value
                                    ? Colors.white
                                    : (isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => controller.isCompanyDriverTab.value = true,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                          decoration: BoxDecoration(
                            color: controller.isCompanyDriverTab.value
                                ? AvailColors.primary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: controller.isCompanyDriverTab.value
                                ? [
                                    BoxShadow(
                                      color: AvailColors.primary.withValues(alpha: 0.28),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Iconsax.truck,
                                  size: 15,
                                  color: controller.isCompanyDriverTab.value
                                      ? Colors.white
                                      : (isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Company Driver',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                    fontFamily: 'Poppins',
                                    color: controller.isCompanyDriverTab.value
                                        ? Colors.white
                                        : (isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Tab 1: Solo Driver / Fleet Owner (Email + Password)
            Obx(() {
              if (controller.isCompanyDriverTab.value) {
                return _buildCompanyDriverForm(controller, isDark);
              }
              return _buildSoloDriverForm(controller);
            }),
          ],
        ),
      );
  }

  Widget _buildSoloDriverForm(LoginController controller) {
    return Form(
      key: _soloFormKey,
      child: Column(
        children: [
          TextFormField(
            controller: controller.email,
            decoration: const InputDecoration(
              labelText: 'Email Address',
              prefixIcon: Icon(Iconsax.direct_right),
            ),
            validator: (val) => val == null || val.isEmpty ? 'Enter valid email' : null,
          ),
          const SizedBox(height: AvailSizes.spacebtwinputfield),

          Obx(
            () => TextFormField(
              controller: controller.password,
              obscureText: controller.hidePassword.value,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Iconsax.password_check),
                suffixIcon: IconButton(
                  onPressed: () => controller.hidePassword.value = !controller.hidePassword.value,
                  icon: Icon(controller.hidePassword.value ? Iconsax.eye_slash : Iconsax.eye),
                ),
              ),
              validator: (val) => val == null || val.length < 6 ? 'Password must be at least 6 chars' : null,
            ),
          ),

          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _showForgotPasswordDialog(context, controller),
              child: const Text(
                'Forgot Password?',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: AvailColors.primary,
                ),
              ),
            ),
          ),

          const SizedBox(height: AvailSizes.spacebtwitems),

          SizedBox(
            width: double.infinity,
            child: Obx(
              () => ElevatedButton(
                onPressed: controller.isLoading.value ? null : () => controller.emailAndPasswordSignIn(_soloFormKey),
                child: controller.isLoading.value
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text(
                        'Sign In',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          fontFamily: 'Poppins',
                          letterSpacing: 0.3,
                        ),
                      ),
              ),
            ),
          ),

          const SizedBox(height: AvailSizes.spacebtwitems),

          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Get.toNamed(AvailRoutes.signup),
              child: const Text('Create Driver or Fleet Account'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyDriverForm(LoginController controller, bool isDark) {
    return Form(
      key: _companyFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.25)),
            ),
            child: const Row(
              children: [
                Icon(Iconsax.info_circle, size: 20, color: Colors.blue),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Log in with the phone number & 4-6 digit PIN set by your fleet company manager.',
                    style: TextStyle(fontSize: 11, color: Colors.blue),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Driver Phone Number
          TextFormField(
            controller: controller.driverPhone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Driver Phone Number *',
              hintText: 'e.g. 0241234567 or +233...',
              prefixIcon: Icon(Iconsax.call),
            ),
            validator: (val) => val == null || val.trim().isEmpty ? 'Enter your registered phone number' : null,
          ),
          const SizedBox(height: AvailSizes.spacebtwinputfield),

          // Driver PIN
          Obx(
            () => TextFormField(
              controller: controller.driverPin,
              obscureText: controller.hideDriverPin.value,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: 'Driver App PIN *',
                hintText: '4-6 digit passcode (e.g. 123456)',
                prefixIcon: const Icon(Iconsax.key),
                counterText: '',
                suffixIcon: IconButton(
                  onPressed: () => controller.hideDriverPin.value = !controller.hideDriverPin.value,
                  icon: Icon(controller.hideDriverPin.value ? Iconsax.eye_slash : Iconsax.eye),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) return 'Enter your driver PIN';
                if (val.trim().length < 4 || val.trim().length > 6) return 'PIN must be 4 to 6 digits';
                return null;
              },
            ),
          ),

          const SizedBox(height: AvailSizes.spacebtwsections),

          SizedBox(
            width: double.infinity,
            child: Obx(
              () => ElevatedButton(
                onPressed: controller.isLoading.value ? null : () => controller.companyDriverSignIn(_companyFormKey),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AvailColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: controller.isLoading.value
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                    : const Text(
                        'Driver Sign In 🚚',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black),
                      ),
              ),
            ),
          ),

          const SizedBox(height: 16),
          Center(
            child: Text(
              'Don\'t have a PIN? Contact your company fleet manager.',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showForgotPasswordDialog(BuildContext context, LoginController controller) async {
    final resetEmailController = TextEditingController(text: controller.email.text.trim());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Iconsax.key, color: AvailColors.primary, size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Reset Password',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter your registered driver or fleet email address and we will send you a password reset link.',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: isDark ? Colors.grey.shade300 : Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: resetEmailController,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Email Address',
                prefixIcon: Icon(Iconsax.direct_right),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          Obx(
            () => ElevatedButton(
              onPressed: controller.isLoading.value
                  ? null
                  : () async {
                      final sent = await controller.sendPasswordResetEmail(resetEmailController.text);
                      if (sent && dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                    },
              child: controller.isLoading.value
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Send Reset Link'),
            ),
          ),
        ],
      ),
    );

    resetEmailController.dispose();
  }
}
