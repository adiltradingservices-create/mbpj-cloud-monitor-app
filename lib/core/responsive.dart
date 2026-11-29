import 'package:flutter/material.dart';

class Responsive {
  static const double mobileBreakpoint = 600;
  static const double tabletBreakpoint = 1024;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;
  static double height(BuildContext context) => MediaQuery.sizeOf(context).height;
  static bool isPortrait(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.portrait;

  static bool isMobile(BuildContext context) => width(context) < mobileBreakpoint;
  static bool isCompact(BuildContext context) =>
      width(context) < mobileBreakpoint ||
      (isPortrait(context) && width(context) < tabletBreakpoint);
  static bool isDesktop(BuildContext context) => width(context) >= tabletBreakpoint;
}
