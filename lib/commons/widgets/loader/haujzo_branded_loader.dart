import 'package:flutter/material.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import 'avail_custom_loader.dart';

/// Branded Haujzo Pro loader widget wrapping the high-performance AvailCustomLoader
/// matching the exact implementation from avail_Ecommerce_Admin_Panel.
class HaujzoBrandedLoader extends StatelessWidget {
  const HaujzoBrandedLoader({
    super.key,
    this.message = 'Generating Official Receipt...',
    this.subMessage = 'Preparing encrypted PDF document',
    this.logoSize = 52.0,
  });

  final String message;
  final String subMessage;
  final double logoSize;

  @override
  Widget build(BuildContext context) {
    return AvailCustomLoader(
      text: message,
      size: logoSize,
      color: AvailColors.primary,
      logoPath: AvailImages.appLogo,
      showCard: true,
    );
  }
}
