import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/core/services/storage_service.dart';
import 'package:flutter/widgets.dart';

class LocalizationRepository {
  LocalizationRepository(this._storageService, {this.initialLocale});

  static const _localeKey = 'locale';

  final StorageService _storageService;
  final Locale? initialLocale;

  List<Locale> get supportedLocales => AppLocalizations.supportedLocales;

  Locale? get locale {
    final languageCode = _storageService.getValue<String>(_localeKey);
    if (languageCode != null) {
      final storedLocale = Locale(languageCode);
      if (supportsLocale(storedLocale)) return storedLocale;
    }

    final initialLocale = this.initialLocale;
    if (initialLocale != null && supportsLocale(initialLocale)) {
      return initialLocale;
    }
    return null;
  }

  Future<void> setLocale(Locale? locale) async {
    if (locale == null) {
      await _storageService.removeValue(_localeKey);
    } else if (supportsLocale(locale)) {
      await _storageService.setValue(_localeKey, locale.languageCode);
    }
  }

  bool supportsLocale(Locale locale) {
    return supportedLocales.any(
      (supportedLocale) => supportedLocale.languageCode == locale.languageCode,
    );
  }
}
