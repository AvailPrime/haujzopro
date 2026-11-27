import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../commons/widgets/loader/avail_custom_loader.dart';
import '../../commons/widgets/loader/loaders.dart';
import '../../features/personalization/controllers/localization_controller.dart';
import '../constants/colors.dart';
import '../constants/sizes.dart';
import '../helpers/helper_functions.dart';

class AvailFullScreenLoader {
  static bool _isLoading = false;
  static Timer? _autoTimeoutTimer;

  static void _startAutoTimeout([VoidCallback? onCancel]) {
    _autoTimeoutTimer?.cancel();
    _autoTimeoutTimer = Timer(const Duration(seconds: 90), () {
      if (_isLoading) {
        stopLoading();
        onCancel?.call();
        AvailLoaders.warningSnackBar(
          title: 'Connection Timeout',
          message: 'Request took too long to complete. Please check your payment status or try again.',
        );
      }
    });
  }

  static void openLoadingDialog(String text, [String? _]) {
    _open(text);
  }

  static void openDialog(String text) {
    _open(text);
  }

  static void _open(String text) {
    if (_isLoading) {
      stopLoading();
    }
    _isLoading = true;
    _startAutoTimeout();

    Get.dialog(
      PopScope(
        canPop: false,
        child: Container(
          color: (Get.context != null && AvailHelperFunctions.isDarkMode(Get.context!))
              ? Colors.black.withValues(alpha: 0.7)
              : AvailColors.darkergrey.withValues(alpha: 0.5),
          height: double.infinity,
          width: double.infinity,
          child: AvailCustomLoader(
            text: text,
            showCard: true,
          ),
        ),
      ),
      barrierDismissible: false,
    );
  }

  /// Open a high-end Paystack payment loading dialog (matching avail_Ecommerce_App)
  static void openCheckoutLoading(
    double amount, {
    String? subTitle,
    Future<void> Function()? onManualVerify,
    VoidCallback? onCancel,
  }) {
    if (Get.overlayContext == null) return;

    if (_isLoading) {
      stopLoading();
    }
    _isLoading = true;
    _startAutoTimeout(onCancel);

    final isDark = Get.context != null && AvailHelperFunctions.isDarkMode(Get.context!);

    showDialog(
      context: Get.overlayContext!,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Material(
          color: Colors.transparent,
          child: Stack(
            children: [
              // 1. Blurred Backdrop (Glassmorphism)
              BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                child: Container(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.7)
                      : Colors.black.withValues(alpha: 0.45),
                ),
              ),

              // 2. Centered Professional Card
              Center(
                child: Container(
                  width: 310,
                  padding: const EdgeInsets.all(AvailSizes.lg),
                  decoration: BoxDecoration(
                    color: isDark ? AvailColors.dark : AvailColors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top Security Icon
                      Container(
                        padding: const EdgeInsets.all(AvailSizes.md),
                        decoration: BoxDecoration(
                          color: AvailColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Iconsax.shield_tick5,
                          color: AvailColors.primary,
                          size: 40,
                        ),
                      ),
                      const SizedBox(height: AvailSizes.md),

                      // Information Title
                      Text(
                        'Secure Processing',
                        style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: AvailSizes.xs),

                      // Amount Row
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AvailColors.darkergrey.withValues(alpha: 0.5)
                              : AvailColors.grey.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Commission Fee:',
                              style: Theme.of(ctx).textTheme.labelLarge?.copyWith(color: AvailColors.darkgrey),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              LocalizationController.instance.getFormattedPrice(amount),
                              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: AvailSizes.md),

                      // Dynamic Subtitle
                      Text(
                        subTitle ?? 'Verifying your payment connection with Paystack. Please do not close the app.',
                        textAlign: TextAlign.center,
                        style: Theme.of(ctx).textTheme.bodySmall?.copyWith(color: AvailColors.darkgrey),
                      ),

                      const SizedBox(height: AvailSizes.md),

                      // Security Checklist
                      Column(
                        children: [
                          _buildSecurityStep(ctx, Iconsax.lock, 'End-to-End Encryption'),
                          const SizedBox(height: 8),
                          _buildSecurityStep(ctx, Iconsax.activity, 'Verifying Paystack Gateway...'),
                          const SizedBox(height: 8),
                          _buildSecurityStep(ctx, Iconsax.shield_search, 'Fraud Protection Active'),
                        ],
                      ),

                      const SizedBox(height: AvailSizes.spacebtwsections),

                      // Animated Loader
                      const SizedBox(
                        height: 38,
                        width: 38,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          valueColor: AlwaysStoppedAnimation<Color>(AvailColors.primary),
                        ),
                      ),

                      const SizedBox(height: AvailSizes.md),

                      // Footer Trust Badges
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.verified_user, size: 14, color: Colors.green),
                          const SizedBox(width: 6),
                          Text(
                            'PCI-DSS COMPLIANT',
                            style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                                  color: Colors.green,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.0,
                                  fontSize: 9,
                                ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(Icons.security, size: 14, color: Colors.blue),
                          const SizedBox(width: 6),
                          Text(
                            '256-BIT SSL',
                            style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                                  color: Colors.blue,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.0,
                                  fontSize: 9,
                                ),
                          ),
                        ],
                      ),

                      if (onManualVerify != null) ...[
                        const SizedBox(height: AvailSizes.md),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              await onManualVerify();
                            },
                            icon: const Icon(Iconsax.refresh, size: 16, color: Colors.black),
                            label: const Text(
                              'I Have Paid / Verify Payment',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: AvailSizes.xs),

                      TextButton.icon(
                        onPressed: () {
                          stopLoading();
                          onCancel?.call();
                        },
                        icon: const Icon(Icons.close, size: 14, color: Colors.grey),
                        label: const Text(
                          'Cancel Processing',
                          style: TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildSecurityStep(BuildContext context, IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Colors.green.withValues(alpha: 0.7)),
        const SizedBox(width: 12),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AvailColors.darkgrey),
        ),
        const Spacer(),
        const Icon(Icons.check, size: 14, color: Colors.green),
      ],
    );
  }

  static void stopLoading() {
    _autoTimeoutTimer?.cancel();
    if (_isLoading) {
      if (Get.isDialogOpen ?? false) {
        Get.back();
      } else if (Get.overlayContext != null && Navigator.of(Get.overlayContext!, rootNavigator: true).canPop()) {
        Navigator.of(Get.overlayContext!, rootNavigator: true).pop();
      }
    }
    _isLoading = false;
  }

  static bool isLoading() => _isLoading;
}
