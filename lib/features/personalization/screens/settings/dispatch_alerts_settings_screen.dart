import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:iconsax/iconsax.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../data/services/driver_preferences_service.dart';
import '../../../../data/services/notification_service.dart';
import '../../../../utils/constants/colors.dart';
import '../../../shop/screens/notifications/driver_notifications_screen.dart';

class DispatchAlertsSettingsScreen extends StatefulWidget {
  const DispatchAlertsSettingsScreen({super.key});

  @override
  State<DispatchAlertsSettingsScreen> createState() =>
      _DispatchAlertsSettingsScreenState();
}

class _DispatchAlertsSettingsScreenState
    extends State<DispatchAlertsSettingsScreen> {
  final _storage = GetStorage();
  bool _isCompanyDriver = false;
  PermissionStatus _notifStatus = PermissionStatus.granted;
  String _webPerm = 'default';

  @override
  void initState() {
    super.initState();
    _isCompanyDriver = _storage.read('is_company_driver') == true;
    _checkNotificationPermission();
  }

  Future<void> _checkNotificationPermission() async {
    if (kIsWeb) {
      final status = await NotificationService.instance.refreshWebPermissionStatus();
      if (mounted) {
        setState(() {
          _webPerm = status;
          _notifStatus = status == 'granted'
              ? PermissionStatus.granted
              : PermissionStatus.denied;
        });
      }
      return;
    }
    try {
      final status = await Permission.notification.status;
      if (mounted) setState(() => _notifStatus = status);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final prefs = DriverPreferencesService.instance;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text(
          'Dispatch & Alert Preferences',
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
            // OS / Browser Notification Permission Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _notifStatus.isGranted
                    ? (dark ? Colors.green.withValues(alpha: 0.14) : Colors.green.shade50)
                    : (dark ? Colors.red.withValues(alpha: 0.14) : Colors.red.shade50),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _notifStatus.isGranted
                      ? (dark ? Colors.green.withValues(alpha: 0.4) : Colors.green.shade200)
                      : (dark ? Colors.red.withValues(alpha: 0.4) : Colors.red.shade200),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _notifStatus.isGranted ? Iconsax.notification_bing : Iconsax.notification_status,
                    color: _notifStatus.isGranted
                        ? (dark ? Colors.green.shade300 : Colors.green.shade700)
                        : (dark ? Colors.red.shade300 : Colors.red.shade700),
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _notifStatus.isGranted
                              ? (kIsWeb ? 'Browser Notifications Enabled' : 'System Notifications Enabled')
                              : (kIsWeb && _webPerm == 'unsupported'
                                  ? 'Browser Notifications Unavailable'
                                  : (kIsWeb ? 'Browser Notifications Disabled' : 'System Notifications Disabled')),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            color: _notifStatus.isGranted
                                ? (dark ? Colors.green.shade300 : Colors.green.shade900)
                                : (dark ? Colors.red.shade300 : Colors.red.shade900),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _notifStatus.isGranted
                              ? 'You will receive real-time load assignments, shipper chat messages, and Paystack settlement confirmations.'
                              : (kIsWeb && _webPerm == 'denied'
                                  ? 'Notifications were blocked for this site. Click the lock/settings icon in your browser address bar to allow Notifications.'
                                  : 'Enable notifications so you never miss assigned freight dispatches or shipper updates.'),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: dark ? Colors.grey.shade300 : Colors.grey.shade800,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!kIsWeb || _webPerm != 'unsupported')
                    TextButton(
                      onPressed: () async {
                        if (kIsWeb) {
                          if (_webPerm == 'granted') {
                            final sent = NotificationService.instance.sendWebTestNotification();
                            Get.snackbar(
                              sent ? 'Test Notification Sent' : 'Browser Alert',
                              sent
                                  ? 'Check your desktop/browser notification tray for the Haujzo Pro alert.'
                                  : 'Please allow notifications in your browser settings.',
                              snackPosition: SnackPosition.BOTTOM,
                            );
                          } else if (_webPerm == 'denied') {
                            Get.snackbar(
                              'Blocked by Browser',
                              'Open your browser site permissions (lock icon in the address bar) and set Notifications to Allow.',
                              snackPosition: SnackPosition.BOTTOM,
                              duration: const Duration(seconds: 5),
                            );
                          } else {
                            await NotificationService.instance.requestNotificationPermission();
                          }
                          await _checkNotificationPermission();
                          return;
                        }

                        if (!_notifStatus.isGranted) {
                          final res = await Permission.notification.request();
                          if (!res.isGranted) {
                            await openAppSettings();
                          }
                        } else {
                          await openAppSettings();
                        }
                        _checkNotificationPermission();
                      },
                      child: Text(
                        kIsWeb
                            ? (_webPerm == 'granted' ? 'Test Alert' : 'Enable')
                            : 'Manage',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),

            if (_isCompanyDriver) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF1E293B) : AvailColors.navySurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: dark ? const Color(0xFF334155) : AvailColors.secondary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Iconsax.buildings,
                      color: dark ? const Color(0xFF38BDF8) : AvailColors.secondary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Company Roster Driver Mode: Public marketplace load broadcasts are managed by your Fleet Manager. You will receive direct company dispatch alerts.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: dark ? Colors.grey.shade300 : AvailColors.secondary,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),

            _sectionHeader('SOUND & HAPTICS', dark),
            Container(
              decoration: _cardDecoration(dark),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.notification_1, Colors.orange),
                    title: const Text(
                      'Loud Load Dispatch Chime',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Play spoken & audible dispatch alert when a new freight booking or fleet assignment arrives',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.loudDispatchAlerts.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setLoudDispatchAlerts,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.mobile, Colors.purple),
                    title: const Text(
                      'Haptic Vibration Alerts',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Vibrate device on dispatch offers, map interactions, geofence warnings, and urgent alerts',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.vibrationAlerts.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setVibrationAlerts,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(72, 0, 16, 12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            if (prefs.vibrationAlerts.value) {
                              prefs.triggerHaptic(heavy: true);
                              Get.snackbar(
                                'Haptic Test',
                                'Heavy haptic alert triggered.',
                                snackPosition: SnackPosition.BOTTOM,
                              );
                            } else {
                              Get.snackbar(
                                'Haptics Disabled',
                                'Turn on Haptic Vibration Alerts above to feel vibration cues.',
                                snackPosition: SnackPosition.BOTTOM,
                              );
                            }
                          },
                          icon: Icon(Iconsax.flash_1, size: 15, color: dark ? Colors.purple.shade300 : Colors.purple),
                          label: Text(
                            'Test Haptic',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: dark ? Colors.purple.shade300 : Colors.purple,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            if (!prefs.loudDispatchAlerts.value && !prefs.vibrationAlerts.value) {
                              Get.snackbar(
                                'Alerts Muted',
                                'Enable Loud Load Dispatch Chime or Haptic Vibration Alerts to test.',
                                snackPosition: SnackPosition.BOTTOM,
                              );
                              return;
                            }
                            prefs.triggerDispatchAlert(
                              spokenMessage: 'New freight load available',
                              forceTest: true,
                            );
                          },
                          icon: const Icon(Iconsax.volume_high, size: 15, color: AvailColors.primary),
                          label: const Text(
                            'Test Dispatch Chime',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AvailColors.primary,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            side: BorderSide(color: dark ? const Color(0xFF334155) : Colors.grey.shade300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.message_text, Colors.teal),
                    title: const Text(
                      'In-Trip Chat & Voice Note Alerts',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Play alert tone when the shipper sends a new message or voice note on an active trip',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.chatSoundAlerts.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setChatSoundAlerts,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            _sectionHeader('NOTIFICATION CATEGORIES', dark),
            Container(
              decoration: _cardDecoration(dark),
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.notification, Colors.blue),
                    title: const Text(
                      'Active Trip & Settlement Notifications',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'Synced to your driver profile for arrival notices, Paystack receipts & KYC updates',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: prefs.tripPushNotifications.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: prefs.setTripPushNotifications,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: _iconBadge(Iconsax.truck_fast, Colors.green),
                    title: const Text(
                      'High-Value & Long-Haul Broadcasts',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: Text(
                      _isCompanyDriver
                          ? 'Disabled for company roster drivers (controlled by Fleet Manager)'
                          : 'Priority spoken & banner alerts for 200+ km long-haul corridors (10–12% fee tiers)',
                      style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                    value: _isCompanyDriver ? false : prefs.highValueLoadBroadcasts.value,
                    activeTrackColor: AvailColors.primary.withValues(alpha: 0.5),
                    activeThumbColor: AvailColors.primary,
                    onChanged: _isCompanyDriver ? null : prefs.setHighValueLoadBroadcasts,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            _sectionHeader('INBOX', dark),
            Container(
              decoration: _cardDecoration(dark),
              child: ListTile(
                onTap: () => Get.to(() => const DriverNotificationsScreen()),
                leading: _iconBadge(Iconsax.direct_inbox, AvailColors.primary),
                title: const Text(
                  'Open Notification History',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'View trip confirmations, Paystack settlement alerts, and system notices',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey),
                ),
                trailing: const Icon(Iconsax.arrow_right_3, size: 14, color: Colors.grey),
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
