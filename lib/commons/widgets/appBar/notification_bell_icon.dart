import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../features/shop/controllers/driver_notifications_controller.dart';
import '../../../features/shop/screens/notifications/driver_notifications_screen.dart';

class NotificationBellIcon extends StatelessWidget {
  const NotificationBellIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final controller = Get.isRegistered<DriverNotificationsController>()
        ? Get.find<DriverNotificationsController>()
        : Get.put(DriverNotificationsController(), permanent: true);

    return Obx(() {
      final unread = controller.unreadCount.value;

      return Stack(
        alignment: Alignment.center,
        children: [
          IconButton(
            icon: Icon(
              Iconsax.notification_bing,
              color: dark ? Colors.white : Colors.black87,
            ),
            tooltip: unread > 0 ? 'Notifications ($unread unread)' : 'Notifications',
            onPressed: () => Get.to(() => const DriverNotificationsScreen()),
          ),
          if (unread > 0)
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: dark ? const Color(0xFF0F172A) : Colors.white,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFDC2626).withValues(alpha: 0.45),
                      blurRadius: 6,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  unread > 9 ? '9+' : '$unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Poppins',
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}
