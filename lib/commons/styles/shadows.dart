import 'package:flutter/material.dart';
import '../../utils/constants/colors.dart';

class AvailShadowStyle {
  static final verticalProductShadow = BoxShadow(
    color: AvailColors.darkgrey.withValues(alpha: 0.1),
    blurRadius: 50,
    spreadRadius: 7,
    offset: const Offset(0, 2),
  );

  static final horizontalProductShadow = BoxShadow(
    color: AvailColors.darkgrey.withValues(alpha: 0.1),
    blurRadius: 50,
    spreadRadius: 7,
    offset: const Offset(0, 2),
  );

  /// Modern luxury card shadow with subtle multi-layer ambient blur
  static final cardShadow = [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.04),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.02),
      blurRadius: 4,
      offset: const Offset(0, 1),
    ),
  ];

  /// Floating control & HUD bar shadow
  static final floatingShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.10),
      blurRadius: 20,
      spreadRadius: 0,
      offset: const Offset(0, 8),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];

  /// Soft vibrant brand orange glow for key action buttons & active beacons
  static final primaryGlow = [
    BoxShadow(
      color: AvailColors.primary.withValues(alpha: 0.28),
      blurRadius: 18,
      spreadRadius: 1,
      offset: const Offset(0, 6),
    ),
  ];

  /// Active online live green beacon glow
  static final liveGreenGlow = [
    BoxShadow(
      color: const Color(0xFF16A34A).withValues(alpha: 0.35),
      blurRadius: 14,
      spreadRadius: 2,
      offset: const Offset(0, 2),
    ),
  ];
}
