import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import '../../../utils/constants/colors.dart';
import '../../../utils/constants/image_strings.dart';
import '../../../utils/helpers/helper_functions.dart';

/// Reusable Haujzo Pro brand logo widget that renders crisply on both
/// light and dark themes across Web, Desktop, Tablet, and Mobile.
class HaujzoBrandLogo extends StatelessWidget {
  const HaujzoBrandLogo({
    super.key,
    this.height = 36,
    this.width,
    this.compact = false,
    this.showSubtitle = false,
  });

  const HaujzoBrandLogo.badge({
    super.key,
    this.height = 38,
    this.width = 38,
  })  : compact = true,
        showSubtitle = false;

  final double height;
  final double? width;
  final bool compact;
  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);

    if (compact) {
      return Container(
        width: width ?? height,
        height: height,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: dark ? Colors.white24 : AvailColors.primary.withValues(alpha: 0.25),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Image.asset(
          AvailImages.appLogo,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(
            Iconsax.truck_fast,
            color: AvailColors.primary,
            size: 20,
          ),
        ),
      );
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dark ? 10 : 4,
        vertical: dark ? 5 : 2,
      ),
      decoration: dark
          ? BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            )
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            AvailImages.appLogo,
            height: height,
            width: width,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AvailColors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 20),
                ),
                const SizedBox(width: 8),
                const Text(
                  'HAUJZO PRO',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: AvailColors.primary,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
          if (showSubtitle) ...[
            const SizedBox(width: 8),
            Text(
              'PRO',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: AvailColors.primary,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
