// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'AI Alarm';

  @override
  String get alarmsTitle => 'Alarms';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get cameraTitle => 'Camera';

  @override
  String get addAlarm => 'Add alarm';

  @override
  String get languageLabel => 'Language';

  @override
  String get systemDefaultLanguage => 'System default';
}
