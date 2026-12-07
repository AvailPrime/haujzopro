import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:intl/intl.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../data/services/notification_service.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/constants/image_strings.dart';
import '../../../../utils/constants/sizes.dart';
import '../../controllers/driver_notifications_controller.dart';
import '../../models/notification_model.dart';

class DriverNotificationsScreen extends StatelessWidget {
  const DriverNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.isRegistered<DriverNotificationsController>()
        ? Get.find<DriverNotificationsController>()
        : Get.put(DriverNotificationsController(), permanent: true);

    final isDesktop = SiteLayout.isDesktop(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A101D) : const Color(0xFFF8FAFC),
      drawer: isDesktop ? const WebDrawer() : null,
      appBar: AppBar(
        title: Text(
          'Notifications',
          style: TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.bold, fontSize: 20),
        ),
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0.5,
        iconTheme: IconThemeData(color: isDark ? Colors.white : Colors.black),
        actions: [
          Obx(() {
            if (controller.notifications.isEmpty) return const SizedBox.shrink();

            return PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: isDark ? Colors.white : Colors.black),
              onSelected: (val) {
                if (val == 'read_all') {
                  controller.markAllAsRead();
                } else if (val == 'clear_all') {
                  _showClearAllConfirmationDialog(context, controller);
                }
              },
              itemBuilder: (ctx) => [
                if (controller.unreadCount.value > 0)
                  const PopupMenuItem(
                    value: 'read_all',
                    child: Row(
                      children: [
                        Icon(Icons.done_all_rounded, size: 18, color: Colors.blue),
                        SizedBox(width: 8),
                        Text('Mark All as Read', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'clear_all',
                  child: Row(
                    children: [
                      Icon(Iconsax.trash, size: 18, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Clear All Notifications', style: TextStyle(fontSize: 13, color: Colors.red, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            );
          }),
        ],
      ),
      body: Obx(() {
        if (controller.isLoading.value) {
          return const Center(child: CircularProgressIndicator(color: AvailColors.primary));
        }

        if (controller.notifications.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade100,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Iconsax.notification_bing, size: 48, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No Notifications Yet',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? Colors.white : Colors.black87),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'You are all caught up! New job alerts and freight updates will appear here.',
                    style: TextStyle(color: isDark ? Colors.grey.shade400 : Colors.grey[600], fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }

        return ResponsiveContentContainer(
          maxWidth: 900,
          child: Column(
            children: [
              if (kIsWeb)
                Obx(() {
                  final perm = NotificationService.instance.webPermissionStatus.value;
                  if (perm == 'granted' || perm == 'unsupported') {
                    return const SizedBox.shrink();
                  }
                  final isDenied = perm == 'denied';
                  return Container(
                    margin: const EdgeInsets.fromLTRB(
                      AvailSizes.defaultspace,
                      AvailSizes.defaultspace,
                      AvailSizes.defaultspace,
                      0,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDenied
                          ? (isDark ? Colors.amber.withValues(alpha: 0.14) : Colors.amber.shade50)
                          : (isDark ? const Color(0xFF1E293B) : AvailColors.navySurface),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDenied
                            ? (isDark ? Colors.amber.withValues(alpha: 0.4) : Colors.amber.shade300)
                            : (isDark ? const Color(0xFF334155) : AvailColors.secondary.withValues(alpha: 0.2)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F172A) : Colors.white,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Image.asset(AvailImages.appLogo, fit: BoxFit.contain),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isDenied
                                    ? 'Browser Notifications Blocked'
                                    : 'Enable Desktop & Browser Alerts',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isDenied
                                    ? 'Allow notifications for this site in your browser address bar settings to receive live freight alerts.'
                                    : 'Get instant Haujzo Pro browser notifications with sound & logo even when this tab is in the background.',
                                style: TextStyle(fontSize: 11.5, color: isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                              ),
                            ],
                          ),
                        ),
                        if (!isDenied) ...[
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () async {
                              await NotificationService.instance.requestNotificationPermission();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('Enable', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              Expanded(
                child: RefreshIndicator(
                  color: AvailColors.primary,
                  onRefresh: () async {
                    controller.fetchNotifications();
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.all(AvailSizes.defaultspace),
                    itemCount: controller.notifications.length,
                    itemBuilder: (context, index) {
                      final item = controller.notifications[index];
                      return _buildDismissibleNotificationCard(context, item, controller);
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildDismissibleNotificationCard(BuildContext context, NotificationModel item, DriverNotificationsController controller) {
    return Dismissible(
      key: Key(item.id.isNotEmpty ? item.id : 'notif_${item.timestamp.millisecondsSinceEpoch}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.red.shade700,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
            SizedBox(width: 6),
            Icon(Iconsax.trash, color: Colors.white, size: 20),
          ],
        ),
      ),
      onDismissed: (_) {
        controller.deleteNotification(item);
        Get.snackbar(
          'Notification Removed',
          'Notification deleted successfully.',
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 2),
        );
      },
      child: _buildNotificationCard(context, item, controller),
    );
  }

  Widget _buildNotificationCard(BuildContext context, NotificationModel item, DriverNotificationsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    IconData iconData = Iconsax.notification;
    Color iconBg = isDark ? Colors.blue.withValues(alpha: 0.15) : Colors.blue.shade50;
    Color iconFg = Colors.blue;

    switch (item.type.toLowerCase()) {
      case 'job':
      case 'freight':
        iconData = Iconsax.truck;
        iconBg = AvailColors.primary.withValues(alpha: 0.15);
        iconFg = isDark ? AvailColors.primary : Colors.black87;
        break;
      case 'payment':
      case 'earnings':
      case 'booking_paid':
      case 'cash_payment_confirmed':
        iconData = Iconsax.wallet_3;
        iconBg = isDark ? Colors.green.withValues(alpha: 0.15) : Colors.green.shade50;
        iconFg = Colors.green;
        break;
      case 'cash_payment_reported':
        iconData = Iconsax.money_recive;
        iconBg = isDark ? Colors.amber.withValues(alpha: 0.18) : Colors.amber.shade50;
        iconFg = isDark ? Colors.amber.shade300 : Colors.amber.shade800;
        break;
      case 'cash_payment_disputed':
        iconData = Iconsax.warning_2;
        iconBg = isDark ? Colors.red.withValues(alpha: 0.18) : Colors.red.shade50;
        iconFg = Colors.red;
        break;
      case 'geofence':
      case 'location':
        iconData = Iconsax.location;
        iconBg = isDark ? Colors.orange.withValues(alpha: 0.15) : Colors.orange.shade50;
        iconFg = Colors.orange;
        break;
      case 'chat':
      case 'message':
        iconData = Iconsax.message;
        iconBg = isDark ? Colors.purple.withValues(alpha: 0.15) : Colors.purple.shade50;
        iconFg = Colors.purple;
        break;
      default:
        iconData = Iconsax.notification_bing;
        iconBg = isDark ? Colors.blue.withValues(alpha: 0.15) : Colors.blue.shade50;
        iconFg = Colors.blue;
    }

    final actionLabel = _getActionLabel(item.type);
    final dateStr = DateFormat('dd MMM, hh:mm a').format(item.timestamp);
    final isUnread = !item.isRead;

    return InkWell(
      onTap: () async {
        if (isUnread) {
          controller.markAsRead(item);
        }
        await NotificationService.instance.handleNotificationModelTap(item);
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUnread
              ? (isDark ? const Color(0xFF172554) : const Color(0xFFEFF6FF))
              : (isDark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isUnread
                ? (isDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD))
                : (isDark ? const Color(0xFF334155) : Colors.grey.shade200),
            width: isUnread ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : (isUnread ? 0.04 : 0.02)),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item.type.toLowerCase() == 'system' || item.type.trim().isEmpty)
              Container(
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AvailColors.primary.withValues(alpha: 0.25)),
                ),
                child: Image.asset(
                  AvailImages.appLogo,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(iconData, color: iconFg, size: 20),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
                child: Icon(iconData, color: iconFg, size: 20),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: TextStyle(
                            fontWeight: isUnread ? FontWeight.w900 : FontWeight.w600,
                            fontSize: 13,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isUnread)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.blue, borderRadius: BorderRadius.circular(6)),
                          child: const Text('NEW', style: TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold)),
                        )
                      else
                        const Icon(Icons.check_circle_outline_rounded, size: 14, color: Colors.grey),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.message,
                    style: TextStyle(
                      fontSize: 11,
                      color: isUnread
                          ? (isDark ? Colors.grey.shade200 : Colors.black87)
                          : (isDark ? Colors.grey.shade400 : Colors.grey[700]),
                      height: 1.3,
                      fontWeight: isUnread ? FontWeight.w500 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        dateStr,
                        style: TextStyle(fontSize: 10, color: Colors.grey[500], fontWeight: FontWeight.bold),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            actionLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? AvailColors.primary : AvailColors.secondary,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 15,
                            color: isDark ? AvailColors.primary : AvailColors.secondary,
                          ),
                          const SizedBox(width: 10),
                          InkWell(
                            onTap: () => controller.deleteNotification(item),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(Iconsax.trash, size: 14, color: Colors.grey),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getActionLabel(String type) {
    switch (type.toLowerCase().trim()) {
      case 'chat':
      case 'message':
        return 'Open Chat';
      case 'cash_payment_reported':
        return 'Confirm Cash';
      case 'cash_payment_confirmed':
      case 'cash_payment_disputed':
      case 'booking_paid':
      case 'job':
      case 'freight':
      case 'booking':
      case 'order':
      case 'geofence':
      case 'location':
        return 'View Trip';
      case 'earnings':
      case 'payment':
        return 'View Earnings';
      default:
        return 'View Details';
    }
  }

  void _showClearAllConfirmationDialog(BuildContext context, DriverNotificationsController controller) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Iconsax.trash, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Text('Clear Notifications', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(
          'Are you sure you want to delete all notifications?',
          style: TextStyle(fontSize: 13, color: isDark ? Colors.grey.shade300 : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await controller.clearAllNotifications();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade800),
            child: const Text('Clear All', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
