import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../utils/constants/colors.dart';
import '../../../utils/constants/image_strings.dart';
import '../../../utils/constants/sizes.dart';

/// A modern, professional, high-performance custom loader for Haujzo Pro & Avail Platform,
/// exactly matching the implementation in avail_Ecommerce_Admin_Panel.
class AvailCustomLoader extends StatefulWidget {
  const AvailCustomLoader({
    super.key,
    this.text,
    this.textStyle,
    this.showCard = true,
    this.size = 52.0,
    this.color = AvailColors.primary,
    this.logoPath = AvailImages.appLogo,
  });

  final String? text;
  final TextStyle? textStyle;
  final bool showCard;
  final double size;
  final Color color;
  final String logoPath;

  @override
  State<AvailCustomLoader> createState() => _AvailCustomLoaderState();
}

class _AvailCustomLoaderState extends State<AvailCustomLoader> with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _dotController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _dotController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    Widget loaderContent = SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Brand Logo Container with Pulsing Glow Ring
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final scale = 0.95 + (_pulseController.value * 0.1);
              final glowOpacity = 0.2 + (_pulseController.value * 0.35);

              return Stack(
                alignment: Alignment.center,
                children: [
                  // Outer Pulse Glow Ring
                  Transform.scale(
                    scale: scale * 1.25,
                    child: Container(
                      width: widget.size,
                      height: widget.size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: widget.color.withValues(alpha: glowOpacity * 0.35),
                        boxShadow: [
                          BoxShadow(
                            color: widget.color.withValues(alpha: glowOpacity),
                            blurRadius: 16,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Center Logo Image / Icon Box
                  Transform.scale(
                    scale: scale,
                    child: Container(
                      width: widget.size,
                      height: widget.size,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isDark ? AvailColors.darkergrey : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: widget.color.withValues(alpha: 0.35), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          widget.logoPath,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Image.asset(
                            'assets/logos/launch_logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.local_shipping_rounded,
                              color: widget.color,
                              size: widget.size * 0.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: AvailSizes.sm),

          // Smooth 3-Dot Bouncing Wave Indicator
          AnimatedBuilder(
            animation: _dotController,
            builder: (context, child) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (index) {
                  final delay = index * 0.2;
                  final progress = (_dotController.value - delay) % 1.0;
                  final sineVal = math.sin(progress * math.pi * 2);
                  final offsetY = sineVal < 0 ? 0.0 : -sineVal * 5.0;
                  final opacity = 0.35 + ((sineVal + 1) / 2) * 0.65;

                  return Transform.translate(
                    offset: Offset(0, offsetY),
                    child: Opacity(
                      opacity: opacity.clamp(0.3, 1.0),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: widget.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),

          if (widget.text != null && widget.text!.isNotEmpty) ...[
            const SizedBox(height: AvailSizes.xs),
            Text(
              widget.text!,
              textAlign: TextAlign.center,
              style: widget.textStyle ??
                  Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                        color: isDark ? Colors.white70 : AvailColors.darkergrey,
                      ),
            ),
          ],
        ],
      ),
    );

    if (widget.showCard) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          constraints: const BoxConstraints(maxWidth: 320),
          decoration: BoxDecoration(
            color: isDark ? AvailColors.dark.withValues(alpha: 0.95) : Colors.white.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 20,
                spreadRadius: 1,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: loaderContent,
        ),
      );
    }

    return Center(child: loaderContent);
  }
}
