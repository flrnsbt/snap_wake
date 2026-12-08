import 'package:ai_alarm/core/theme/theme_mode.dart';
import 'package:flutter/widgets.dart';

class AppTheme {
  const AppTheme({required this.color, required this.textStyle});

  final Color color;
  final TextStyle textStyle;

  static const AppTheme light = AppTheme(
    color: Color(0xFFFFFFFF),
    textStyle: TextStyle(color: Color(0xFF212121)),
  );

  static const AppTheme dark = AppTheme(
    color: Color(0xFF121212),
    textStyle: TextStyle(color: Color(0xFFFFFFFF)),
  );

  static AppTheme forMode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => _platformBrightness == Brightness.dark ? dark : light,
      ThemeMode.light => light,
      ThemeMode.dark => dark,
    };
  }

  static Brightness get _platformBrightness {
    final platformBrightness =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    return platformBrightness;
  }
}
