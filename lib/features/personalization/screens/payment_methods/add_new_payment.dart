import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

import '../../../../commons/widgets/appBar/notification_bell_icon.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../commons/widgets/login_signup/country_picker.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/country_codes.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/helpers/helper_functions.dart';
import '../../../shop/models/payment_details_model.dart';
import '../../controllers/payment_controller.dart';

class AddNewPaymentScreen extends StatefulWidget {
  final PaymentDetailsModel? paymentToEdit;

  const AddNewPaymentScreen({super.key, this.paymentToEdit});

  @override
  State<AddNewPaymentScreen> createState() => _AddNewPaymentScreenState();
}

class _AddNewPaymentScreenState extends State<AddNewPaymentScreen> {
  @override
  void initState() {
    super.initState();
    final controller = PaymentController.instance;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.paymentToEdit != null) {
        controller.prepareEditPayment(widget.paymentToEdit!);
      } else {
        controller.clearFormFields();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = PaymentController.instance;
    final isEditing = widget.paymentToEdit != null;
    final dark = AvailHelperFunctions.isDarkMode(context);

    final bgColor = dark ? AvailColors.dark : const Color(0xFFF8FAFC);
    final cardColor = dark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = dark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final titleColor = dark ? Colors.white : const Color(0xFF0F172A);

    final networks = [
      {
        'name': 'MTN Mobile Money',
        'code': 'mtn',
        'image': AvailImages.mtn,
        'prefix': '024, 054, 055, 059',
        'accentColor': const Color(0xFFFFCC00),
      },
      {
        'name': 'Telecel Cash',
        'code': 'telecel',
        'image': AvailImages.telecel,
        'prefix': '020, 050',
        'accentColor': const Color(0xFFE60000),
      },
      {
        'name': 'AirtelTigo Money',
        'code': 'airteltigo',
        'image': AvailImages.airteltigo,
        'prefix': '027, 057, 026, 056',
        'accentColor': const Color(0xFF003399),
      },
    ];

    final isDesktop = SiteLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: bgColor,
      drawer: isDesktop ? const WebDrawer() : null,
      appBar: AppBar(
        title: Text(
          isEditing ? 'Edit Wallet' : 'Add Wallet',
          style: TextStyle(color: titleColor, fontWeight: FontWeight.bold, fontSize: 20),
        ),
        backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Iconsax.arrow_left, color: titleColor),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: const [
          NotificationBellIcon(),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: cardColor,
          border: Border(top: BorderSide(color: borderColor)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, -4)),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () async {
                if (controller.paymentFormKey.currentState?.validate() ?? false) {
                  if (isEditing) {
                    final success = await controller.updateExistingPayment(widget.paymentToEdit!);
                    if (success && context.mounted) {
                      Navigator.of(context).maybePop(true);
                    }
                  } else {
                    final success = await controller.addNewPayment();
                    if (success && context.mounted) {
                      Navigator.of(context).maybePop(true);
                    }
                  }
                }
              },
              icon: Icon(
                isEditing ? Iconsax.tick_circle : Iconsax.shield_tick,
                color: Colors.black,
                size: 20,
              ),
              label: Text(
                isEditing ? 'Update Wallet Details' : 'Save Wallet Securely',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AvailColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: ResponsiveContentContainer(
          maxWidth: 720,
          child: Form(
            key: controller.paymentFormKey,
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Info Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AvailColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Iconsax.wallet_3, color: Colors.black87, size: 22),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEditing ? 'Update Settlement Account' : 'Mobile Money Settlement Account',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isEditing
                                ? 'Update your Mobile Money number or registered account name for smooth commission settlements and instant carrier payouts.'
                                : 'Enter your active Mobile Money number. It will be securely stored for instant 1-tap commission payments and driver earnings payouts.',
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 2. Select Network Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'CHOOSE OPERATOR',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.9,
                      color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AvailColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'GHANA MOMO',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: dark ? AvailColors.primary : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Obx(() {
                final currentNetwork = controller.selectedNetwork.value;

                return Column(
                  children: networks.map((net) {
                    final code = net['code'] as String;
                    final name = net['name'] as String;
                    final image = net['image'] as String;
                    final prefix = net['prefix'] as String;
                    final isSelected = currentNetwork == code;

                    return InkWell(
                      onTap: () => controller.selectedNetwork.value = code,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected ? AvailColors.primary : borderColor,
                            width: isSelected ? 2 : 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isSelected ? AvailColors.primary.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.01),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Image.asset(
                                image,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Icon(Iconsax.wallet_3, color: Colors.black87, size: 22),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Prefixes: $prefix',
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected ? AvailColors.primary : Colors.grey.shade400,
                                  width: 2,
                                ),
                              ),
                              child: isSelected
                                  ? Center(
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AvailColors.primary,
                                        ),
                                      ),
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              }),

              const SizedBox(height: 16),

              // 3. Country & Number Form Card
              Text(
                'WALLET DETAILS',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.9,
                  color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Country of Account', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Obx(
                      () => AvailCountryPicker(
                        selectedCountry: controller.selectedCountryObject.value,
                        countries: AvailCountry.momoCountries,
                        onCountrySelected: (country) {
                          controller.selectedCountryObject.value = country;
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Mobile Number', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: controller.mobileNumberController,
                      keyboardType: TextInputType.phone,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: titleColor),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your Mobile Money number';
                        }
                        final digits = value.replaceAll(RegExp(r'\D'), '');
                        if (digits.length < 9) {
                          return 'Enter a valid phone number (at least 9 digits)';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g. 055 123 4567 or 244 000 000',
                        prefixIcon: const Icon(Iconsax.call, color: AvailColors.primary),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                          onPressed: () => controller.mobileNumberController.clear(),
                        ),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AvailColors.primary, width: 2)),
                        filled: true,
                        fillColor: dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Registered Account Name', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: controller.accountNameController,
                      textCapitalization: TextCapitalization.words,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: titleColor),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter the exact name registered on this wallet';
                        }
                        if (value.trim().split(RegExp(r'\s+')).length < 2) {
                          return 'Enter full registered account name (First & Last name)';
                        }
                        return null;
                      },
                      decoration: InputDecoration(
                        hintText: 'e.g. Kwame Mensah',
                        helperText: 'Must match the name registered on your Mobile Money account for payout verification',
                        helperMaxLines: 2,
                        prefixIcon: const Icon(Iconsax.user_tick, color: AvailColors.primary),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                          onPressed: () => controller.accountNameController.clear(),
                        ),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: borderColor)),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AvailColors.primary, width: 2)),
                        filled: true,
                        fillColor: dark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.lock_outline, size: 14, color: Colors.grey),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Your phone number & account name are verified against Paystack before payouts.',
                            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
