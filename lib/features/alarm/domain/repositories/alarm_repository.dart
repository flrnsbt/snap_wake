import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';

abstract interface class AlarmRepository {
  Future<List<AlarmConfig>> getAlarms();

  Future<AlarmConfig?> getAlarm(String alarmUID);

  Future<AlarmConfig> saveAlarm(AlarmConfig alarm, {String? previousUID});

  Future<void> deleteAlarm(String alarmUID);

  Future<void> deleteAllAlarms();
}
