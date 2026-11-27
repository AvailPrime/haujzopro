import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../data/services/web_update_service.dart';
import '../../../utils/constants/colors.dart';

class WebUpdateBanner extends StatelessWidget {
  const WebUpdateBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || !Get.isRegistered<WebUpdateService>()) {
      return const SizedBox.shrink();
    }

    final updateService = WebUpdateService.instance;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Obx(() {
        if (!updateService.isUpdateAvailable.value ||
            updateService.isBannerDismissed.value) {
          return const SizedBox.shrink();
        }

        final seconds = updateService.countdownSeconds.value;
        final isReloading = updateService.isReloading.value;
        final versionLabel = updateService.latestVersionLabel.value;

        return SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AvailColors.secondary,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AvailColors.primary.withValues(alpha: 0.45),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: isReloading
                              ? const Padding(
                                  padding: EdgeInsets.all(9),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: AvailColors.primary,
                                  ),
                                )
                              : const Icon(
                                  Icons.system_update_alt_rounded,
                                  color: AvailColors.primary,
                                  size: 20,
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                versionLabel.isNotEmpty
                                    ? 'New Haujzo Pro update ($versionLabel)'
                                    : 'New Haujzo Pro update available',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isReloading
                                    ? 'Applying latest deployment now...'
                                    : 'Refreshing automatically in ${seconds}s for the latest changes.',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!isReloading) ...[
                          TextButton(
                            onPressed: updateService.snoozeUpdatePrompt,
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  Colors.white.withValues(alpha: 0.78),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Later',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                          const SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: updateService.applyUpdateNow,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              'Update Now',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
