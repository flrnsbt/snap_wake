import 'package:flutter/widgets.dart';

/// Responsive helpers on [BuildContext].
extension ResponsiveBuildContext on BuildContext {
  /// Logical screen width in pixels.
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// Whether the screen is wide enough for dialogs instead of bottom
  /// sheets and pickers.
  bool get isWide => screenWidth >= 600;
}
