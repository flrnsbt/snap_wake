import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadThemeData, ShadZincColorScheme;

class AppTheme {
  const AppTheme._();

  static final ShadThemeData light = ShadThemeData(
    brightness: Brightness.light,
    colorScheme: const ShadZincColorScheme.light(),
  );

  static final ShadThemeData dark = ShadThemeData(
    brightness: Brightness.dark,
    colorScheme: const ShadZincColorScheme.dark(),
  );
}
