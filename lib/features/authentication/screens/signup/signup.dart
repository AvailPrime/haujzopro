import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/constants/sizes.dart';
import '../../../../routes/routes.dart';
import '../../controllers/signup_controller.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(SignupController());
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AvailColors.black : AvailColors.light,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black),
      ),
      body: SafeArea(
        child: SiteLayout(
          mobile: MaxWidthContainer(
            maxWidth: 640,
            alwaysDecorate: true,
            child: _buildSignupContent(context, controller, isDark),
          ),
          tablet: MaxWidthContainer(
            maxWidth: 640,
            alwaysDecorate: true,
            child: _buildSignupContent(context, controller, isDark),
          ),
          desktop: MaxWidthContainer(
            maxWidth: 680,
            alwaysDecorate: true,
            child: _buildSignupContent(context, controller, isDark),
          ),
        ),
      ),
    );
  }

  Widget _buildSignupContent(BuildContext context, SignupController controller, bool isDark) {
    final isWide = SiteLayout.isWide(context);
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? AvailSizes.defaultspace : 20,
        vertical: isWide ? AvailSizes.defaultspace : 20,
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
            const SizedBox(height: 16),
            Text(
              'Driver & Fleet Registration',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Register as an Independent Driver (KYC) or a Corporate Fleet Company (KYB).',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: AvailSizes.spacebtwsections),

            /// Account Type Segmented Tab (Individual Driver vs Corporate Fleet)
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
                      child: Material(
                        color: controller.accountType.value == 'individual'
                            ? AvailColors.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          onTap: () => controller.accountType.value = 'individual',
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Iconsax.user,
                                    size: 17,
                                    color: controller.accountType.value == 'individual'
                                        ? Colors.white
                                        : (isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Individual Driver',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: controller.accountType.value == 'individual'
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
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Material(
                        color: controller.accountType.value == 'business'
                            ? const Color(0xFF0F172A)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          onTap: () => controller.accountType.value = 'business',
                          borderRadius: BorderRadius.circular(10),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Iconsax.buildings,
                                    size: 17,
                                    color: controller.accountType.value == 'business'
                                        ? Colors.white
                                        : (isDark ? Colors.grey.shade400 : const Color(0xFF64748B)),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Company / Fleet',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: controller.accountType.value == 'business'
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
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            /// Verification Protocol Notice Banner
            Obx(() {
              final isBusiness = controller.accountType.value == 'business';
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isBusiness ? Colors.purple.shade50 : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isBusiness ? Colors.purple.shade200 : Colors.blue.shade200,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isBusiness ? Iconsax.buildings_2 : Iconsax.shield_security,
                      color: isBusiness ? Colors.purple.shade700 : Colors.blue.shade700,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isBusiness
                            ? 'Corporate Fleet & Logistics companies verify via DIDIT KYB (Business Registration & Director Verification). No individual truck or driving license required at sign up.'
                            : 'Independent drivers verify via DIDIT KYC (National ID/Passport + Commercial Driving License verification).',
                        style: TextStyle(
                          fontSize: 12,
                          color: isBusiness ? Colors.purple.shade900 : Colors.blue.shade900,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),

            const SizedBox(height: AvailSizes.spacebtwsections),

            /// Completely Separated Role-Specific Forms
            Form(
              key: controller.signupFormKey,
              child: Obx(() {
                if (controller.accountType.value == 'business') {
                  return _buildCompanySignupForm(context, controller);
                } else {
                  return _buildIndividualSignupForm(context, controller);
                }
              }),
            ),
          ],
        ),
      );
  }

  /// 1. COMPANY / FLEET SIGNUP FORM
  /// Strictly contains company legal and authorized contact details.
  /// ZERO fields for individual driver license or solo license plate.
  Widget _buildCompanySignupForm(BuildContext context, SignupController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Company Legal Name
        TextFormField(
          controller: controller.companyName,
          decoration: const InputDecoration(
            labelText: 'Company Legal Name',
            prefixIcon: Icon(Iconsax.building),
            hintText: 'e.g. Apex Haulage & Logistics Ltd',
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'Company legal name required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Tax ID / Registration Number
        TextFormField(
          controller: controller.registrationNumber,
          decoration: const InputDecoration(
            labelText: 'Business Reg No. / Tax ID (TIN)',
            prefixIcon: Icon(Iconsax.card),
            hintText: 'e.g. C002910492 / TIN-98214',
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'Registration number or Tax ID required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Company Headquarters Address
        TextFormField(
          controller: controller.businessAddress,
          decoration: const InputDecoration(
            labelText: 'Company Headquarters / Office Address',
            prefixIcon: Icon(Iconsax.location),
            hintText: 'e.g. 14 Industrial Area, Accra',
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'Business headquarters address required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Fleet Manager / Authorized Representative Name
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: controller.firstName,
                decoration: const InputDecoration(
                  labelText: 'Fleet Manager First Name',
                  prefixIcon: Icon(Iconsax.user),
                ),
                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: controller.lastName,
                decoration: const InputDecoration(
                  labelText: 'Fleet Manager Last Name',
                  prefixIcon: Icon(Iconsax.user),
                ),
                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Official Business Email
        TextFormField(
          controller: controller.email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Official Business Email',
            prefixIcon: Icon(Iconsax.direct),
            hintText: 'e.g. dispatch@apexhaulage.com',
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'Official business email required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Business Phone Number
        TextFormField(
          controller: controller.phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Official Business Phone',
            prefixIcon: Icon(Iconsax.call),
            hintText: 'e.g. +233 24 123 4567',
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'Phone number required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Fleet Multi-Truck Information Banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF0F172A).withValues(alpha: 0.15)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Iconsax.truck_fast, color: Color(0xFF0F172A), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Multi-Truck Fleet & Driver Roster',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Corporate Fleets do not register individual driver licenses or single vehicle plates here. After completing company DIDIT KYB verification, you will register your trucks, trailers, and assign company drivers in your Fleet Management dashboard.',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade700, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        // Password Field
        Obx(
          () => TextFormField(
            controller: controller.password,
            obscureText: controller.hidePassword.value,
            decoration: InputDecoration(
              labelText: 'Company Account Password',
              prefixIcon: const Icon(Iconsax.password_check),
              suffixIcon: IconButton(
                onPressed: () => controller.hidePassword.value = !controller.hidePassword.value,
                icon: Icon(controller.hidePassword.value ? Iconsax.eye_slash : Iconsax.eye),
              ),
            ),
            validator: (val) => val == null || val.length < 6 ? 'Min 6 chars' : null,
          ),
        ),

        const SizedBox(height: 14),

        // Terms of Service & Privacy Agreement Checkbox
        _buildTermsCheckbox(context, controller, isBusiness: true),

        const SizedBox(height: AvailSizes.spacebtwsections),

        // Submit Button
        SizedBox(
          width: double.infinity,
          child: Obx(
            () => ElevatedButton(
              onPressed: controller.isLoading.value ? null : () => controller.signup(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: controller.isLoading.value
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      'Register Corporate Fleet & Verify KYB',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  /// 2. INDIVIDUAL DRIVER SIGNUP FORM
  /// Contains driver personal credentials and primary vehicle information.
  Widget _buildIndividualSignupForm(BuildContext context, SignupController controller) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: controller.firstName,
                decoration: const InputDecoration(labelText: 'First Name', prefixIcon: Icon(Iconsax.user)),
                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: controller.lastName,
                decoration: const InputDecoration(labelText: 'Last Name', prefixIcon: Icon(Iconsax.user)),
                validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        TextFormField(
          controller: controller.email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Driver Email', prefixIcon: Icon(Iconsax.direct)),
          validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        TextFormField(
          controller: controller.phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone Number', prefixIcon: Icon(Iconsax.call)),
          validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        TextFormField(
          controller: controller.licenseNumber,
          decoration: const InputDecoration(
            labelText: 'Commercial Driving License No. (e.g. DL-98240-GH)',
            prefixIcon: Icon(Iconsax.card_tick),
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'Driver license number required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        Obx(
          () => DropdownButtonFormField<String>(
            initialValue: controller.selectedVehicleType.value,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Vehicle Category', prefixIcon: Icon(Iconsax.truck)),
            items: const [
              DropdownMenuItem(value: 'truck', child: Text('Truck / Freight Container', overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'flatbed', child: Text('Flatbed Trailer', overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'van', child: Text('Cargo Van', overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'motor', child: Text('Delivery Motor', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (val) {
              if (val != null) controller.selectedVehicleType.value = val;
            },
          ),
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        TextFormField(
          controller: controller.licensePlate,
          decoration: const InputDecoration(
            labelText: 'Primary License Plate Number',
            prefixIcon: Icon(Iconsax.card),
          ),
          validator: (val) => val == null || val.trim().isEmpty ? 'License plate required' : null,
        ),
        const SizedBox(height: AvailSizes.spacebtwinputfield),

        TextFormField(
          controller: controller.vehicleModel,
          decoration: const InputDecoration(
            labelText: 'Vehicle Model / Specs (Optional)',
            prefixIcon: Icon(Iconsax.setting_2),
          ),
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
            validator: (val) => val == null || val.length < 6 ? 'Min 6 chars' : null,
          ),
        ),

        const SizedBox(height: 14),

        // Terms of Service & Privacy Agreement Checkbox
        _buildTermsCheckbox(context, controller, isBusiness: false),

        const SizedBox(height: AvailSizes.spacebtwsections),

        SizedBox(
          width: double.infinity,
          child: Obx(
            () => ElevatedButton(
              onPressed: controller.isLoading.value ? null : () => controller.signup(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AvailColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: controller.isLoading.value
                  ? const CircularProgressIndicator(color: Colors.black)
                  : const Text(
                      'Complete Registration & Verify with DIDIT',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTermsCheckbox(BuildContext context, SignupController controller, {bool isBusiness = false}) {
    return Obx(
      () => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: controller.privacyPolicyAccepted.value,
              activeColor: AvailColors.primary,
              checkColor: Colors.black,
              onChanged: (val) => controller.privacyPolicyAccepted.value = val ?? false,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('I agree to the ', style: TextStyle(fontSize: 12, color: Colors.black87)),
                GestureDetector(
                  onTap: () => Get.toNamed(AvailRoutes.termsOfService, arguments: isBusiness ? 1 : 0),
                  child: const Text(
                    'Terms of Service',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue, decoration: TextDecoration.underline),
                  ),
                ),
                const Text(' and ', style: TextStyle(fontSize: 12, color: Colors.black87)),
                GestureDetector(
                  onTap: () => Get.toNamed(AvailRoutes.privacyPolicy),
                  child: const Text(
                    'Privacy Policy',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue, decoration: TextDecoration.underline),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
