import 'package:ai_alarm/features/alarm/data/models/alarm_config.dart';
import 'package:ai_alarm/features/alarm/domain/repositories/alarm_repository.dart';

class FakeAlarmRepository implements AlarmRepository {
  FakeAlarmRepository([List<AlarmConfig>? initialAlarms])
    : alarms = List.of(initialAlarms ?? const []);

  final List<AlarmConfig> alarms;

  Object? getAlarmsError;
  Object? saveAlarmError;
  Object? deleteAlarmError;

  int getAlarmsCalls = 0;
  int getAlarmCalls = 0;
  int saveAlarmCalls = 0;
  int deleteAlarmCalls = 0;
  int deleteAllAlarmsCalls = 0;
  Object? deleteAllAlarmsError;

  @override
  Future<List<AlarmConfig>> getAlarms() async {
    getAlarmsCalls++;
    if (getAlarmsError != null) throw getAlarmsError!;
    return List.of(alarms);
  }

  @override
  Future<AlarmConfig?> getAlarm(String alarmUID) async {
    getAlarmCalls++;
    for (final alarm in alarms) {
      if (alarm.uID == alarmUID) return alarm;
    }
    return null;
  }

  @override
  Future<AlarmConfig> saveAlarm(
    AlarmConfig alarm, {
    String? previousUID,
  }) async {
    saveAlarmCalls++;
    if (saveAlarmError != null) throw saveAlarmError!;

    alarms.removeWhere(
      (item) =>
          item.uID == alarm.uID ||
          (previousUID != null && item.uID == previousUID),
    );
    alarms.add(alarm);
    return alarm;
  }

  @override
  Future<void> deleteAlarm(String alarmUID) async {
    deleteAlarmCalls++;
    if (deleteAlarmError != null) throw deleteAlarmError!;
    alarms.removeWhere((alarm) => alarm.uID == alarmUID);
  }

  @override
  Future<void> deleteAllAlarms() async {
    deleteAllAlarmsCalls++;
    if (deleteAllAlarmsError != null) throw deleteAllAlarmsError!;
    alarms.clear();
  }
}
