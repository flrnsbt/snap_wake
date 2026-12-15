import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show ColorScheme, Theme, ThemeData, ThemeMode;
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadTheme, ShadThemeData, ShadZincColorScheme;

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

  /// Material [ThemeData] matching [dark]'s zinc palette, for widgets that
  /// read defaults from the Material theme instead of ShadTheme.
  static final ThemeData darkMaterial = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF09090B),
    colorScheme: const ColorScheme.dark(
      primary: Color(0xFFFAFAFA),
      onPrimary: Color(0xFF18181B),
      secondary: Color(0xFF27272A),
      onSecondary: Color(0xFFFAFAFA),
      error: Color(0xFFEF4444),
      onError: Color(0xFFFAFAFA),
      surface: Color(0xFF09090B),
      onSurface: Color(0xFFFAFAFA),
    ),
  );

  static ShadThemeData fromThemeMode(ThemeMode themeMode) {
    switch (themeMode) {
      case ThemeMode.system:
        return fromBrightness(PlatformDispatcher.instance.platformBrightness);
      case ThemeMode.light:
        return fromBrightness(Brightness.light);
      case ThemeMode.dark:
        return fromBrightness(Brightness.dark);
    }
  }

  static ShadThemeData fromBrightness(Brightness brightness) {
    switch (brightness) {
      case Brightness.light:
        return light;
      case Brightness.dark:
        return dark;
    }
  }
}

/// Scopes both the Material and ShadUI themes to [AppTheme.dark] for screens
/// that are always dark (camera viewfinder, scan capture/verification),
/// regardless of the app-wide theme mode.
class AppDarkScope extends StatelessWidget {
  const AppDarkScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.darkMaterial,
      child: ShadTheme(data: AppTheme.dark, child: child),
    );
  }
}
