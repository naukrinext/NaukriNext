import 'package:flutter/widgets.dart';

enum ScreenTier { mobile, tablet, desktop }

class Breakpoints {
  const Breakpoints._();

  static const double tabletMin = 600;
  static const double desktopMin = 1024;
  static const double maxContentWidth = 1320;

  static ScreenTier ofWidth(double width) {
    if (width >= desktopMin) return ScreenTier.desktop;
    if (width >= tabletMin) return ScreenTier.tablet;
    return ScreenTier.mobile;
  }

  static ScreenTier of(BuildContext context) {
    return ofWidth(MediaQuery.sizeOf(context).width);
  }

  static bool isMobile(BuildContext context) => of(context) == ScreenTier.mobile;
  static bool isTablet(BuildContext context) => of(context) == ScreenTier.tablet;
  static bool isDesktop(BuildContext context) => of(context) == ScreenTier.desktop;
}
