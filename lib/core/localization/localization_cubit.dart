import 'package:ai_alarm/core/localization/localization_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class LocalizationCubit extends Cubit<Locale?> {
  LocalizationCubit(this._localizationRepository)
    : super(_localizationRepository.locale);

  final LocalizationRepository _localizationRepository;

  Future<void> setLocale(Locale? locale) async {
    if (locale == null || _localizationRepository.supportsLocale(locale)) {
      await _localizationRepository.setLocale(locale);
      emit(locale);
    }
  }
}
