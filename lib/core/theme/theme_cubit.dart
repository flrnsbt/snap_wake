import 'package:ai_alarm/core/theme/theme_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit(this._themeRepository) : super(_themeRepository.themeMode);

  final ThemeRepository _themeRepository;

  Future<void> setThemeMode(ThemeMode themeMode) async {
    await _themeRepository.setThemeMode(themeMode);
    emit(themeMode);
  }
}
