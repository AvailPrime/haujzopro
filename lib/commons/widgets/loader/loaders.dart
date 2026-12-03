import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../utils/constants/colors.dart';
import '../../../utils/helpers/helper_functions.dart';

class AvailLoaders {
  static void hideSnackBar() {
    if (Get.context != null) {
      ScaffoldMessenger.of(Get.context!).hideCurrentSnackBar();
    }
  }

  static void customToast({required String message}) {
    if (Get.context != null) {
      ScaffoldMessenger.of(Get.context!).showSnackBar(
        SnackBar(
          elevation: 0,
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.transparent,
          content: Container(
            padding: const EdgeInsets.all(12.0),
            margin: const EdgeInsets.symmetric(horizontal: 30),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              color: AvailHelperFunctions.isDarkMode(Get.context!)
                  ? AvailColors.darkergrey.withValues(alpha: 0.9)
                  : AvailColors.grey.withValues(alpha: 0.9),
            ),
            child: Center(
              child: Text(message, style: Theme.of(Get.context!).textTheme.labelLarge),
            ),
          ),
        ),
      );
    }
  }

  static void securityToast({required String message}) {
    if (Get.context != null) {
      ScaffoldMessenger.of(Get.context!).showSnackBar(
        SnackBar(
          elevation: 0,
          duration: const Duration(seconds: 6),
          backgroundColor: Colors.transparent,
          behavior: SnackBarBehavior.floating,
          content: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            margin: const EdgeInsets.symmetric(horizontal: 30),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              color: Colors.black.withValues(alpha: 0.85),
              border: Border.all(color: Colors.white24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Iconsax.shield_security, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }

  static void successSnackBar({required String title, String message = '', int duration = 3}) {
    Get.snackbar(
      title,
      message,
      isDismissible: true,
      shouldIconPulse: true,
      colorText: AvailColors.white,
      backgroundColor: AvailColors.primary,
      snackPosition: SnackPosition.BOTTOM,
      duration: Duration(seconds: duration),
      margin: const EdgeInsets.all(20),
      icon: const Icon(Iconsax.check, color: AvailColors.white),
    );
  }

  static void warningSnackBar({required String title, String message = ''}) {
    Get.snackbar(
      title,
      message,
      isDismissible: true,
      shouldIconPulse: true,
      colorText: AvailColors.white,
      backgroundColor: Colors.orange,
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 3),
      margin: const EdgeInsets.all(20),
      icon: const Icon(Iconsax.warning_2, color: AvailColors.white),
    );
  }

  static void errorSnackBar({
    required String title,
    String message = '',
    int duration = 4,
    TextButton? mainButton,
  }) {
    Get.snackbar(
      title,
      message,
      isDismissible: true,
      shouldIconPulse: true,
      colorText: AvailColors.white,
      backgroundColor: Colors.red.shade600,
      snackPosition: SnackPosition.BOTTOM,
      duration: Duration(seconds: duration),
      margin: const EdgeInsets.all(20),
      icon: const Icon(Iconsax.warning_2, color: AvailColors.white),
      mainButton: mainButton,
    );
  }

  static void statusSnackbar({required String message}) {
    Get.snackbar(
      '',
      '',
      titleText: const SizedBox.shrink(),
      messageText: Text(
        message,
        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w400),
        textAlign: TextAlign.center,
      ),
      isDismissible: true,
      backgroundColor: Colors.black.withValues(alpha: 0.5),
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 4),
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      borderRadius: 10,
      snackStyle: SnackStyle.FLOATING,
    );
  }

  // --- Robust Progress Loader (Guaranteed dismiss without blocking routes) ---
  static BuildContext? _activeLoaderContext;

  static void showLoading([String message = 'Processing...']) {
    hideLoading();
    final context = Get.context;
    if (context == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (dialogCtx) {
        _activeLoaderContext = dialogCtx;
        return PopScope(
          canPop: false,
          child: Center(
            child: _ModernFrostedLoader(message: message),
          ),
        );
      },
    );
  }

  static void hideLoading() {
    if (_activeLoaderContext != null) {
      try {
        if (Navigator.of(_activeLoaderContext!).canPop()) {
          Navigator.of(_activeLoaderContext!).pop();
        }
      } catch (_) {}
      _activeLoaderContext = null;
    }
    // Also double check Get.isDialogOpen fallback
    if (Get.isDialogOpen == true) {
      try {
        Get.back();
      } catch (_) {}
    }
  }

  // --- Elegant Single-Line Toast (No subtitles, Clean Pill) ---
  static void showToast({
    required String message,
    IconData? icon,
    Color? iconColor,
    Duration duration = const Duration(seconds: 2),
  }) {
    final context = Get.context;
    if (context == null) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        elevation: 0,
        duration: duration,
        backgroundColor: Colors.transparent,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        content: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.white12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: iconColor ?? AvailColors.primary, size: 18),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    message,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An ultra-luxurious, automotive/freight glassmorphism loader.
/// Features a custom painter with dual opposing gradient orbits, glowing radar sweeps,
/// floating truck emblem, shimmering status indicator, and high-end blur aesthetics.
class _ModernFrostedLoader extends StatefulWidget {
  final String message;
  const _ModernFrostedLoader({required this.message});

  @override
  State<_ModernFrostedLoader> createState() => _ModernFrostedLoaderState();
}

class _ModernFrostedLoaderState extends State<_ModernFrostedLoader> with TickerProviderStateMixin {
  late final AnimationController _orbitController;
  late final AnimationController _reverseOrbitController;
  late final AnimationController _pulseController;
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    _reverseOrbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat(reverse: false);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _reverseOrbitController.dispose();
    _pulseController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_orbitController, _pulseController, _shimmerController]),
      builder: (context, _) {
        final pulseValue = CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut).value;
        final auraGlow = 0.25 + (pulseValue * 0.35);

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 44),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              // Vibrant brand orange energy glow
              BoxShadow(
                color: AvailColors.primary.withValues(alpha: auraGlow * 0.45),
                blurRadius: 36,
                spreadRadius: 2,
                offset: const Offset(0, 10),
              ),
              // Deep ambient elevation shadow
              BoxShadow(
                color: const Color(0xFF020617).withValues(alpha: 0.75),
                blurRadius: 48,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 26),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFA0F1F38), // Rich luxury navy
                      Color(0xFA070E1A), // Deep obsidian
                    ],
                  ),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                    width: 1.4,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Dual-Orbit Kinetic Ring with Floating Emblem
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Soft center halo
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  AvailColors.primary.withValues(alpha: 0.28),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),

                          // Outer counter-clockwise dashed radar arc
                          RotationTransition(
                            turns: ReverseAnimation(_reverseOrbitController),
                            child: CustomPaint(
                              size: const Size(84, 84),
                              painter: _OuterRadarArcPainter(),
                            ),
                          ),

                          // Inner primary clockwise gradient orbit ring
                          RotationTransition(
                            turns: _orbitController,
                            child: CustomPaint(
                              size: const Size(70, 70),
                              painter: _GradientOrbitPainter(
                                primaryColor: AvailColors.primary,
                                accentColor: const Color(0xFFFFA04D),
                              ),
                            ),
                          ),

                          // Central Brand Icon Pod
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color(0xFF1E3A5F),
                                  Color(0xFF0F233D),
                                ],
                              ),
                              border: Border.all(
                                color: AvailColors.primary.withValues(alpha: 0.6),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AvailColors.primary.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                ),
                              ],
                            ),
                            child: const Center(
                              child: Icon(
                                Iconsax.truck_fast,
                                size: 20,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Primary Message
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.25,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Elite Status Pill with Live Shimmer Bar
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: AvailColors.primary,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AvailColors.primary.withValues(alpha: 0.8),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 7),
                          ShaderMask(
                            shaderCallback: (bounds) {
                              final shimmerX = _shimmerController.value * 2 - 0.5;
                              return LinearGradient(
                                begin: Alignment(shimmerX - 0.5, 0),
                                end: Alignment(shimmerX + 0.5, 0),
                                colors: [
                                  Colors.white.withValues(alpha: 0.45),
                                  Colors.white,
                                  Colors.white.withValues(alpha: 0.45),
                                ],
                              ).createShader(bounds);
                            },
                            child: const Text(
                              'HAUJZO DISPATCH NETWORK',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Custom painter for the spinning gradient arc with glowing endpoint
class _GradientOrbitPainter extends CustomPainter {
  final Color primaryColor;
  final Color accentColor;

  _GradientOrbitPainter({required this.primaryColor, required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final strokeWidth = 3.4;
    final radius = (size.width - strokeWidth) / 2;
    final center = Offset(size.width / 2, size.height / 2);

    final sweepGradient = SweepGradient(
      startAngle: 0.0,
      endAngle: 3.14 * 1.5,
      colors: [
        Colors.transparent,
        primaryColor.withValues(alpha: 0.3),
        accentColor,
        primaryColor,
      ],
      stops: const [0.0, 0.4, 0.8, 1.0],
    );

    final paint = Paint()
      ..shader = sweepGradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      0.0,
      3.14 * 1.5,
      false,
      paint,
    );

    // Glowing tip dot
    final tipAngle = 3.14 * 1.5;
    final tipX = center.dx + radius * math.cos(tipAngle);
    final tipY = center.dy + radius * math.sin(tipAngle);

    final dotPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    canvas.drawCircle(Offset(tipX, tipY), 2.8, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Custom painter for the faint outer dashed counter-radar arc
class _OuterRadarArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = 1.2;
    final radius = (size.width - strokeWidth) / 2;
    final center = Offset(size.width / 2, size.height / 2);

    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, paint);

    // Bright accent segment
    final accentPaint = Paint()
      ..color = AvailColors.primary.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      0,
      0.9,
      false,
      accentPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
