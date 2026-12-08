import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';

extension BuildContextLocalization on BuildContext {
  AppLocalizations get tr => AppLocalizations.of(this)!;
}
