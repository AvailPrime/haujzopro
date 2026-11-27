import 'package:flutter/material.dart';
import '../../../features/shop/screens/driver_dashboard/driver_navigation_menu.dart';
import '../../../utils/constants/colors.dart';
import '../../../utils/helpers/helper_functions.dart';
import '../branding/haujzo_brand_logo.dart';

class WebDrawer extends StatelessWidget {
  const WebDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);
    return Drawer(
      width: 250,
      backgroundColor: dark ? AvailColors.dark : AvailColors.white,
      child: Column(
        children: [
          const SizedBox(height: 28),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: HaujzoBrandLogo(height: 44),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const Expanded(child: WebSidebar()),
        ],
      ),
    );
  }
}
