import 'package:flutter/material.dart';
import '../../../utils/constants/sizes.dart';

class AvailGridLayout extends StatelessWidget {
  const AvailGridLayout({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.mainAxisExtent,
    this.crossAxisCount,
    this.shrinkWrap = true,
    this.physics = const NeverScrollableScrollPhysics(),
    this.padding = EdgeInsets.zero,
    this.mainAxisSpacing = AvailSizes.sm,
    this.crossAxisSpacing = AvailSizes.sm,
  });

  final int itemCount;
  final int? crossAxisCount;
  final double? mainAxisExtent;
  final Widget? Function(BuildContext, int) itemBuilder;
  final bool shrinkWrap;
  final ScrollPhysics? physics;
  final EdgeInsetsGeometry padding;
  final double mainAxisSpacing;
  final double crossAxisSpacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int count = crossAxisCount ?? 1;
        if (crossAxisCount == null) {
          if (constraints.maxWidth >= 1100) {
            count = 3;
          } else if (constraints.maxWidth >= 700) {
            count = 2;
          } else {
            count = 1;
          }
        }

        if (mainAxisExtent == null && count == 1) {
          return ListView.separated(
            itemCount: itemCount,
            shrinkWrap: shrinkWrap,
            padding: padding,
            physics: physics,
            separatorBuilder: (_, __) => SizedBox(height: mainAxisSpacing),
            itemBuilder: (ctx, index) => itemBuilder(ctx, index) ?? const SizedBox.shrink(),
          );
        }

        return GridView.builder(
          itemCount: itemCount,
          shrinkWrap: shrinkWrap,
          padding: padding,
          physics: physics,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: count,
            mainAxisSpacing: mainAxisSpacing,
            crossAxisSpacing: crossAxisSpacing,
            mainAxisExtent: mainAxisExtent ?? 220,
          ),
          itemBuilder: itemBuilder,
        );
      },
    );
  }
}
