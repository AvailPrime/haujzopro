import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../data/services/driver_preferences_service.dart';
import '../../../../routes/routes.dart';
import '../../../../utils/constants/colors.dart';
import '../../../shop/controllers/driver/driver_dashboard_controller.dart';

class NavigationTelematicsSettingsScreen extends StatefulWidget {
  const NavigationTelematicsSettingsScreen({super.key});

  @override
  State<NavigationTelematicsSettingsScreen> createState() =>
      _NavigationTelematicsSettingsScreenState();
}

class _NavigationTelematicsSettingsScreenState
    extends State<NavigationTelematicsSettingsScreen> {
  final FlutterTts _tts = FlutterTts();

  bool _isCheckingLocation = true;
  bool _locationServiceEnabled = false;
  LocationPermission _locationPermission = LocationPermission.denied;
  LocationAccuracyStatus _locationAccuracy = LocationAccuracyStatus.unknown;

  @override
  void initState() {
    super.initState();
    _checkLocationHealth();
  }

  @override
  void dispose() {
    try {
      _tts.stop();
    } catch (_) {}
    super.dispose();
  }

  Future<void> _checkLocationHealth() async {
    setState(() => _isCheckingLocation = true);
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      final perm = await Geolocator.checkPermission();
      LocationAccuracyStatus accuracy = LocationAccuracyStatus.unknown;
      if (!kIsWeb &&
          (perm == LocationPermission.always ||
              perm == LocationPermission.whileInUse)) {
        try {
          accuracy = await Geolocator.getLocationAccuracy();
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _locationServiceEnabled = enabled;
          _locationPermission = perm;
          _locationAccuracy = accuracy;
          _isCheckingLocation = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isCheckingLocation = false);
    }
  }

  Future<void> _testVoicePrompt() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.48);
      await _tts.setVolume(1.0);
      await _tts.stop();
      await _tts.speak(
        'Haujzo Pro voice navigation active. Proceed 500 meters ahead toward the freight pickup terminal.',
      );
    } catch (e) {
      Get.snackbar(
        'Voice Test',
        'Unable to play voice prompt on this device: $e',
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  bool get _hasActivePermission =>
      _locationPermission == LocationPermission.always ||
      _locationPermission == LocationPermission.whileInUse;

  String _permissionLabel(LocationPermission p) {
    switch (p) {
      case LocationPermission.always:
        return 'Allowed (Active)';
      case LocationPermission.whileInUse:
        return 'Allowed While Using App';
      case LocationPermission.deniedForever:
        return 'Permanently Denied';
      case LocationPermission.denied:
      case LocationPermission.unableToDetermine:
        return 'Not Granted';
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = DriverPreferencesService.instance;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final navOptions = [
      {
        'id': 'Google Maps',
        'subtitle': 'Turn-by-turn external directions via Google Maps',
        'icon': Iconsax.map_1,
      },
      {
        'id': 'Waze',
        'subtitle': 'Community traffic & road hazard alerts via Waze',
        'icon': Iconsax.routing_2,
      },
      {
        'id': 'In-App Navigation',
        'subtitle': '3D cockpit voice navigation inside Haujzo Pro',
        'icon': Iconsax.radar_2,
      },
    ];

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Navigation & Telematics',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: dark ? Colors.white : Colors.black87,
          ),
        ),
        backgroundColor: dark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: Icon(Iconsax.arrow_left, color: dark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Obx(
        () => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. Live Foreground GPS & Geofence Telematics Health Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: AvailColors.navyGradient,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AvailColors.secondary.withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AvailColors.primary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Iconsax.gps, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GPS & Geofence Telematics',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Powers live shipper tracking & 500m geofence checks',
                              style: TextStyle(color: Colors.white70, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _checkLocationHealth,
                        icon: const Icon(Iconsax.refresh, color: Colors.white70, size: 20),
                        tooltip: 'Refresh GPS Status',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: _isCheckingLocation
                        ? const Center(
                            child: SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            ),
                          )
                        : Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Device GPS Service',
                                    style: TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                  Text(
                                    _locationServiceEnabled ? 'ENABLED' : 'DISABLED',
                                    style: TextStyle(
                                      color: _locationServiceEnabled
                                          ? Colors.greenAccent
                                          : Colors.redAccent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Location Permission',
                                    style: TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _permissionLabel(_locationPermission),
                                      style: TextStyle(
                                        color: _hasActivePermission
                                            ? Colors.greenAccent
                                            : Colors.redAccent,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (!kIsWeb && _hasActivePermission) ...[
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Location Precision',
                                      style: TextStyle(color: Colors.white70, fontSize: 12),
                                    ),
                                    Text(
                                      _locationAccuracy == LocationAccuracyStatus.reduced
                                          ? 'APPROXIMATE ONLY'
                                          : 'PRECISE (GPS)',
                                      style: TextStyle(
                                        color: _locationAccuracy == LocationAccuracyStatus.reduced
                                            ? Colors.orangeAccent
                                            : Colors.greenAccent,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                  ),
                  if (!_isCheckingLocation &&
                      (!_locationServiceEnabled ||
                          !_hasActivePermission ||
                          _locationAccuracy == LocationAccuracyStatus.reduced)) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (!_locationServiceEnabled)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                await Geolocator.openLocationSettings();
                                await Future.delayed(const Duration(milliseconds: 500));
                                _checkLocationHealth();
                              },
                              icon: const Icon(Iconsax.location, size: 16, color: Colors.black),
                              label: const Text(
                                'Enable GPS',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                        if (!_locationServiceEnabled) const SizedBox(width: 8),
                        if (!_hasActivePermission ||
                            _locationAccuracy == LocationAccuracyStatus.reduced)
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                if (_locationPermission == LocationPermission.denied) {
                                  final accepted =
                                      await DriverDashboardController.showLocationAccessDisclosure();
                                  if (!accepted) return;
                                  await Geolocator.requestPermission();
                                } else {
                                  await Geolocator.openAppSettings();
                                }
                                await Future.delayed(const Duration(milliseconds: 500));
                                _checkLocationHealth();
                              },
                              icon: const Icon(Iconsax.setting_2, size: 16, color: Colors.white),
                              label: Text(
                                _locationAccuracy == LocationAccuracyStatus.reduced
                                    ? 'Enable Precise GPS'
                                    : 'Manage App Permission',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AvailColors.primary,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 2. Default Navigation App Selector
            _sectionHeader('DEFAULT NAVIGATION ENGINE', dark),
            Container(
              decoration: _cardDecoration(dark),
              child: Column(
                children: List.generate(navOptions.length, (i) {
                  final opt = navOptions[i];
                  final id = opt['id'] as String;
                  final isSelected = prefs.preferredMapNav.value == id;
                  return Column(
                    children: [
                      ListTile(
                        onTap: () => prefs.setPreferredMapNav(id),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AvailColors.primary.withValues(alpha: 0.14)
                                : (dark ? const Color(0xFF0F172A) : Colors.grey.shade100),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            opt['icon'] as IconData,
                            color: isSelected
                                ? AvailColors.primary
                                : (dark ? Colors.grey.shade400 : Colors.grey.shade700),
                            size: 20,
                          ),
                        ),
                        title: Text(
                          id,
                          style: TextStyle(
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          opt['subtitle'] as String,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: dark ? Colors.grey.shade400 : Colors.grey.shade600,
                          ),
                        ),
                        trailing: Icon(
                          isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                          color: isSelected ? AvailColors.primary : Colors.grey.shade400,
                        ),
                      ),
                      if (i < navOptions.length - 1) const Divider(height: 1),
                    ],
                  );
                }),
              ),
            ),

            const SizedBox(height: 20),

            // 3. Telematics & Routing Behaviour
            _sectionHeader('TELEMATICS & ROUTING CONTROLS', dark),
            Container(
              decoration: _cardDecoration(dark),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.location_tick, Colors.blue),
                    title: const Text(
                      'High-Accuracy GPS Telematics',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Uses navigation-grade GPS immediately on dashboard & active trips for accurate geofence checks',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.highAccuracyGps.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setHighAccuracyGps,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.volume_high, Colors.amber.shade800),
                    title: const Text(
                      'Voice Turn-by-Turn Guidance',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Speak street maneuvers and arrival cues aloud during 3D in-app navigation',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.voiceGuidance.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setVoiceGuidance,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 72, right: 16, bottom: 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _testVoicePrompt,
                        icon: Icon(Iconsax.play, size: 15, color: dark ? Colors.white : AvailColors.secondary),
                        label: Text(
                          'Test Voice Prompt',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: dark ? Colors.white : AvailColors.secondary,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.car, Colors.teal),
                    title: const Text(
                      'Live Traffic Map Overlay',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Show real-time congestion lines on the driver dashboard map',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.trafficOverlay.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setTrafficOverlay,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // 4. Compliance Link
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: dark ? Colors.amber.withValues(alpha: 0.14) : Colors.amber.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: dark ? Colors.amber.withValues(alpha: 0.4) : Colors.amber.shade300,
                ),
              ),
              child: InkWell(
                onTap: () => Get.toNamed(AvailRoutes.privacyPolicy),
                child: Row(
                  children: [
                    Icon(
                      Iconsax.shield_tick,
                      color: dark ? Colors.amber.shade300 : Colors.amber.shade900,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Review how Haujzo Pro processes precise foreground GPS telematics while you use the app in our Privacy & Telematics Disclosure.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: dark ? Colors.amber.shade100 : Colors.brown.shade900,
                          height: 1.35,
                        ),
                      ),
                    ),
                    Icon(
                      Iconsax.arrow_right_3,
                      size: 16,
                      color: dark ? Colors.amber.shade200 : Colors.brown,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, bool dark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: dark ? Colors.grey.shade400 : Colors.grey.shade700,
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration(bool dark) {
    return BoxDecoration(
      color: dark ? const Color(0xFF1E293B) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: dark ? const Color(0xFF334155) : Colors.grey.shade200),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.15 : 0.02),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  Widget _iconBadge(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }
}
