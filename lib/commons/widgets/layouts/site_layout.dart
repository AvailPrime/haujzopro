import 'package:flutter/material.dart';
import '../../../utils/constants/colors.dart';
import '../../../utils/constants/sizes.dart';
import '../../../utils/helpers/helper_functions.dart';

class SiteLayout extends StatelessWidget {
  const SiteLayout({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
  });

  final Widget mobile;
  final Widget? tablet;
  final Widget? desktop;

  static const double tabletBreakpoint = 768;
  static const double desktopBreakpoint = 1100;

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < tabletBreakpoint;

  static bool isTablet(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    return width >= tabletBreakpoint && width < desktopBreakpoint;
  }

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopBreakpoint;

  static bool isWide(BuildContext context) =>
      MediaQuery.of(context).size.width >= tabletBreakpoint;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= desktopBreakpoint) {
          return desktop ?? tablet ?? mobile;
        } else if (constraints.maxWidth >= tabletBreakpoint) {
          return tablet ?? mobile;
        } else {
          return mobile;
        }
      },
    );
  }
}

class MaxWidthContainer extends StatelessWidget {
  const MaxWidthContainer({
    super.key,
    required this.child,
    this.maxWidth = 520,
    this.decorateOnWide = true,
    this.alwaysDecorate = false,
  });

  final Widget child;
  final double maxWidth;
  final bool decorateOnWide;
  final bool alwaysDecorate;

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);
    final isWide = SiteLayout.isWide(context);
    final showCard = alwaysDecorate || (isWide && decorateOnWide);

    if (!showCard) {
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
    }

    return Container(
      width: double.infinity,
      height: double.infinity,
      color: dark ? AvailColors.black : AvailColors.light,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 24 : 16,
        vertical: isWide ? 24 : 16,
      ),
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        decoration: BoxDecoration(
          color: dark ? AvailColors.dark : AvailColors.white,
          borderRadius: BorderRadius.circular(AvailSizes.cardRadiusLg),
          border: Border.all(
            color: dark ? AvailColors.darkergrey : AvailColors.borderprimary,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

class ResponsiveContentContainer extends StatelessWidget {
  const ResponsiveContentContainer({
    super.key,
    required this.child,
    this.maxWidth = 1100,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isWide = SiteLayout.isWide(context);
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        constraints: BoxConstraints(maxWidth: isWide ? maxWidth : double.infinity),
        padding: padding,
        child: child,
      ),
    );
  }
}

class WebTemplate extends StatelessWidget {
  const WebTemplate({
    super.key,
    required this.body,
    this.sidebar,
    this.header,
    this.fullBleedBody = false,
  });

  final Widget body;
  final Widget? sidebar;
  final Widget? header;
  final bool fullBleedBody;

  @override
  Widget build(BuildContext context) {
    final dark = AvailHelperFunctions.isDarkMode(context);
    return Scaffold(
      backgroundColor: dark ? AvailColors.black : AvailColors.light,
      body: Column(
        children: [
          /// Header
          if (header != null) header!,

          /// Body
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                /// Sidebar (manages its own width, animated collapse/expand, and styling)
                if (sidebar != null) sidebar!,

                /// Content
                Expanded(
                  child: fullBleedBody
                      ? body
                      : Container(
                          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          child: body,
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
