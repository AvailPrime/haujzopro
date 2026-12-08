import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:truck_booking_drivers/utils/constants/image_strings.dart';

import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../firebase_options.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../personalization/controllers/driver_profile_controller.dart';
import '../../../shop/controllers/active_jobs_controller.dart';
import '../../../shop/controllers/driver_earnings_controller.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _slideAnimation;

  @override
  void initState() {
    super.initState();

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeIn,
    );

    _slideAnimation = Tween<double>(begin: 20.0, end: 0.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    _animController.forward();

    // Defer heavy background service initialization until AFTER frame 1 is painted on screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeAppAndNavigate();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(const AssetImage(AvailImages.haujzoProLogo), context);
    precacheImage(const AssetImage(AvailImages.appLogo), context);
  }

  Future<void> _initializeAppAndNavigate() async {
    final startTime = DateTime.now();

    try {
      // 1. Initialize local persistent storage and Firebase in background
      await GetStorage.init();
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }

      // 2. Smart background pre-fetching of driver profile, active jobs & earnings
      await _preloadDriverData();
    } catch (e) {
      debugPrint('Initialization error during splash: $e');
    }

    // 3. Ensure total splash duration is ~4.8 seconds to communicate service offerings clearly
    final elapsed = DateTime.now().difference(startTime).inMilliseconds;
    const targetDurationMs = 4800;
    if (elapsed < targetDurationMs) {
      await Future.delayed(Duration(milliseconds: targetDurationMs - elapsed));
    }

    // 4. Navigate to the appropriate screen based on authentication state
    if (mounted) {
      try {
        final auth = Get.find<AuthenticationRepository>();
        auth.isSplashFinished = true;
        auth.screenRedirect(auth.authUser, allowFromSplash: true);
      } catch (_) {
        Get.offAllNamed(AvailRoutes.signIn);
      }
    }
  }

  Future<void> _preloadDriverData() async {
    try {
      final auth = Get.find<AuthenticationRepository>();
      if (auth.authUser != null) {
        // Pre-fetch driver profile details
        await Get.find<DriverProfileController>().fetchDriverProfile().catchError((_) {});
        // Pre-fetch active jobs so active route is ready immediately
        Get.find<ActiveJobsController>().fetchActiveJobs();
        // Pre-fetch wallet balance & earnings
        Get.find<DriverEarningsController>().fetchEarningsData();
      }
    } catch (_) {
      // Graceful fallback
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Stack(
          children: [
            // Ambient Soft Gradient Glow in the center
            Center(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AvailColors.primary.withValues(alpha: 0.09),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Centered Prominent Logo, Tagline & Service Communication
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        AvailImages.haujzoProLogo,
                        width: (MediaQuery.of(context).size.width * 0.48).clamp(150.0, 180.0),
                        height: 62,
                        fit: BoxFit.contain,
                      ),
                      const SizedBox(height: 16),

                    // Official Brand Tagline & Service Cards smoothly slide & fade into place
                    AnimatedBuilder(
                      animation: _animController,
                      builder: (context, child) {
                        return Opacity(
                          opacity: _fadeAnimation.value,
                          child: Transform.translate(
                            offset: Offset(0, _slideAnimation.value),
                            child: child,
                          ),
                        );
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Moving Freight Smarter, Faster & Fairer',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                              color: AvailColors.secondary,
                            ),
                          ),
                          const SizedBox(height: 28),

                          // Service Communication Card (Highlights core value propositions to drivers)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                                  blurRadius: 18,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                _buildServicePill(Iconsax.routing, 'On-Demand Freight & Direct Dispatch'),
                                const SizedBox(height: 10),
                                _buildServicePill(Iconsax.money_tick, 'Guaranteed Upfront Rates • Zero Hidden Cuts'),
                                const SizedBox(height: 10),
                                _buildServicePill(Iconsax.wallet_check, 'Instant Digital Settlements Upon Delivery'),
                              ],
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

            // Bottom Version & Ecosystem Tag
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AvailColors.primary,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AvailColors.primary.withValues(alpha: 0.4),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'HAUJZO LOGISTICS ECOSYSTEM',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: AvailColors.secondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Driver & Fleet Partner Edition v1.0.10',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 11,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServicePill(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AvailColors.primary.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 14, color: AvailColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AvailColors.secondary,
            ),
          ),
        ),
      ],
    );
  }
}
