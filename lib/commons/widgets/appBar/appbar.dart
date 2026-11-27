import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import '../../../utils/device/device_utility.dart';

class AvailAppbar extends StatelessWidget implements PreferredSizeWidget {
  const AvailAppbar({
    super.key,
    this.title,
    this.actions,
    this.leadingIcon,
    this.leadingOnPressed,
    this.showBackArrow = false,
    this.showBackgroundColor = false,
    this.backgroundColor,
    this.backArrowColor,
    this.centerTitle = false,
    this.bottom,
    this.elevation = 0,
  });

  final Widget? title;
  final bool showBackArrow;
  final bool showBackgroundColor;
  final Color? backgroundColor;
  final IconData? leadingIcon;
  final List<Widget>? actions;
  final VoidCallback? leadingOnPressed;
  final Color? backArrowColor;
  final bool centerTitle;
  final PreferredSizeWidget? bottom;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ??
        (showBackgroundColor ? const Color(0xFF0F172A) : Colors.transparent);

    final iconColor = backArrowColor ?? Colors.white;
    final isDesktop = MediaQuery.of(context).size.width >= 1100;
    final canPop = Navigator.of(context).canPop();

    return AppBar(
      backgroundColor: bg,
      elevation: elevation,
      scrolledUnderElevation: 0,
      centerTitle: centerTitle,
      automaticallyImplyLeading: false,
      bottom: bottom,
      leadingWidth: showBackArrow || leadingIcon != null ? (isDesktop && canPop ? 98 : 64) : 0,
      leading: showBackArrow
          ? isDesktop
              ? Builder(
                  builder: (context) {
                    final hasDrawer = Scaffold.maybeOf(context)?.hasDrawer ?? false;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (canPop)
                          Padding(
                            padding: const EdgeInsets.only(left: 8.0),
                            child: Center(
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: leadingOnPressed ?? () => Navigator.of(context).pop(),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    child: Icon(
                                      Iconsax.arrow_left_2,
                                      color: iconColor,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (hasDrawer)
                          IconButton(
                            onPressed: () => Scaffold.of(context).openDrawer(),
                            icon: Icon(Icons.menu, color: iconColor, size: 22),
                            tooltip: 'Menu',
                          ),
                      ],
                    );
                  },
                )
              : Padding(
                  padding: const EdgeInsets.only(left: 12.0),
                  child: Center(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: leadingOnPressed ?? () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Icon(
                            Iconsax.arrow_left_2,
                            color: iconColor,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
          : leadingIcon != null
              ? Padding(
                  padding: const EdgeInsets.only(left: 12.0),
                  child: Center(
                    child: IconButton(
                      onPressed: leadingOnPressed,
                      icon: Icon(leadingIcon, color: iconColor, size: 22),
                    ),
                  ),
                )
              : null,
      title: title != null
          ? DefaultTextStyle(
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: iconColor,
                letterSpacing: 0.3,
              ),
              child: title!,
            )
          : null,
      actions: actions?.map((action) {
        return Padding(
          padding: const EdgeInsets.only(right: 6.0),
          child: action,
        );
      }).toList(),
    );
  }

  @override
  Size get preferredSize => Size.fromHeight(
        AvailDeviceUtils.getAppBarHeight() + (bottom?.preferredSize.height ?? 0.0),
      );
}
