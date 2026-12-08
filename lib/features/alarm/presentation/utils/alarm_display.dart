import 'package:ai_alarm/core/localization/generated/app_localizations.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, MaterialLocalizations, TimeOfDay;

String formatAlarmTime(BuildContext context, AlarmConfig alarm) {
  return MaterialLocalizations.of(context)
      .formatTimeOfDay(TimeOfDay(hour: alarm.hour, minute: alarm.minute));
}

String formatAlarmRepeat(BuildContext context, AlarmConfig alarm) {
  final localizations = AppLocalizations.of(context);
  final repeatDays = alarm.repeatDays.toSet();

  if (repeatDays.isEmpty) {
    return localizations?.alarmDoesNotRepeat ?? 'Does not repeat';
  }
  if (repeatDays.length == 7) {
    return localizations?.alarmEveryDay ?? 'Every day';
  }
  if (repeatDays.length == 5 && repeatDays.containsAll(const {1, 2, 3, 4, 5})) {
    return localizations?.alarmWeekdays ?? 'Weekdays';
  }
  if (repeatDays.length == 2 && repeatDays.containsAll(const {6, 7})) {
    return localizations?.alarmWeekend ?? 'Weekend';
  }

  final materialLocalizations = MaterialLocalizations.of(context);
  return alarm.repeatDays
      .map((day) => materialLocalizations.narrowWeekdays[day % 7])
      .join(' ');
}
