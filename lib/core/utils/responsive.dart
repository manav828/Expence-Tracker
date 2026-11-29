import 'package:flutter/material.dart';

/// Shared responsive breakpoints and layout dimensions across mobile, tablet, and desktop WebView.
class AppBreakpoints {
  AppBreakpoints._();

  static const double compactMax = 640;
  static const double webRailMin = 840;
  static const double desktopMin = 960;

  static const double contentMaxWidth = 1160;
  static const double readingMaxWidth = 820;
  static const double narrowFormMaxWidth = 580;
  static const double modalMaxWidth = 560;
}

/// Viewport classification and adaptive spacing helpers.
class Responsive {
  Responsive._();

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  static bool isCompact(BuildContext context) =>
      width(context) < AppBreakpoints.compactMax;

  static bool isTablet(BuildContext context) {
    final w = width(context);
    return w >= AppBreakpoints.compactMax && w < AppBreakpoints.desktopMin;
  }

  static bool isDesktop(BuildContext context) =>
      width(context) >= AppBreakpoints.desktopMin;

  /// True on tablet landscape and desktop screens where MainScreen renders a sidebar/rail instead of a bottom dock.
  static bool useWebRail(BuildContext context) =>
      width(context) >= AppBreakpoints.webRailMin;

  static EdgeInsets pagePadding(
    BuildContext context, {
    double bottomMobile = 100,
    double bottomWeb = 32,
  }) {
    final w = width(context);
    final horizontal = w >= AppBreakpoints.desktopMin
        ? 28.0
        : w >= AppBreakpoints.compactMax
            ? 22.0
            : 16.0;
    final top = w >= AppBreakpoints.webRailMin ? 20.0 : 12.0;
    final bottom = w >= AppBreakpoints.webRailMin ? bottomWeb : bottomMobile;
    return EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
  }

  static double bottomScrollPadding(
    BuildContext context, {
    double mobile = 100,
    double web = 32,
  }) {
    return useWebRail(context) ? web : mobile;
  }
}
