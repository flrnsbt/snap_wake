import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

class ThemeRepository {
  ThemeRepository(
    this._storageService, {
    this.initialThemeMode = ThemeMode.system,
  });

  static const _themeModeKey = 'themeMode';

  final StorageService _storageService;
  final ThemeMode initialThemeMode;

  ThemeMode get themeMode {
    final themeModeName = _storageService.getValue<String>(_themeModeKey);
    if (themeModeName != null) {
      for (final themeMode in ThemeMode.values) {
        if (themeMode.name == themeModeName) return themeMode;
      }
    }
    return initialThemeMode;
  }

  Future<void> setThemeMode(ThemeMode themeMode) async {
    await _storageService.setValue(_themeModeKey, themeMode.name);
  }
}
