import 'package:ai_alarm/core/localization/extensions/build_context_extension.dart';
import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, MaterialLocalizations, MediaQuery, TimeOfDay;

String formatAlarmTime(BuildContext context, AlarmConfig alarm) {
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: alarm.hour, minute: alarm.minute),
    alwaysUse24HourFormat: MediaQuery.of(context).alwaysUse24HourFormat,
  );
}

String formatAlarmRepeat(BuildContext context, AlarmConfig alarm) {
  final localizations = context.tr;
  final repeatDays = alarm.repeatDays.toSet();

  if (repeatDays.isEmpty) {
    return localizations.alarmDoesNotRepeat;
  }
  if (repeatDays.length == 7) {
    return localizations.alarmEveryDay;
  }
  if (repeatDays.length == 5 && repeatDays.containsAll(const {1, 2, 3, 4, 5})) {
    return localizations.alarmWeekdays;
  }
  if (repeatDays.length == 2 && repeatDays.containsAll(const {6, 7})) {
    return localizations.alarmWeekend;
  }

  final materialLocalizations = MaterialLocalizations.of(context);
  return alarm.repeatDays
      .map((day) => materialLocalizations.narrowWeekdays[day % 7])
      .join(' ');
}

/// Next time [alarm] is scheduled to fire, or null if none within 8 days.
/// Alarms without repeat days are treated as daily for countdown purposes.
DateTime? nextAlarmOccurrence(AlarmConfig alarm, {DateTime? now}) {
  final reference = now ?? DateTime.now();

  for (var offset = 0; offset <= 7; offset++) {
    final day = DateTime(
      reference.year,
      reference.month,
      reference.day + offset,
    );
    final repeats = alarm.repeatDays;
    if (repeats.isNotEmpty && !repeats.contains(day.weekday)) continue;

    final candidate = DateTime(
      day.year,
      day.month,
      day.day,
      alarm.hour,
      alarm.minute,
    );
    if (candidate.isAfter(reference)) return candidate;
  }
  return null;
}

/// Compact countdown like `45m`, `3h 12m`, `2d 4h` or `45s` under a minute.
String formatAlarmCountdown(Duration until) {
  if (until.isNegative) return '';
  if (until.inDays >= 1) {
    return '${until.inDays}d ${until.inHours % 24}h';
  }
  if (until.inHours >= 1) {
    return '${until.inHours}h ${until.inMinutes % 60}m';
  }
  if (until.inMinutes >= 1) {
    return '${until.inMinutes}m';
  }
  return '${until.inSeconds}s';
}
