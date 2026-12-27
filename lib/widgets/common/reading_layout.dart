import 'package:flutter/material.dart';

/// Text roles stay the same across cards. Only the arrangement responds.
abstract final class ReadingLayout {
  static const section = 16.0;
  static const tab = 12.5;

  static bool tight(BuildContext context, double width, double requiredWidth) =>
      width < requiredWidth * MediaQuery.textScalerOf(context).scale(14) / 14;
}

/// Place an action after the heading, or on its own line when space is tight.
class ReadingPair extends StatelessWidget {
  const ReadingPair({
    super.key,
    required this.leading,
    required this.trailing,
    this.minimum = 275,
    this.gap = 8,
    this.expandTrailing = false,
  });
  final Widget leading, trailing;
  final double minimum, gap;
  final bool expandTrailing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (ReadingLayout.tight(context, box.maxWidth, minimum)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            leading,
            SizedBox(height: gap),
            Align(
              alignment:
                  expandTrailing ? Alignment.centerLeft : Alignment.centerRight,
              child: trailing,
            ),
          ],
        );
      }
      return Row(
        children: [
          if (expandTrailing) leading else Expanded(child: leading),
          SizedBox(width: gap),
          if (expandTrailing) Expanded(child: trailing) else trailing,
        ],
      );
    },
  );
}

/// Keep related controls together and move whole controls onto a new line.
class FlowHeader extends StatelessWidget {
  const FlowHeader({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: children,
  );
}

/// Allow a tab strip to pan when full labels cannot fit at the user's size.
class ReadingTabs extends StatelessWidget {
  const ReadingTabs({super.key, required this.minimum, required this.child});
  final double minimum;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width =
          minimum *
          MediaQuery.textScalerOf(context).scale(ReadingLayout.tab) /
          ReadingLayout.tab;
      if (width <= box.maxWidth) return child;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(width: width, child: child),
      );
    },
  );
}
