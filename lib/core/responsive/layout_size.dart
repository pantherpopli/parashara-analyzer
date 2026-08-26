import '../constants/app_breakpoints.dart';

enum LayoutSize { phone, tablet, desktop }

LayoutSize layoutSizeForWidth(double width) {
  if (width < AppBreakpoints.phoneMax) {
    return LayoutSize.phone;
  }
  if (width < AppBreakpoints.tabletMax) {
    return LayoutSize.tablet;
  }
  return LayoutSize.desktop;
}
